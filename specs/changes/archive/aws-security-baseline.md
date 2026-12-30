# Change Plan: Reusable `guarded-kms-key`, `aws-security-baseline`, and `security` Account Stack (Phase 5b)

## Goal
Implement the reusable `guarded-kms-key` and `aws-security-baseline` Terraform modules (per `ADR-0007`), deploy the cross-account `infra/envs/security/` stack into the `security` member account at **$0.00/month** live idle cost, and create `docs/SECURITY_CONTROLS.md` mapping implemented guardrails to CIS AWS Foundations Benchmark v3.0 controls.

*(This PR delivers ADR-0007 and this change plan only. Module code, `infra/envs/security/`, `docs/SECURITY_CONTROLS.md`, capability baseline docs, and automated unit/contract tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0007-aws-security-baseline.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0007)
- `specs/changes/aws-security-baseline.md` (add — this change plan)

### Planned Implementation PR
- `infra/modules/guarded-kms-key/{versions,variables,main,outputs}.tf` (planned — CMK with hardcoded `enable_key_rotation = true`, 7–30d deletion window, least-privilege key policy, alias)
- `infra/modules/aws-security-baseline/{versions,variables,main,outputs}.tf` (planned — S3 Account Public Access Block, EBS default encryption, CIS IAM password policy, IAM Access Analyzer, multi-region CloudTrail to encrypted `guarded-s3-bucket`, plus `$0`-default toggles for `enable_kms_cmk`, `enable_guardduty`, `enable_security_hub`, `enable_aws_config`, `enable_cloudtrail_cloudwatch_logs`)
- `infra/envs/security/{versions,variables,main,outputs}.tf` (planned — cross-account `assume_role` into `security` member account, isolated S3 backend `security/terraform.tfstate`, centralized S3 access-logging bucket, and `aws-security-baseline` with paid toggles off)
- `infra/envs/security/terraform.tfvars.example` & `infra/envs/security/backend.tfbackend.example` (planned — sanitized placeholder templates, zero account IDs or bucket names)
- `docs/SECURITY_CONTROLS.md` (planned — CIS AWS Foundations Benchmark v3.0 control mapping across Phases 1–5b)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/aws-security-baseline.md` (planned — living capability baseline)
- `infra/modules/guarded-kms-key/tests/guarded_kms_key.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests)
- `infra/modules/aws-security-baseline/tests/aws_security_baseline.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests covering `$0` defaults, all paid toggles enabled, and input validations)
- `tests/test_aws_security_baseline_contract.py` (planned — static security/cost invariants + `terraform test` bridges + `SECURITY_CONTROLS.md` & `ADR-0007` checks)

## Planned Interfaces

### Module 1: `infra/modules/guarded-kms-key/`
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `alias_name` | `string` | *(required)* | KMS alias suffix (without `alias/`, matches `^[a-zA-Z0-9/_-]+$`). |
| `description` | `string` | *(required)* | Non-empty human-readable description of the CMK purpose. |
| `deletion_window_in_days` | `number` | `30` (`nullable = false`) | `7 <= value <= 30`. |
| `key_admin_arns` | `list(string)` | `[]` (`nullable = false`) | Optional explicit IAM ARNs granted key administration (`kms:*` management). |
| `key_user_arns` | `list(string)` | `[]` (`nullable = false`) | Optional explicit IAM ARNs granted cryptographic usage (`Encrypt`/`Decrypt`/`GenerateDataKey*`/`DescribeKey`). |
| `service_principals` | `list(object({ service = string, actions = list(string), source_arns = optional(list(string), []) }))` | `[]` (`nullable = false`) | Scoped AWS service principals (e.g., `cloudtrail.amazonaws.com` conditioned on `aws:SourceAccount` / `aws:SourceArn`). |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

- **Outputs:** `key_id`, `key_arn`, `alias_name`, `alias_arn`.

### Module 2: `infra/modules/aws-security-baseline/`
| Variable | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `name_prefix` | `string` | *(required)* | Lowercase prefix for trail, analyzer, and optional KMS alias names. |
| `enable_cloudtrail` | `bool` | `true` (`nullable = false`) | Enables multi-region management-events CloudTrail (`$0.00/mo` for 1st trail). |
| `cloudtrail_bucket_name` | `string` | `""` (`nullable = false`) | Globally unique S3 bucket name for CloudTrail logs (required when `enable_cloudtrail = true`). |
| `is_organization_trail` | `bool` | `false` (`nullable = false`) | Whether the trail captures organization-wide events. |
| `logging_target_bucket` | `string` | `""` (`nullable = false`) | Optional target bucket for S3 server access logs on the CloudTrail bucket. |
| `logging_target_prefix` | `string` | `"cloudtrail-bucket-access-logs/"` (`nullable = false`) | Prefix for S3 access logs when `logging_target_bucket` is set. |
| `access_analyzer_type` | `string` | `"ACCOUNT"` (`nullable = false`) | `"ACCOUNT"` or `"ORGANIZATION"`. |
| `enable_kms_cmk` | `bool` | `false` (`nullable = false`) | Paid toggle ($1/mo): creates `guarded-kms-key` and wires into CloudTrail, S3, and EBS default KMS key. |
| `enable_guardduty` | `bool` | `false` (`nullable = false`) | Paid toggle: enables `aws_guardduty_detector`. |
| `enable_security_hub` | `bool` | `false` (`nullable = false`) | Paid toggle: enables `aws_securityhub_account` + CIS/FSBP standards. |
| `enable_aws_config` | `bool` | `false` (`nullable = false`) | Paid toggle: enables `aws_config_configuration_recorder` + delivery channel. |
| `enable_cloudtrail_cloudwatch_logs` | `bool` | `false` (`nullable = false`) | Paid toggle: streams CloudTrail to a CloudWatch Log Group. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags. |

- **Outputs:** `access_analyzer_arn`, `cloudtrail_arn`, `cloudtrail_bucket_id`, `cloudtrail_bucket_arn`, `kms_key_arn`, `guardduty_detector_id`, `security_hub_arn`.

### Root Environment: `infra/envs/security/`
- **Backend:** `backend "s3" { key = "security/terraform.tfstate", encrypt = true, use_lockfile = true }` (partial `*.tfbackend`, stored in Management Account state bucket).
- **Provider:** `assume_role { role_arn = "arn:aws:iam::${var.security_account_id}:role/OrganizationAccountAccessRole" }` with `default_tags` (`Environment = "security"`).
- **Resources:**
  1. `module "central_access_logs"` (`../../modules/guarded-s3-bucket`) with S3 Log Delivery policy (`logging.s3.amazonaws.com` `s3:PutObject` conditioned on `aws:SourceAccount`).
  2. `module "security_baseline"` (`../../modules/aws-security-baseline`) with `logging_target_bucket = module.central_access_logs.bucket_id` and all paid toggles defaulted `false` (`$0.00/mo` idle).

## Local Activation Runbook (During Implementation PR)
1. Look up `security_account_id` from `terraform -chdir=infra/envs/org output -json account_ids` (stays strictly in local gitignored `infra/envs/security/terraform.tfvars`).
2. Copy `infra/envs/security/backend.tfbackend.example` → `backend.tfbackend` (gitignored) with your existing state bucket.
3. Copy `infra/envs/security/terraform.tfvars.example` → `terraform.tfvars` (gitignored) with `security_account_id` and globally unique bucket names for `access_logs_bucket_name` and `cloudtrail_bucket_name`.
4. Run `terraform -chdir=infra/envs/security init -backend-config=backend.tfbackend`, `plan -out=security.tfplan`, inspect, and `apply security.tfplan`.
5. Verify live resources inside the `security` account (via assumed role or AWS Console switch-role) and confirm `terraform -chdir=infra/envs/security plan` reports `No changes`.

## Invariants
- `guarded-kms-key` hardcodes `enable_key_rotation = true` and forbids `"*"` principals.
- `aws-security-baseline` hardcodes all 4 `aws_s3_account_public_access_block` flags to `true`, enables `aws_ebs_encryption_by_default`, enforces CIS IAM password policy, creates IAM Access Analyzer, enables multi-region CloudTrail with log file validation, and defaults **all** paid toggles (`enable_kms_cmk`, `enable_guardduty`, `enable_security_hub`, `enable_aws_config`, `enable_cloudtrail_cloudwatch_logs`) to `false`.
- `infra/envs/security/versions.tf` pins Terraform `~> 1.10`, `hashicorp/aws ~> 5.0`, enforces `security/terraform.tfstate` with `encrypt = true` and `use_lockfile = true`, uses `assume_role` into `OrganizationAccountAccessRole`, and commits zero real account IDs or bucket names.
- Live idle AWS cost of `infra/envs/security/` is **$0.00/month**.
- `python3 scripts/verify.py` passes cleanly offline with zero AWS credentials.

## Teardown & Rollback Steps
- **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/aws-security-baseline-spec`.
- **For future AWS teardown:** Run `terraform -chdir=infra/envs/security plan -destroy -out=destroy.tfplan` (note: S3 buckets with `force_destroy = false` must be emptied of versions first, and SCP `ProtectSecurityBaselineControls` prevents deleting CloudTrail/Access Analyzer/EBS default encryption unless intentionally detached during teardown).
