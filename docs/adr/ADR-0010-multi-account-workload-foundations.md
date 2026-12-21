# ADR-0010: Isolated Multi-Account Workload Foundations (`dev`, `staging`, `prod`) & Shared-CMK Cross-Account State Access

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Steven Dunn
- **Extends / Supersedes (in part):** [ADR-0005](ADR-0005-ci-terraform-plan-workflow.md) (evolves `dev` from Management-Account OIDC-only into dedicated multi-account workload foundations across `dev`, `staging`, and `prod` member accounts)

## Context
All nine reusable guardrail modules (`github-oidc-role`, `guarded-s3-bucket`, `org-scp-guardrails`, `guarded-kms-key`, `aws-security-baseline`, `guarded-vpc`, `guarded-security-group`, `guarded-ecr-repo`, `guarded-ecs-fargate`) are merged and verified, and our AWS Organizations landing zone (`ADR-0006`) has vended five active member accounts (`security`, `dev`, `staging`, `prod`, `preview`). However:

1. `infra/envs/dev` still provisions only a single OIDC role inside the **Management Account**, and `infra/envs/staging` and `infra/envs/prod` do not yet exist.
2. Central remote Terraform state (`infra/envs/bootstrap`) resides in the Management Account currently encrypted with the AWS-managed `aws/s3` KMS key. AWS forbids cross-account use of the immutable `alias/aws/s3` key policy, so member-account GitHub Actions OIDC roles cannot read or lock `<env>/terraform.tfstate` directly unless the state bucket uses a **customer-managed KMS key (CMK)**.
3. Provisioning one shared CMK (`$1.00/month`) in `infra/envs/bootstrap` via our existing `guarded-kms-key` module eliminates cross-account STS role-chaining hops in `backend "s3"`, keeps CI workflows single-hop, strengthens CIS 3.6 encryption compliance on Terraform state, and keeps all workload accounts (`dev`, `staging`, `prod`) strictly at **`$0.00/month` idle**.
4. Duplicating ~300 lines of wiring across `dev`, `staging`, `prod` (and future `preview`) invites configuration drift between environments.

## Decision
Upgrade `infra/envs/bootstrap/` to encrypt the central state bucket with a single shared `$1.00/month` `guarded-kms-key` CMK and cross-account per-prefix grants, implement a composable **`infra/modules/workload-foundation/`** module, migrate **`infra/envs/dev/`** into the dedicated `dev` member account, and provision **`infra/envs/staging/`** and **`infra/envs/prod/`** into their dedicated AWS Organizations member accounts:

1. **Single-Hop Cross-Account Remote State via Shared CMK (`$1.00/month`) in `infra/envs/bootstrap/`:**
   - Provision one customer-managed KMS key (`module "tfstate_kms_key"` via `infra/modules/guarded-kms-key/`, annual rotation hardcoded, `$1.00/month` flat across all accounts) and wire its ARN into `module.tfstate_bucket.kms_key_arn` (existing `guarded-s3-bucket` already supports `kms_key_arn` and `additional_policy_json` with zero changes!).
   - Extend `infra/modules/guarded-kms-key/` with one backward-compatible optional input (`additional_policy_json = ""`, `nullable = false`, merged via `source_policy_documents`) so `bootstrap` can attach narrowly conditioned cross-account KMS statements cleanly.
   - Add an optional `workload_state_principals` map variable in `infra/envs/bootstrap/` (keyed by environment: `dev`, `staging`, `prod`, and future `preview`). For each entry, grant **single-hop** cross-account state access using AWS's resilient `account root + aws:PrincipalArn` pattern (avoiding both chicken-and-egg `MalformedPolicyDocumentException` before member roles exist and stale `AROA...` principal IDs if a role is recreated):
     - **S3 Bucket Policy (`additional_policy_json` on `tfstate_bucket`):** Grants `s3:ListBucket` (conditioned on `s3:prefix` for that environment's exact state key + `.tflock`), `s3:GetObject` on that environment's state key + `.tflock`, and `s3:PutObject`/`s3:DeleteObject` strictly on `.tflock` by default (`allow_state_write = false`; opt-in `true` only for automated ephemeral preview apply/destroy workflows), conditioned on `ArnEquals(aws:PrincipalArn = arn:aws:iam::<member-account-id>:role/<oidc-role-name>)`.
     - **KMS Key Policy (`additional_policy_json` on `tfstate_kms_key`):** Grants `kms:Decrypt`, `kms:DescribeKey`, and `kms:GenerateDataKey*` to the registered member-account OIDC roles, conditioned on `aws:PrincipalArn`, `kms:ViaService = s3.<region>.amazonaws.com`, and `kms:EncryptionContext:aws:s3:arn = arn:aws:s3:::<state-bucket-name>` (matching S3 Bucket Keys' bucket-level encryption context when `bucket_key_enabled = true`).
   - **Result for GitHub Actions CI:** Each member account's OIDC role authenticates once into its own account and `terraform init` accesses `s3://<TF_STATE_BUCKET>/<env>/terraform.tfstate` directly with zero backend `assume_role` hop and zero extra `TF_STATE_ROLE_ARN_*` variables.

2. **Reusable `infra/modules/workload-foundation/` Composition Module (`$0.00/month` Idle per Account):**
   Composes all six workload guardrail layers with zero copy-paste drift:
   - **`aws-security-baseline` + dedicated SSE-S3 `access_logs` bucket:** Account-level S3 Block Public Access, EBS default encryption, CIS IAM password policy, `ACCOUNT` IAM Access Analyzer, and multi-region CloudTrail (first management trail per member account is `$0.00/month`) with all five paid add-ons (`enable_kms_cmk`, `enable_guardduty`, `enable_security_hub`, `enable_aws_config`, `enable_cloudtrail_cloudwatch_logs`) defaulted to `false`.
   - **`guarded-vpc`:** 3-tier multi-AZ subnets (`public`, `private_app`, `private_data`), locked-down default SG (CIS 5.4), free S3/DynamoDB Gateway Endpoints, free `aws_db_subnet_group`, and all paid toggles (`enable_nat_gateway`, `interface_endpoints`, `enable_flow_logs`) defaulted to `false`/`[]`.
   - **`guarded-security-group`:** Private application security group (`allow_public_web_ingress = false`) allowing internal VPC CIDR ingress on the application port and explicit egress only.
   - **`guarded-ecr-repo`:** Immutable, scan-on-push, AES256 (`$0/month`), bounded lifecycle repository (`<name_prefix>-app`).
   - **`guarded-ecs-fargate`:** Hardened non-root, read-only root FS Fargate cluster/task/service wired to `private_app` subnets, the app security group, and the ECR repository at `desired_count = 0`, `enable_container_insights = false`, and `enable_execute_command = false` (`$0.00/month` idle).
   - **`github-oidc-role`:** Per-account GitHub OIDC provider + read-only `plan` IAM role (`github-actions-<env>-plan`) using immutable `ADR-0002` repo IDs and `ADR-0009` environment/branch claim builders, with an explicit metadata-only read policy (zero data-plane S3/secret reads on workload buckets, zero write permissions except `.tflock`) plus scoped S3 state-key & KMS state-CMK permissions (`kms:ViaService = s3.<region>.amazonaws.com`).

3. **Isolated Root Environment Stacks (`infra/envs/{dev,staging,prod}`):**
   - **Non-Overlapping CIDRs (`ADR-0008`):** `dev = 10.10.0.0/16`, `staging = 10.20.0.0/16`, `prod = 10.30.0.0/16`.
   - **Per-Environment OIDC Trust Boundaries:**
     - `dev`: `allowed_environments = ["dev"]`, `allowed_branches = ["main"]`, `allow_pull_requests = true` (supports automated PR plans).
     - `staging`: `allowed_environments = ["staging"]`, `allowed_branches = ["main"]`, `allow_pull_requests = false`.
     - `prod`: `allowed_environments = ["prod"]`, `allowed_branches = []`, `allow_pull_requests = false` (strictly gated by the `prod` GitHub Environment).
   - **Dual-Mode AWS Provider (`versions.tf`):**
     - Uses `assume_role { role_arn = var.assume_role_arn != "" ? var.assume_role_arn : null }` so local admin applies from the Management Account assume `OrganizationAccountAccessRole` into the target member account, while GitHub Actions CI leaves `assume_role_arn = ""` and operates directly via the member account's OIDC credentials.
     - Sets `allowed_account_ids = var.target_account_id != "" ? [var.target_account_id] : null` to prevent accidental cross-account applies.
   - **Clean `dev` Migration (Zero Orphaned Resources):** Before applying the new `dev` stack in the `dev` member account, destroy the legacy 3-resource Management-Account OIDC stack from `dev/terraform.tfstate`, apply `infra/envs/bootstrap` to create the shared state CMK + cross-account S3/KMS grants, apply `dev`, `staging`, and `prod` into their member accounts (each state file is immediately written encrypted under the new CMK), and update `AWS_OIDC_ROLE_ARN` + `TF_STATE_KMS_KEY_ARN` repo variables so `Terraform Plan (dev)` runs live end-to-end against the `dev` member account.

## Consequences
- **Positive:**
  - Single-hop GitHub Actions OIDC authentication with zero backend `assume_role` plumbing and zero extra Management-Account IAM roles.
  - True AWS account blast-radius isolation across `security`, `dev`, `staging`, and `prod` with consistent security baselines, non-overlapping VPC CIDRs, immutable ECR repos, hardened Fargate foundations, and environment-scoped OIDC roles.
  - Upgrades remote Terraform state encryption to a customer-managed, auto-rotated KMS CMK (`guarded-kms-key`, CIS 3.6) with `kms:ViaService` + `kms:EncryptionContext:aws:s3:arn` conditions, while keeping all workload accounts strictly at `$0.00/month` idle (total platform idle cost = `$1.00/month` for the single shared state CMK).
  - `infra/modules/workload-foundation/` eliminates drift across environments and directly powers ephemeral `preview` stacks in the next phase.
- **Negative:**
  - Adds `$1.00/month` fixed cost for the single shared Terraform state CMK in `infra/envs/bootstrap` (explicitly approved by decider; KMS API calls stay within AWS Free Tier).
  - Migrating `dev` out of the Management Account requires a one-time ordered cutover (destroy legacy 3 Management-Account OIDC resources -> apply `bootstrap` CMK & cross-account grants -> apply `dev`/`staging`/`prod` in member accounts -> update GitHub Actions variables).
- **Alternatives Rejected:**
  - *Cross-account `tfstate-access-<env>` IAM roles in Management Account under `aws/s3`:* Avoids `$1.00/month` but requires per-environment Management-Account IAM roles, two-hop STS chaining in `backend "s3"`, extra `TF_STATE_ROLE_ARN_*` CI variables, and remains on AWS-managed encryption.
  - *Provisioning a separate S3 state bucket in each member account:* Triples bootstrap state overhead and complicates central state auditing/lifecycle management.
  - *Attaching AWS managed `ReadOnlyAccess` to CI OIDC roles:* Grants data-plane `s3:GetObject` across every bucket in the account (including CloudTrail audit logs), violating least privilege.
