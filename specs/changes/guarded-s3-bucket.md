# Change Plan: `guarded-s3-bucket` Terraform Module

## Goal
Implement a reusable, secure-by-default S3 bucket Terraform module at `infra/modules/guarded-s3-bucket/` (per `ADR-0003`), verify it with offline `mock_provider` Terraform tests and `pytest` contract tests, and document its living baseline in `specs/capabilities/guarded-s3-bucket.md`.

*(This plan covers the full module build; `.tf`, test, and capability files will be implemented in subsequent commits/PRs after this ADR + plan PR.)*

## Target Files
- `docs/adr/ADR-0003-guarded-s3-bucket.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0003)
- `specs/changes/guarded-s3-bucket.md` (add — this change plan)
- `infra/modules/guarded-s3-bucket/versions.tf` (planned — `required_version = "~> 1.9"`, `hashicorp/aws ~> 5.0`)
- `infra/modules/guarded-s3-bucket/variables.tf` (planned — validated inputs with `nullable = false` on non-null defaults)
- `infra/modules/guarded-s3-bucket/main.tf` (planned — bucket, public access block, ownership controls, versioning, SSE-KMS encryption, TLS-only bucket policy, lifecycle rules, optional access logging)
- `infra/modules/guarded-s3-bucket/outputs.tf` (planned — `bucket_id`, `bucket_arn`, `bucket_domain_name`, `bucket_regional_domain_name`)
- `infra/modules/guarded-s3-bucket/tests/guarded_s3_bucket.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests)
- `tests/test_guarded_s3_bucket_contract.py` (planned — static guardrail assertions + `terraform test` bridge)
- `specs/capabilities/guarded-s3-bucket.md` (planned — living capability baseline)

## Planned Module Interface

### Inputs (`variables.tf`)
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `bucket_name` | `string` | *(required)* | Valid S3 bucket name (`^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$`, no `..`, not an IP). |
| `kms_key_arn` | `string` | `""` (`nullable = false`) | Empty (uses AWS-managed `aws/s3`) or valid KMS key/alias ARN (`^arn:aws(-[a-z]+)?:kms:`). |
| `enable_versioning` | `bool` | `true` (`nullable = false`) | Defaults to `"Enabled"` (`"Suspended"` only if explicitly disabled). |
| `force_destroy` | `bool` | `false` (`nullable = false`) | Fail-safe default preventing accidental deletion of non-empty buckets. |
| `abort_incomplete_multipart_upload_days` | `number` | `7` (`nullable = false`) | `>= 1` and `<= 365`. |
| `noncurrent_version_expiration_days` | `number` | `90` (`nullable = false`) | `>= 1` (or `0` to disable noncurrent expiration). |
| `logging_target_bucket` | `string` | `""` (`nullable = false`) | Optional target bucket name for S3 server access logs. |
| `logging_target_prefix` | `string` | `""` (`nullable = false`) | Optional log key prefix (used when `logging_target_bucket != ""`). |
| `additional_policy_json` | `string` | `""` (`nullable = false`) | Optional caller policy JSON merged with the mandatory TLS-only deny policy via `source_policy_documents`. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

### AWS Resources (`main.tf`)
1. `aws_s3_bucket.this` — bucket with `force_destroy` and `tags`.
2. `aws_s3_bucket_public_access_block.this` — all four public-block flags hardcoded `true`.
3. `aws_s3_bucket_ownership_controls.this` — `object_ownership = "BucketOwnerEnforced"`.
4. `aws_s3_bucket_versioning.this` — `status = var.enable_versioning ? "Enabled" : "Suspended"`.
5. `aws_s3_bucket_server_side_encryption_configuration.this` — `sse_algorithm = "aws:kms"`, `kms_master_key_id = var.kms_key_arn != "" ? var.kms_key_arn : null`, `bucket_key_enabled = true`.
6. `data.aws_iam_policy_document.tls_only` + `aws_s3_bucket_policy.this` — `Deny` `s3:*` on `[bucket_arn, "${bucket_arn}/*"]` for `Principal = "*"` when `Bool` `aws:SecureTransport = ["false"]`, merged with `var.additional_policy_json` when non-empty.
7. `aws_s3_bucket_lifecycle_configuration.this` — rule aborting incomplete multipart uploads and optionally expiring noncurrent versions.
8. `aws_s3_bucket_logging.this` — conditional (`count = var.logging_target_bucket != "" ? 1 : 0`).

### Outputs (`outputs.tf`)
- `bucket_id` — Name/ID of the S3 bucket.
- `bucket_arn` — ARN of the S3 bucket.
- `bucket_domain_name` — Global S3 bucket domain name.
- `bucket_regional_domain_name` — Regional S3 bucket domain name.

## Invariants
- All four `aws_s3_bucket_public_access_block` flags are hardcoded to `true` and cannot be disabled by inputs.
- TLS-only deny policy (`aws:SecureTransport = "false"`) is always attached, even when `additional_policy_json` is provided.
- Encryption defaults to `aws:kms` with `bucket_key_enabled = true`; no unencrypted storage or static credentials.
- Any `#checkov:skip` annotations are limited strictly to controls structurally inapplicable to single-region baseline buckets (e.g., `CKV_AWS_144` cross-region replication, `CKV2_AWS_62` event notifications, or conditional `CKV_AWS_18` logging), with explicit inline justification.
- `python3 scripts/verify.py` (`pytest`, `terraform fmt -check`, `terraform validate`, `checkov`, secret scan, JSON config check, ADR index check) passes cleanly.

## Teardown & Rollback Steps
- **For this spec/ADR PR:** Revert the commit or close the draft pull request without merging; locally switch to `main` and delete `docs/guarded-s3-bucket-spec`.
- **For future AWS deployments:** Run `terraform plan -destroy -out=destroy.tfplan`, verify no active state or critical data resides in the bucket (empty versions first if `force_destroy = false`), then apply the destroy plan.
