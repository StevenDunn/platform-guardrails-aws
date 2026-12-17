# Capability Baseline: Guarded S3 Bucket (`guarded-s3-bucket`)

- **Status:** Active (module merged on `main`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0003](../../docs/adr/ADR-0003-guarded-s3-bucket.md)
- **Implementation:**
  - Module: `infra/modules/guarded-s3-bucket/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)

## Purpose
Provide a reusable, opinionated S3 bucket module that enforces private-only access, ACL removal, SSE-KMS encryption with S3 Bucket Keys, TLS-only transport, versioning, lifecycle cleanup, and fail-safe destruction defaults for Terraform state backends and AWS platform workloads.

## Architecture & Resources

| Resource / Data Source | Behavior |
| :--- | :--- |
| `aws_s3_bucket.this` | Provisions the bucket with `force_destroy` (default `false`) and resource tags. |
| `aws_s3_bucket_ownership_controls.this` | Sets `object_ownership = "BucketOwnerEnforced"`, disabling legacy S3 ACLs. |
| `aws_s3_bucket_public_access_block.this` | Hardcodes all four public-block flags (`block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets`) to `true`. |
| `aws_s3_bucket_versioning.this` | Enables versioning (`"Enabled"`) by default; switches to `"Suspended"` when `enable_versioning = false`. |
| `aws_s3_bucket_server_side_encryption_configuration.this` | Enforces `sse_algorithm = "aws:kms"` with `bucket_key_enabled = true`. Uses AWS-managed `aws/s3` key when `kms_key_arn` is empty or the caller's CMK ARN when provided. |
| `aws_s3_bucket_lifecycle_configuration.this` | Applies bucket-wide `filter {}` rule `"default-hygiene"` aborting incomplete multipart uploads (default `7` days) and optionally expiring noncurrent versions (default `90` days; `0` disables). Sequenced via `depends_on = [aws_s3_bucket_versioning.this]`. |
| `aws_s3_bucket_logging.this` | Conditional (`count = var.logging_target_bucket != "" ? 1 : 0`). Ships server access logs to `logging_target_bucket` under `logging_target_prefix`. |
| `data.aws_iam_policy_document.tls_only` + `aws_s3_bucket_policy.this` | Denies `s3:*` on `[bucket_arn, "${bucket_arn}/*"]` for `Principal = "*"` when `aws:SecureTransport == "false"`. Merges optional `additional_policy_json` via `source_policy_documents` without removing the TLS deny. Sequenced via `depends_on = [aws_s3_bucket_public_access_block.this]`. |

## Module Interface

### Inputs (`infra/modules/guarded-s3-bucket/variables.tf`)

| Variable | Type | Default | Constraints |
| :--- | :--- | :--- | :--- |
| `bucket_name` | `string` | *(required)* | 3–63 lowercase alphanumeric/dots/hyphens (`^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$`), no `..`, not an IP address. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional tags merged with provider `default_tags`. |
| `enable_versioning` | `bool` | `true` (`nullable = false`) | Sets `"Enabled"` when `true`, `"Suspended"` when `false`. |
| `force_destroy` | `bool` | `false` (`nullable = false`) | Fail-safe default blocking deletion of non-empty buckets. |
| `kms_key_arn` | `string` | `""` (`nullable = false`) | Empty (`aws/s3`) or valid AWS KMS ARN (`^arn:aws(-[a-z]+)?:kms:`). |
| `abort_incomplete_multipart_upload_days` | `number` | `7` (`nullable = false`) | `1 <= value <= 365`. |
| `noncurrent_version_expiration_days` | `number` | `90` (`nullable = false`) | `>= 0` (`0` disables noncurrent expiration). |
| `logging_target_bucket` | `string` | `""` (`nullable = false`) | Must not equal `bucket_name` (prevents circular access logging). |
| `logging_target_prefix` | `string` | `""` (`nullable = false`) | Key prefix used when `logging_target_bucket` is non-empty. |
| `additional_policy_json` | `string` | `""` (`nullable = false`) | Empty or valid JSON policy document merged via `source_policy_documents`. |

### Outputs (`infra/modules/guarded-s3-bucket/outputs.tf`)
- `bucket_id` — Bucket name/ID
- `bucket_arn` — Bucket ARN
- `bucket_domain_name` — Global S3 bucket domain name
- `bucket_regional_domain_name` — Regional S3 bucket domain name

## Security Invariants & Documented Checkov Exceptions
1. **Non-negotiable privacy:** Public access block flags are hardcoded `true` and ACLs are disabled via `BucketOwnerEnforced`.
2. **Encryption at rest and in transit:** SSE-KMS + Bucket Keys and `DenyInsecureTransport` (`aws:SecureTransport = "false"`) are always attached.
3. **Null safety & pessimistic pins:** All 9 optional inputs set `nullable = false`; `versions.tf` pins Terraform `~> 1.9` and AWS provider `~> 5.0`.
4. **Narrow inline Checkov skips on `aws_s3_bucket.this` (`ADR-0003`):**
   - `CKV_AWS_18`: Server access logging is opt-in via `logging_target_bucket` so log-target buckets avoid circular self-logging.
   - `CKV_AWS_144`: Single-region baseline/state buckets do not require cross-region replication.
   - `CKV2_AWS_62`: Baseline/state buckets do not attach SNS/SQS/Lambda event notifications.
