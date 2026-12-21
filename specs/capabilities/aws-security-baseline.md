# Capability Baseline: Guarded KMS Key, AWS Security Baseline & `security` Account Stack

- **Status:** Active (merged on `main`; `$0.00/month` live idle cost with paid toggles off)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0003](../../docs/adr/ADR-0003-guarded-s3-bucket.md), [ADR-0004](../../docs/adr/ADR-0004-remote-terraform-state.md), [ADR-0006](../../docs/adr/ADR-0006-aws-organizations-landing-zone.md), [ADR-0007](../../docs/adr/ADR-0007-aws-security-baseline.md)
- **CIS Matrix:** [docs/SECURITY_CONTROLS.md](../../docs/SECURITY_CONTROLS.md)
- **Implementation:**
  - Reusable KMS module: `infra/modules/guarded-kms-key/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Reusable Security Baseline module: `infra/modules/aws-security-baseline/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Cross-account `security` root stack: `infra/envs/security/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `terraform.tfvars.example`, `backend.tfbackend.example`)

## Purpose
Provide a reusable, CIS AWS Foundations Benchmark v3.0-aligned security baseline module deployable across every AWS Organizations member account (`security`, `dev`, `staging`, `prod`, `preview`) while preserving a strict `$0.00/month` idle AWS bill through opt-in toggles for paid services.

## Modules & Controls

### 1. `infra/modules/guarded-kms-key/`
- Provisions `aws_kms_key.this` with hardcoded `enable_key_rotation = true` (CIS 3.6 / `CKV_AWS_7`), `deletion_window_in_days` validated `7..30` (default `30`), and `aws_kms_alias.this` (`alias/<alias_name>`).
- Generates a least-privilege key policy (`EnableRootAccountPermissions` + optional explicit `key_admin_arns`, `key_user_arns`, and `aws:SourceAccount`/`aws:SourceArn`-conditioned `service_principals`; zero `"*"` principals).
- Carries narrow `CKV_AWS_109`, `CKV_AWS_111`, and `CKV_AWS_356` skips solely on the KMS resource key policy (AWS KMS specification requires `Resource: "*"` scoped to the key itself).

### 2. `infra/modules/aws-security-baseline/`
- **Always-on `$0.00/month` account guardrails:**
  - `aws_s3_account_public_access_block.this` (all 4 flags hardcoded `true`, CIS 2.1.4)
  - `aws_ebs_encryption_by_default.this` (`enabled = true`, CIS 2.2.1; plus conditional `aws_ebs_default_kms_key` when `enable_kms_cmk = true`)
  - `aws_iam_account_password_policy.this` (min length `14`, upper/lower/number/symbol, `90`d max age, reuse prevention `24`, CIS 1.8–1.9)
  - `aws_accessanalyzer_analyzer.this` (`ACCOUNT` or `ORGANIZATION` external-access analyzer, CIS 1.20)
  - Multi-region `aws_cloudtrail.this` (`is_multi_region_trail = true`, `include_global_service_events = true`, `enable_log_file_validation = true`, CIS 3.1–3.2) delivering to an encrypted `guarded-s3-bucket` (`enable_cloudtrail = true` default; `$0.00/mo` for 1st management trail)
- **Opt-in paid toggles (ALL `false` by default for `$0.00/month` live idle cost):**
  - `enable_kms_cmk` (`$1/mo/key`): instantiates `../guarded-kms-key` and wires CMK into CloudTrail, S3, EBS default KMS key, and optional CloudWatch Logs.
  - `enable_guardduty`: creates `aws_guardduty_detector` (`FIFTEEN_MINUTES` publishing).
  - `enable_security_hub`: creates `aws_securityhub_account` + CIS AWS Foundations Benchmark v3.0 and AWS FSBP standards subscriptions.
  - `enable_aws_config`: creates least-privilege Config IAM role, `aws_config_configuration_recorder` (`all_supported = true`), `aws_config_delivery_channel`, and recorder status (requires `enable_cloudtrail = true`).
  - `enable_cloudtrail_cloudwatch_logs`: creates `aws_cloudwatch_log_group` (365-day retention) and least-privilege delivery role.
- Documented `ADR-0007` cost-guardrail Checkov skips: `CKV_AWS_35`, `CKV_AWS_252`, `CKV2_AWS_10` on `aws_cloudtrail.this`; `CKV_AWS_158` on `aws_cloudwatch_log_group.cloudtrail`; `CKV2_AWS_3` on `aws_guardduty_detector.this`.

### 3. Cross-Account `infra/envs/security/`
- **State & Auth:** Stores remote state in the Management Account S3 bucket under `security/terraform.tfstate` (`Terraform ~> 1.10`, `encrypt = true`, `use_lockfile = true`, partial `*.tfbackend`), while `provider "aws"` assumes `arn:aws:iam::${var.security_account_id}:role/OrganizationAccountAccessRole` inside the `security` member account (`default_tags` with `Environment = "security"`).
- **Central Access-Log Destination (`central_access_logs`):** Dedicated SSE-S3 (`AES256`) bucket (required by AWS `logging.s3.amazonaws.com`, which does not support SSE-KMS destination buckets) with all 4 Public Access Block flags `true`, `BucketOwnerEnforced`, versioning, lifecycle hygiene, and TLS-only + `aws:SourceAccount`-scoped delivery policy.
- **Baseline Wiring:** Instantiates `module "security_baseline"` shipping CloudTrail bucket server access logs to `central_access_logs`, with all paid toggles defaulted `false`.

## Security & Cost Invariants
1. Zero real 12-digit AWS account IDs or bucket names committed in tracked files.
2. All 5 paid toggles default to `false` across both `aws-security-baseline` and `infra/envs/security/`, guaranteeing `$0.00/month` idle AWS cost.
3. All account-level protections (`aws_s3_account_public_access_block`, `aws_ebs_encryption_by_default`, `aws_iam_account_password_policy`, `aws_accessanalyzer_analyzer`) are always active and protected from member-account tampering by `ADR-0006`'s `ProtectSecurityBaselineControls` SCP.
