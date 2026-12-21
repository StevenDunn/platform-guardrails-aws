# Change Plan: AWS Organizations, 5 Member Accounts, SCP Guardrails & Consolidated Budget (Phase 5a)

## Goal
Implement the multi-account AWS Organizations foundation (per `ADR-0006`) by authoring a reusable `infra/modules/org-scp-guardrails/` module (with offline `mock_provider "aws"` unit tests) and the Management Account root stack `infra/envs/org/` provisioning OUs, 5 member accounts (`security`, `dev`, `staging`, `prod`, `preview`), 4 core SCPs, and a free consolidated AWS Budget alert—at **\$0.00/month** live idle cost.

*(This PR delivers ADR-0006 and this change plan only. Module code, root stack `.tf` files, capability baseline docs, and automated contract/unit tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0006-aws-organizations-landing-zone.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0006)
- `specs/changes/aws-organizations-landing-zone.md` (add — this change plan)

### Planned Implementation PR
- `infra/modules/org-scp-guardrails/versions.tf` (planned — `required_version = "~> 1.9"`, `hashicorp/aws ~> 5.0`)
- `infra/modules/org-scp-guardrails/variables.tf` (planned — validated `organization_root_id`, `region_restricted_ou_ids`, `sandbox_ou_id`, `allowed_regions`, `enable_region_restriction`, `enable_sandbox_cost_guardrail`, `tags`)
- `infra/modules/org-scp-guardrails/main.tf` (planned — 4 `Deny`-only `aws_organizations_policy` resources + `aws_organizations_policy_attachment` resources)
- `infra/modules/org-scp-guardrails/outputs.tf` (planned — map of SCP IDs and ARNs)
- `infra/envs/org/versions.tf` (planned — `required_version = "~> 1.10"`, `hashicorp/aws ~> 5.0`, `backend "s3"` with `key = "org/terraform.tfstate"`, `encrypt = true`, `use_lockfile = true`, `default_tags` with `Environment = "org"`)
- `infra/envs/org/variables.tf` (planned — `aws_region`, `account_email_prefix`, `account_email_domain`, `account_name_prefix`, `enabled_accounts`, `allowed_regions`, `monthly_budget_limit_usd`, `budget_alert_emails`, `owner`, `tags`)
- `infra/envs/org/main.tf` (planned — `aws_organizations_organization`, OUs `Security`/`Workloads`/`NonProd`/`Prod`/`Sandbox`, 5 `aws_organizations_account` resources via `for_each`, `module "scp_guardrails"`, and `aws_budgets_budget`)
- `infra/envs/org/outputs.tf` (planned — `organization_id`, `organization_root_id`, `ou_ids`, `account_ids` map, `scp_ids`)
- `infra/envs/org/terraform.tfvars.example` (planned — sanitized placeholder example, zero real emails or account IDs)
- `infra/envs/org/backend.tfbackend.example` (planned — sanitized partial S3 backend template)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/aws-organizations-landing-zone.md` (planned — living capability baseline)
- `infra/modules/org-scp-guardrails/tests/org_scp_guardrails.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests)
- `tests/test_aws_organizations_contract.py` (planned — static security/cost guardrail checks + `terraform test` bridge + ADR-0006 check)

## Planned Interfaces

### Reusable Module: `infra/modules/org-scp-guardrails/`
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `organization_root_id` | `string` | *(required)* | Matches `^r-[0-9a-z]{4,32}$`. |
| `region_restricted_ou_ids` | `map(string)` | `{}` (`nullable = false`) | Map of label → OU ID (`^ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$`) for `RestrictAllowedRegions`. |
| `sandbox_ou_id` | `string` | `""` (`nullable = false`) | Optional OU ID for `SandboxCostAndScopeGuardrail` (attached when non-empty and enabled). |
| `allowed_regions` | `list(string)` | `["us-east-1"]` (`nullable = false`) | Non-empty list of valid AWS region names (`^[a-z]{2}-[a-z]+-[0-9]$`). |
| `enable_region_restriction` | `bool` | `true` (`nullable = false`) | Enables `RestrictAllowedRegions` SCP attachment. |
| `enable_sandbox_cost_guardrail` | `bool` | `true` (`nullable = false`) | Enables `SandboxCostAndScopeGuardrail` SCP on `sandbox_ou_id`. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional tags merged with provider `default_tags`. |

