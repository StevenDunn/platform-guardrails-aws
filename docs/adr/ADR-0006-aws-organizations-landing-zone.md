# ADR-0006: Multi-Account AWS Organizations Topology, SCP Guardrails & Consolidated Budget

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Steven Dunn

## Context
Our project scope requires isolated `dev`, `staging`, and `prod` AWS foundations, automated ephemeral PR preview environments, and an AWS Landing Zone security baseline—while enforcing maximal cost guardrails (**\$0.00/month** idle cost) and preparing clean multi-account blast-radius seams for downstream workloads (container supply chain, observability, and PostgreSQL operations).

Hosting `dev`, `staging`, `prod`, security logging, and automated PR previews inside a single AWS account relies purely on IAM naming conventions for isolation. Splitting them across dedicated AWS accounts managed by **AWS Organizations** establishes hard AWS account boundaries and enables **Service Control Policies (SCPs)** that cannot be bypassed even by an IAM administrator inside a member account—at **\$0.00/month** AWS cost.

## Decision
Convert our existing standalone AWS account into the **AWS Organizations Management Account** and manage the organization topology, 5 member accounts, SCPs, and consolidated budget via Terraform:

1. **Dedicated Root Stack (`infra/envs/org/`):**
   - Place the organization stack under `infra/envs/org/` so `scripts/verify.py` automatically discovers and validates it offline (`terraform fmt -check`, `init -backend=false`, `validate`, `checkov`) without modifying Copier-managed scripts.
   - Store state in our existing `ADR-0004` remote S3 backend under an isolated key (`org/terraform.tfstate`, `encrypt = true`, `use_lockfile = true`, partial `*.tfbackend` config), pinned to Terraform `~> 1.10` and `hashicorp/aws ~> 5.0`.
   - Keep the Management Account strictly for organization administration, remote Terraform state bootstrap, and consolidated billing—no application workloads.

2. **Organizational Unit (OU) Hierarchy & 5 Member Accounts:**
   - Enable AWS Organizations with `feature_set = "ALL"` and `enabled_policy_types = ["SERVICE_CONTROL_POLICY"]`, pre-enabling zero-cost trusted service access for `cloudtrail.amazonaws.com`, `access-analyzer.amazonaws.com`, `config.amazonaws.com`, `guardduty.amazonaws.com`, and `securityhub.amazonaws.com`.
   - Organize member accounts into three top-level OUs (with nested workload isolation):
     - **`Security` OU:** `security` account (central encrypted CloudTrail/access-log archive and delegated security admin target).
     - **`Workloads` OU → `NonProd` OU:** `dev` and `staging` accounts.
     - **`Workloads` OU → `Prod` OU:** `prod` account.
     - **`Sandbox` OU:** `preview` account (dedicated hard blast-radius boundary for automated ephemeral PR preview environments).
   - Construct unique per-account root emails dynamically from local gitignored variables (`account_email_prefix` + `account_email_domain`, e.g., Gmail `+` aliases) so personal email addresses are never committed to Git.
   - Enforce safe account lifecycle defaults on every `aws_organizations_account`: `close_on_deletion = false`, `iam_user_access_to_billing = "DENY"`, `role_name = "OrganizationAccountAccessRole"`, and `lifecycle { ignore_changes = [role_name, iam_user_access_to_billing] }` (preventing AWS read-back drift/replacement).

3. **Reusable SCP Guardrails Module (`infra/modules/org-scp-guardrails/`):**
   - Implement four focused `Deny`-only SCPs (remembering SCPs apply strictly to member accounts, never the Management Account):
     1. **`DenyLeaveOrgAndRootUsage` (Organization Root):** Blocks `organizations:LeaveOrganization` and blocks all actions when `aws:PrincipalArn` matches `arn:aws:iam::*:root`, enforcing IAM role access over member-account root credentials.
     2. **`ProtectSecurityBaselineControls` (Organization Root):** Blocks `ec2:DisableEbsEncryptionByDefault`, `cloudtrail:StopLogging`, `cloudtrail:DeleteTrail`, `access-analyzer:DeleteAnalyzer`, `guardduty:DeleteDetector`, `securityhub:DisableSecurityHub`, and blocks `s3:PutAccountPublicAccessBlock` for all principals except `arn:aws:iam::*:role/OrganizationAccountAccessRole` (allowing baseline deployment while preventing member-account workloads from weakening account-level S3 Public Access Block).
     3. **`RestrictAllowedRegions` (`Workloads` and `Sandbox` OUs):** Denies non-global AWS actions outside `var.allowed_regions` (default `["us-east-1"]`) via `StringNotEquals` on `aws:RequestedRegion` with `not_actions` exempting AWS global services (`iam:*`, `sts:*`, `organizations:*`, `budgets:*`, `ce:*`, `route53:*`, `cloudfront:*`, `support:*`, `account:*`, `waf:*`, `shield:*`).
     4. **`SandboxCostAndScopeGuardrail` (`Sandbox` / `preview` OU only):** Denies high-cost or out-of-scope resources inside the ephemeral PR preview account (`ec2:CreateNatGateway`, `rds:CreateDBInstance`, `rds:CreateDBCluster`, `eks:*`, `redshift:*`, `sagemaker:*`, `emr:*`), guaranteeing a faulty PR preview cannot incur runaway idle costs.

4. **Consolidated AWS Budget Guardrail (\$0.00/month):**
   - Provision a monthly consolidated cost `aws_budgets_budget` in the Management Account (free for the first 2 budgets per account) covering all 6 accounts, with configurable `monthly_budget_limit_usd` (default `"5"`) and email notifications (`budget_alert_emails` supplied via gitignored `terraform.tfvars`) at **80% forecasted** and **100% actual** spend.

5. **Account Quota Resilience:**
   - Because newly enabled AWS Organizations sometimes start with a default quota of 4 member accounts (`L-29A0C5DF`), `infra/envs/org/` accepts an `enabled_accounts` set/map (defaulting to all 5: `security`, `dev`, `staging`, `prod`, `preview`) so if an account initially hits a 4-account quota, `preview` can be deferred cleanly until AWS approves the free quota increase without rewriting Terraform code.

## Consequences
- **Positive:**
  - True AWS account-level blast-radius isolation across `security`, `dev`, `staging`, `prod`, and ephemeral `preview` environments.
  - Non-bypassable SCP guardrails protect regions, baseline security controls, and sandbox cost boundaries across member accounts.
  - **\$0.00/month** live AWS cost (Organizations, OUs, member accounts, SCPs, and consolidated Budgets are all free).
  - Zero personal emails, account IDs, or static credentials committed to Git.
- **Negative:**
  - Transitioning the existing live `dev` OIDC resources from the Management Account to the new `dev` member account will require a clean cutover during Phase 7a (and retiring the temporary Management Account `dev` OIDC role once `dev` member account OIDC is verified).
  - AWS Organizations member accounts cannot be instantaneously deleted (closing an account enters a 90-day closure period), so `close_on_deletion = false` is mandatory and naming/OU design must be intentional upfront.
- **Alternatives Rejected:**
  - *Single-account logical isolation:* Weaker blast-radius containment—cannot enforce AWS SCPs or prevent a compromised PR preview from enumerating or colliding with `prod` account-level settings.
  - *Enabling AWS Control Tower:* Opinionated click-ops setup that creates opaque CloudFormation stacks, adds Config/Log Archive costs (~\$30–\$60+/mo), and conflicts with pure Terraform-owned Landing Zone pedagogy.
  - *Committing member root emails in `.tf` files:* Leaks personal PII into a public repository.
