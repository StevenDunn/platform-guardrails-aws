# ADR-0007: Reusable `guarded-kms-key`, `aws-security-baseline`, and `security` Account Stack

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Steven Dunn

## Context
With AWS Organizations, 5 member accounts (`security`, `dev`, `staging`, `prod`, `preview`), and root/OU Service Control Policies live (`ADR-0006`), we now need a reusable **AWS Security Baseline** module that can be deployed consistently across every member account—starting with the dedicated `security` member account—while honoring two strict requirements:

1. **Full production security architecture:** CloudTrail to encrypted S3, account-level S3 Block Public Access, EBS default encryption, CIS IAM password policy, IAM Access Analyzer, reusable KMS CMK support, and optional GuardDuty / Security Hub / AWS Config detection controls.
2. **Maximal cost guardrails ($0.00/month idle cost):** Every paid AWS resource (KMS CMKs at $1/key/month, GuardDuty after free trial, Security Hub, AWS Config, and CloudTrail CloudWatch Logs ingestion) must be implemented, Checkov-scanned, and unit-tested via offline `terraform test`, yet defaulted **off** in live environments so the platform costs `$0.00/month` at rest.

## Decision
Implement two reusable modules (`guarded-kms-key` and `aws-security-baseline`), deploy the `security` member account stack (`infra/envs/security/`), and establish a living CIS AWS Foundations Benchmark v3.0 control matrix (`docs/SECURITY_CONTROLS.md`):

1. **Reusable `infra/modules/guarded-kms-key/` Module:**
   - Provisions a hardened `aws_kms_key` + `aws_kms_alias` with `enable_key_rotation = true` (hardcoded; CIS 3.6 / `CKV_AWS_7`) and `deletion_window_in_days` validated between `7` and `30` (default `30`).
   - Builds a least-privilege key policy via `data "aws_iam_policy_document"` (account root admin statement + optional scoped `key_admin_arns`, `key_user_arns`, and service principals with `aws:SourceAccount` / `aws:SourceArn` conditions; zero `"*"` principals).
   - Exposes `key_id`, `key_arn`, and `alias_arn` so callers (`guarded-s3-bucket`, `aws-security-baseline`, and future Phase 6 VPC/ECS/ECR modules) can opt into CMKs cleanly whenever desired.

2. **Reusable `infra/modules/aws-security-baseline/` Module:**
   - **Always-on `$0.00/month` account controls:**
     - `aws_s3_account_public_access_block` with all four flags hardcoded `true` (CIS 2.1.4).
     - `aws_ebs_encryption_by_default` with `enabled = true` (CIS 2.2.1), plus conditional `aws_ebs_default_kms_key` when `enable_kms_cmk = true`.
     - `aws_iam_account_password_policy` enforcing CIS 1.8–1.9 (minimum length 14, upper/lower/number/symbol required, 90-day max age, reuse prevention 24).
     - `aws_accessanalyzer_analyzer` (`type = "ACCOUNT"` by default, configurable to `"ORGANIZATION"`) for external-access analysis (CIS 1.20, `$0.00/month`).
   - **Multi-region CloudTrail to encrypted S3 (`enable_cloudtrail`, default `true` — `$0.00/month` for first management-events trail):**
     - Provisions a hardened CloudTrail log bucket via `../guarded-s3-bucket` (inheriting Public Access Block, `BucketOwnerEnforced`, SSE-KMS + Bucket Keys, TLS-only policy, versioning, and lifecycle hygiene) merged with a least-privilege CloudTrail bucket policy (`cloudtrail.amazonaws.com` `s3:GetBucketAcl` and `s3:PutObject` conditioned on `aws:SourceArn` and `s3:x-amz-acl = "bucket-owner-full-control"`).
     - Configures `aws_cloudtrail` with `is_multi_region_trail = true`, `include_global_service_events = true`, and `enable_log_file_validation = true` (CIS 3.1–3.2).
     - Wires `kms_key_id` to `module.baseline_kms_key[0].key_arn` when `enable_kms_cmk = true`; when `enable_kms_cmk = false`, objects remain encrypted at rest via `guarded-s3-bucket`'s SSE-KMS (`aws/s3`) default encryption at `$0.00/month`.
   - **Cost-guarded paid service toggles (ALL `false` by default for `$0.00/month` idle cost; all verified `true` and `false` in offline `terraform test`):**
     - `enable_kms_cmk = false` ($1/mo/key when enabled)
     - `enable_guardduty = false` (creates `aws_guardduty_detector` when enabled)
     - `enable_security_hub = false` (creates `aws_securityhub_account` + CIS/FSBP standards subscriptions when enabled)
     - `enable_aws_config = false` (creates `aws_config_configuration_recorder`, IAM role, delivery channel, and recorder status when enabled)
     - `enable_cloudtrail_cloudwatch_logs = false` (creates CloudWatch Log Group + IAM delivery role when enabled)
   - Any Checkov checks requiring paid add-ons to be unconditionally active (e.g., `CKV_AWS_35` CMK on CloudTrail or `CKV_AWS_67` CloudWatch Logs on CloudTrail) may carry narrowly scoped inline `#checkov:skip` justifications pointing directly to `ADR-0007`'s `$0.00/month` toggle design only where Checkov cannot evaluate the conditional toggle statically.