### Root Environment: `infra/envs/org/`
| Variable | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `aws_region` | `string` | *(required)* | Primary AWS region (`us-east-1`). |
| `account_email_prefix` | `string` | *(required)* | Email local part before `+` (supplied in gitignored `terraform.tfvars` only). |
| `account_email_domain` | `string` | *(required)* | Email domain (supplied in gitignored `terraform.tfvars` only). |
| `account_name_prefix` | `string` | `"platform-guardrails"` (`nullable = false`) | Prefix for AWS member account names (e.g. `platform-guardrails-dev`). |
| `enabled_accounts` | `set(string)` | `["security", "dev", "staging", "prod", "preview"]` (`nullable = false`) | Subset of the 5 defined member accounts (supports starting with 4 if Org quota `L-29A0C5DF` is initially 4). |
| `allowed_regions` | `list(string)` | `["us-east-1"]` (`nullable = false`) | Passed to `org-scp-guardrails`. |
| `monthly_budget_limit_usd` | `string` | `"5"` (`nullable = false`) | Monthly consolidated AWS Budget ceiling in USD (`> 0`). |
| `budget_alert_emails` | `list(string)` | *(required)* | Non-empty list of alert email addresses (supplied in gitignored `terraform.tfvars` only). |
| `owner` | `string` | `"platform-engineering"` (`nullable = false`) | Applied via provider `default_tags`. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags. |

## Local Activation Runbook (During Implementation PR)
1. **Check account quota first (Management Account):**
   ```zsh
   aws service-quotas get-service-quota \
     --service-code organizations \
     --quota-code L-29A0C5DF \
     --region us-east-1 \
     --query 'Quota.{Name:QuotaName,Value:Value}'
   ```
   *(If the quota is 4, set `enabled_accounts = ["security", "dev", "staging", "prod"]` initially, request the free quota bump to 6+ in AWS Service Quotas, then add `"preview"` once approved.)*
2. **Initialize `infra/envs/org/` against our existing S3 backend** (`org/terraform.tfstate`):
   - Copy `infra/envs/org/backend.tfbackend.example` → `backend.tfbackend` (gitignored) using your existing state bucket.
   - Copy `infra/envs/org/terraform.tfvars.example` → `terraform.tfvars` (gitignored) with your email prefix/domain and budget alert email.
3. **Plan, review carefully, and apply** (`terraform -chdir=infra/envs/org plan -out=org.tfplan` → inspect every OU, account email alias, SCP, and budget → `apply org.tfplan`).
4. **Verify:** Confirm `aws organizations list-accounts`, `aws organizations list-policies --filter SERVICE_CONTROL_POLICY`, and `aws budgets describe-budgets` reflect the expected topology and `terraform plan` reports `No changes`.

## Invariants
- Zero hardcoded personal email addresses, real AWS account IDs, or real S3 bucket names in tracked files (`*.tfvars` and `*.tfbackend` gitignored; `*.example` templates use placeholders only).
- Every `aws_organizations_account` sets `close_on_deletion = false`, `iam_user_access_to_billing = "DENY"`, and `lifecycle { ignore_changes = [role_name, iam_user_access_to_billing] }`.
- All 4 SCPs use `effect = "Deny"` exclusively (no unintended `Allow` grants), and `ProtectSecurityBaselineControls` preserves `OrganizationAccountAccessRole` ability to configure `s3:PutAccountPublicAccessBlock`.
- `infra/envs/org/versions.tf` pins Terraform `~> 1.10`, `hashicorp/aws ~> 5.0`, `backend "s3"` with `key = "org/terraform.tfstate"`, `encrypt = true`, `use_lockfile = true`, and standard `default_tags` (`Environment = "org"`).
- Total live idle AWS cost of `infra/envs/org/` is **\$0.00/month**.
- `python3 scripts/verify.py` passes cleanly offline with zero AWS credentials.

## Teardown & Rollback Steps
- **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/aws-organizations-spec`.
- **For future AWS rollback:**
  - SCPs, OUs (once empty), and `aws_budgets_budget` can be safely detached/destroyed via `terraform plan -destroy`.
  - **Important AWS Organization account note:** Member accounts set `close_on_deletion = false`, so removing an account from Terraform removes it from state without closing the AWS account (closing an AWS account is an intentional manual admin action with a 90-day post-closure period).
