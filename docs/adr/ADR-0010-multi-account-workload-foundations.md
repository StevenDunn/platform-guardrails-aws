# ADR-0010: Isolated Multi-Account Workload Foundations (`dev`, `staging`, `prod`) & Cross-Account State Access

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Steven Dunn
- **Extends / Supersedes (in part):** [ADR-0005](ADR-0005-ci-terraform-plan-workflow.md) (evolves `dev` from Management-Account OIDC-only into dedicated multi-account workload foundations across `dev`, `staging`, and `prod` member accounts)

## Context
All nine reusable guardrail modules (`github-oidc-role`, `guarded-s3-bucket`, `org-scp-guardrails`, `guarded-kms-key`, `aws-security-baseline`, `guarded-vpc`, `guarded-security-group`, `guarded-ecr-repo`, `guarded-ecs-fargate`) are merged and verified, and our AWS Organizations landing zone (`ADR-0006`) has vended five active member accounts (`security`, `dev`, `staging`, `prod`, `preview`). However:

1. `infra/envs/dev` still provisions only a single OIDC role inside the **Management Account**, and `infra/envs/staging` and `infra/envs/prod` do not yet exist.
2. Central remote Terraform state (`infra/envs/bootstrap`) resides in the Management Account encrypted with the AWS-managed `aws/s3` KMS key (`$0.00/month`). Because AWS forbids cross-account use of the AWS-managed `alias/aws/s3` key policy, a member-account GitHub Actions OIDC role cannot directly decrypt or lock `<env>/terraform.tfstate` in the Management Account's bucket without either switching to a paid KMS CMK (`$1/month`) or assuming a narrowly scoped state-access IAM role inside the Management Account.
3. Duplicating ~300 lines of wiring across `dev`, `staging`, `prod` (and future `preview`) invites configuration drift between environments.

## Decision
Implement a composable **`infra/modules/workload-foundation/`** module, add per-environment cross-account state-access IAM roles to **`infra/envs/bootstrap/`**, migrate **`infra/envs/dev/`** into the dedicated `dev` member account, and provision **`infra/envs/staging/`** and **`infra/envs/prod/`** into their dedicated AWS Organizations member accounts—all at **`$0.00/month` live idle cost**:

1. **Zero-Cost Cross-Account Remote State Access in `infra/envs/bootstrap/`:**
   - Keep the existing `tfstate_bucket` (`guarded-s3-bucket`, SSE-KMS `aws/s3`, `$0.00/month`) untouched.
   - Add an optional `workload_state_access_roles` map variable in `infra/envs/bootstrap/`. For each registered environment (`dev`, `staging`, `prod`, and future `preview`), provision a dedicated, free IAM role `tfstate-access-<env>` in the Management Account:
     - **Trust Policy:** Permits `sts:AssumeRole` **exclusively** from that environment's member-account GitHub OIDC role (`arn:aws:iam::<member-account-id>:role/<oidc-role-name>`).
     - **Inline Policy:** Grants `s3:ListBucket` (conditioned on `s3:prefix` for that environment's state key + `.tflock`), `s3:GetObject` on that environment's state key + `.tflock`, and `s3:PutObject`/`s3:DeleteObject` strictly on `.tflock` by default (`allow_state_write = false`; opt-in `true` only for automated ephemeral preview apply/destroy workflows).
   - GitHub Actions CI passes `-backend-config="assume_role={role_arn=\"<tfstate-access-role-arn>\"}"` during `terraform init` so state access executes inside the Management Account (same account as `aws/s3`) while `provider "aws"` operates directly inside the member account using OIDC credentials.

2. **Reusable `infra/modules/workload-foundation/` Composition Module (`$0.00/month` Idle):**
   Composes all six workload guardrail layers with zero copy-paste drift:
   - **`aws-security-baseline` + dedicated SSE-S3 `access_logs` bucket:** Account-level S3 Block Public Access, EBS default encryption, CIS IAM password policy, `ACCOUNT` IAM Access Analyzer, and multi-region CloudTrail (first management trail per member account is `$0.00/month`) with all five paid add-ons (`enable_kms_cmk`, `enable_guardduty`, `enable_security_hub`, `enable_aws_config`, `enable_cloudtrail_cloudwatch_logs`) defaulted to `false`.
   - **`guarded-vpc`:** 3-tier multi-AZ subnets (`public`, `private_app`, `private_data`), locked-down default SG (CIS 5.4), free S3/DynamoDB Gateway Endpoints, free `aws_db_subnet_group`, and all paid toggles (`enable_nat_gateway`, `interface_endpoints`, `enable_flow_logs`) defaulted to `false`/`[]`.
   - **`guarded-security-group`:** Private application security group (`allow_public_web_ingress = false`) allowing internal VPC CIDR ingress on the application port and explicit egress only.
   - **`guarded-ecr-repo`:** Immutable, scan-on-push, AES256 (`$0/month`), bounded lifecycle repository (`<name_prefix>-app`).
   - **`guarded-ecs-fargate`:** Hardened non-root, read-only root FS Fargate cluster/task/service wired to `private_app` subnets, the app security group, and the ECR repository at `desired_count = 0`, `enable_container_insights = false`, and `enable_execute_command = false` (`$0.00/month` idle).
   - **`github-oidc-role`:** Per-account GitHub OIDC provider + read-only `plan` IAM role (`github-actions-<env>-plan`) using immutable `ADR-0002` repo IDs and `ADR-0009` environment/branch claim builders, with an explicit metadata-only read policy (zero data-plane S3/secret reads, zero write permissions) plus `sts:AssumeRole` scoped strictly to its single Management-Account `tfstate-access-<env>` role ARN.

3. **Isolated Root Environment Stacks (`infra/envs/{dev,staging,prod}`):**
   - **Non-Overlapping CIDRs (`ADR-0008`):** `dev = 10.10.0.0/16`, `staging = 10.20.0.0/16`, `prod = 10.30.0.0/16`.
   - **Per-Environment OIDC Trust Boundaries:**
     - `dev`: `allowed_environments = ["dev"]`, `allowed_branches = ["main"]`, `allow_pull_requests = true` (supports automated PR plans).
     - `staging`: `allowed_environments = ["staging"]`, `allowed_branches = ["main"]`, `allow_pull_requests = false`.
     - `prod`: `allowed_environments = ["prod"]`, `allowed_branches = []`, `allow_pull_requests = false` (strictly gated by the `prod` GitHub Environment).
   - **Dual-Mode AWS Provider (`versions.tf`):**
     - Uses `assume_role { role_arn = var.assume_role_arn != "" ? var.assume_role_arn : null }` so local admin applies from the Management Account assume `OrganizationAccountAccessRole` into the target member account, while GitHub Actions CI leaves `assume_role_arn = ""` and operates directly via the member account's OIDC credentials.
     - Sets `allowed_account_ids = var.target_account_id != "" ? [var.target_account_id] : null` to prevent accidental cross-account applies.
   - **Clean `dev` Migration (Zero Orphaned Resources):** Before applying the new `dev` stack in the `dev` member account, destroy the legacy 3-resource Management-Account OIDC stack from `dev/terraform.tfstate`, apply `tfstate-access-{dev,staging,prod}` in `infra/envs/bootstrap`, then apply `dev`, `staging`, and `prod` into their member accounts and update `.github/workflows/terraform-plan-dev.yml` + GitHub Actions variables to point to the `dev` member account.

## Consequences
- **Positive:**
  - True AWS account blast-radius isolation across `security`, `dev`, `staging`, and `prod` with consistent security baselines, non-overlapping VPC CIDRs, immutable ECR repos, hardened Fargate foundations, and environment-scoped OIDC roles.
  - Preserves `$0.00/month` idle AWS cost across all 6 accounts (no KMS CMK fee, no NAT Gateways, no Interface Endpoints, no running Fargate tasks, no paid security add-ons).
  - `infra/modules/workload-foundation/` eliminates drift across environments and directly powers ephemeral `preview` stacks in the next phase.
- **Negative:**
  - Migrating `dev` out of the Management Account requires a one-time ordered cutover (destroy legacy 3 Management-Account OIDC resources -> update `bootstrap` -> apply `dev` in member account -> update `AWS_OIDC_ROLE_ARN` and `TF_STATE_ROLE_ARN_DEV` repo variables).
  - Read-only `terraform plan` refresh policies across 9 AWS services require explicit `Describe*`/`Get*`/`List*` maintenance whenever new resource types are added to `workload-foundation`.
- **Alternatives Rejected:**
  - *Provisioning a separate S3 state bucket in each member account:* Triples bootstrap state overhead and complicates central state auditing/lifecycle management.
  - *Changing `bootstrap` state bucket from SSE-KMS to SSE-S3 (`AES256`) for cross-account bucket policies:* Weakens Checkov `CKV_AWS_145` compliance on Terraform state storage.
  - *Attaching AWS managed `ReadOnlyAccess` to CI OIDC roles:* Grants data-plane `s3:GetObject` across every bucket in the account (including CloudTrail audit logs), violating least privilege.