3. **Cross-Account `infra/envs/security/` Root Stack:**
   - Placed under `infra/envs/security/` for automatic `scripts/verify.py` discovery (`terraform fmt`, `init -backend=false`, `validate`, `checkov`).
   - Uses our existing Management Account remote S3 state backend under isolated key `security/terraform.tfstate` (`encrypt = true`, `use_lockfile = true`, partial `*.tfbackend`), while `provider "aws"` assumes `arn:aws:iam::${var.security_account_id}:role/OrganizationAccountAccessRole` (with `security_account_id` supplied via gitignored `terraform.tfvars`—zero account IDs in Git).
   - Provisions a centralized S3 Server Access Logging bucket (`module "central_access_logs"` via `guarded-s3-bucket` with S3 Log Delivery bucket policy) and deploys `module "security_baseline"` wired to ship CloudTrail bucket access logs into `central_access_logs`, with all paid toggles defaulted `false` (`$0.00/month` idle).

4. **CIS Benchmark Traceability Matrix (`docs/SECURITY_CONTROLS.md`):**
   - Introduce `docs/SECURITY_CONTROLS.md` mapping implemented Terraform guardrails (OIDC, S3, Remote State, CI Plan Policy, AWS Organizations/SCPs, KMS, and Security Baseline) to CIS AWS Foundations Benchmark v3.0 controls and cost status, updated incrementally in Phases 6–9 for the Capstone portfolio.

## Consequences
- **Positive:**
  - Every member account (`security` now; `dev`, `staging`, `prod` in Phase 7a) consumes the exact same tested `aws-security-baseline` module.
  - True `$0.00/month` live AWS idle cost while retaining 100% tested, checkov-verified support for KMS CMKs, GuardDuty, Security Hub, AWS Config, and CloudWatch Logs whenever toggled on.
  - Cross-account `assume_role` pattern proves our multi-account Terraform workflow live before rolling out `dev`, `staging`, `prod`, and `preview`.
  - Clean separation between Management Account state storage (`security/terraform.tfstate`) and `security` member account resources.
- **Negative:**
  - While `enable_kms_cmk = false`, CloudTrail uses S3-managed SSE-KMS (`aws/s3`) rather than a dedicated CloudTrail CMK (explicitly documented as a cost guardrail toggle in `docs/SECURITY_CONTROLS.md`).
  - Requires keeping `security_account_id` in local gitignored `infra/envs/security/terraform.tfvars` (no hardcoded account IDs in Git).
- **Alternatives Rejected:**
  - *Enabling KMS CMKs, GuardDuty, Security Hub, and AWS Config unconditionally across all 5 accounts:* Violates the hard `$0.00/month` idle cost guardrail (~$30–$90+/month idle).
  - *Omitting GuardDuty / Security Hub / Config / KMS code entirely:* Fails the project specification's explicit requirement for reusable toggleable security baseline controls and CMK support.
  - *Storing Terraform state inside each member account:* Fragments state backend management and duplicates bootstrap buckets across 5 accounts; keeping centralized state keys in the hardened Management Account bucket (with per-key IAM isolation for CI) is simpler and already proven.
