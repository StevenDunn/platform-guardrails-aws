# Capability Baseline: AWS Organizations Topology, SCP Guardrails & Consolidated Budget

- **Status:** Active (merged on `main`; `$0.00/month` live AWS cost)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0004](../../docs/adr/ADR-0004-remote-terraform-state.md), [ADR-0006](../../docs/adr/ADR-0006-aws-organizations-landing-zone.md)
- **Implementation:**
  - Reusable SCP module: `infra/modules/org-scp-guardrails/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Management Account root stack: `infra/envs/org/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `terraform.tfvars.example`, `backend.tfbackend.example`)

## Purpose
Establish hard AWS account-level blast-radius boundaries across `security`, `dev`, `staging`, `prod`, and ephemeral `preview` environments under AWS Organizations, enforce non-bypassable `Deny`-only Service Control Policies (SCPs), and protect total consolidated spend with a free monthly AWS Budget alert.

## Organization Topology (`infra/envs/org/`)

```text
Organization Root (DenyLeaveOrgAndRootUsage, ProtectSecurityBaselineControls)
├── Security (OU)
│   └── <prefix>-security (account)
├── Workloads (OU — RestrictAllowedRegions)
│   ├── NonProd (OU)
│   │   ├── <prefix>-dev (account)
│   │   └── <prefix>-staging (account)
│   └── Prod (OU)
│       └── <prefix>-prod (account)
└── Sandbox (OU — RestrictAllowedRegions + SandboxCostAndScopeGuardrail)
    └── <prefix>-preview (account)
```

- **State & Versioning:** `infra/envs/org/versions.tf` pins Terraform `~> 1.10`, `hashicorp/aws ~> 5.0`, applies standard `default_tags` (`Environment = "org"`), and stores state in the `ADR-0004` S3 backend under `org/terraform.tfstate` (`encrypt = true`, `use_lockfile = true`, partial `*.tfbackend`).
- **Trusted Service Principals:** Pre-enables zero-cost trusted access for `access-analyzer.amazonaws.com`, `cloudtrail.amazonaws.com`, `config.amazonaws.com`, `guardduty.amazonaws.com`, and `securityhub.amazonaws.com`.
- **Quota-Resilient Account Vending:** `enabled_accounts` defaults to all 5 member accounts (`security`, `dev`, `staging`, `prod`, `preview`) and supports starting with a smaller subset if initial AWS quota `L-29A0C5DF` is 4.
- **Safe Account Lifecycle:** Every `aws_organizations_account` enforces `close_on_deletion = false`, `iam_user_access_to_billing = "DENY"`, `role_name = "OrganizationAccountAccessRole"`, `AccountRole` tagging, and `lifecycle.ignore_changes` on `[role_name, iam_user_access_to_billing]`.
- **Consolidated Budget:** Free monthly `aws_budgets_budget` (default `$5` USD) alerting `budget_alert_emails` at **80% forecasted** and **100% actual** spend.

## SCP Guardrails (`infra/modules/org-scp-guardrails/`)

| Policy Name | Target(s) | Guardrail Enforced |
| :--- | :--- | :--- |
| `DenyLeaveOrgAndRootUsage` | Organization Root | Blocks `organizations:LeaveOrganization` and denies all actions (`*`) when `aws:PrincipalArn` matches `arn:aws:iam::*:root`. |
| `ProtectSecurityBaselineControls` | Organization Root | Blocks disabling EBS default encryption, CloudTrail, IAM Access Analyzer (`access-analyzer:DeleteAnalyzer`), AWS Config recorders (`config:StopConfigurationRecorder`, `config:DeleteConfigurationRecorder`), GuardDuty, and Security Hub; blocks `s3:PutAccountPublicAccessBlock` for all principals except `arn:aws:iam::*:role/OrganizationAccountAccessRole`. |
| `RestrictAllowedRegions` | `Workloads`, `Sandbox` OUs | Denies non-global AWS actions outside `allowed_regions` (default `["us-east-1"]`) via `NotAction` global-service allowlist and `aws:RequestedRegion`. |
| `SandboxCostAndScopeGuardrail` | `Sandbox` OU (`preview`) | Denies high-cost/out-of-scope services (`ec2:CreateNatGateway`, `rds:CreateDBInstance`, `rds:CreateDBCluster`, `eks:*`, `redshift:*`, `sagemaker:*`, `emr:*`). |

## Security & Cost Invariants
1. **Deny-only SCPs:** Every statement in `org-scp-guardrails` uses `effect = "Deny"`; SCPs never apply to the Management Account.
2. **Zero PII or account IDs in Git:** Personal Gmail `+` aliases (`account_email_prefix` / `account_email_domain`) and `budget_alert_emails` live exclusively in gitignored `terraform.tfvars`.
3. **Zero accidental account closure:** `close_on_deletion = false` is hardcoded on all member accounts.
4. **`$0.00/month` idle cost:** Organizations, OUs, member accounts, SCPs, and the first 2 AWS Budgets are free.
