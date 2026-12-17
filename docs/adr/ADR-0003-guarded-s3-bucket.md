# ADR-0003: Opinionated Guarded S3 Bucket Module Design

- **Status:** Accepted
- **Date:** 2026-12-17
- **Deciders:** Steven Dunn

## Context
Amazon S3 misconfigurations (public buckets, unencrypted objects, plaintext HTTP transport, legacy ACL overrides, unversioned overwrites, and orphaned multipart uploads) are among the highest-impact AWS security and cost-hygiene failures. We also need a secure-by-default S3 bucket foundation to host our remote Terraform state backend (with Terraform 1.10+ native S3 lockfiles) and future platform workloads.

## Decision
Build a reusable, opinionated Terraform module at `infra/modules/guarded-s3-bucket/` that enforces secure-by-default S3 guardrails that callers cannot accidentally disable:

1. **Non-Negotiable Public Access Block:** Always create `aws_s3_bucket_public_access_block` with all four flags hardcoded to `true` (`block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets`). Do not expose booleans to relax these flags.
2. **ACLs Disabled via Ownership Controls:** Always attach `aws_s3_bucket_ownership_controls` with `object_ownership = "BucketOwnerEnforced"`, eliminating legacy S3 ACL drift.
3. **Encryption at Rest (SSE-KMS by Default):** Always attach `aws_s3_bucket_server_side_encryption_configuration` using `sse_algorithm = "aws:kms"` with `bucket_key_enabled = true` (reduces KMS API cost while satisfying `CKV_AWS_19` and `CKV_AWS_145`). Accept an optional `kms_key_arn` (nullable = false, default `""`); when empty, AWS KMS uses the AWS-managed `aws/s3` key, and when supplied, uses a customer-managed KMS key.
4. **TLS-Only Transport Bucket Policy:** Always attach `aws_s3_bucket_policy` generated via `data "aws_iam_policy_document"` that explicitly denies all `s3:*` actions on the bucket and its objects whenever `aws:SecureTransport` is `"false"`. Support optional caller-supplied policy statements via `additional_policy_json` (merged with `source_policy_documents`) so the TLS deny statement is always preserved.
5. **Versioning & Safe Destruction:** Enable `aws_s3_bucket_versioning` (`status = "Enabled"`) by default, and default `force_destroy = false` to prevent accidental deletion of non-empty buckets (such as Terraform state).
6. **Lifecycle Hygiene (`CKV2_AWS_61`):** Always attach `aws_s3_bucket_lifecycle_configuration` to abort incomplete multipart uploads (default `7` days) and expire noncurrent object versions (configurable `noncurrent_version_expiration_days`, default `90` days).
7. **Optional Access Logging (`CKV_AWS_18`):** Support optional `logging_target_bucket` and `logging_target_prefix` inputs (`count = var.logging_target_bucket != "" ? 1 : 0`) so workload buckets can ship server access logs to a dedicated logging bucket without creating circular logging on the log target bucket itself.
8. **Scope Exclusions (Documented Narrow Checkov Exceptions):** Cross-region replication (`CKV_AWS_144`) and bucket event notifications (`CKV2_AWS_62`) are intentionally out of scope for single-region baseline/state buckets and may carry narrowly documented `#checkov:skip` justifications in the module where structurally inapplicable, per `skills/terraform-guardrails/SKILL.md`.
9. **Interface & Versioning Hygiene:** Follow the conventions established in `github-oidc-role` — pessimistic constraints (`required_version = "~> 1.9"`, AWS provider `~> 5.0`), `nullable = false` on optional inputs with non-null defaults, explicit `description`/`type`/`validation` blocks, and standard `tags` map.

## Consequences
- **Positive:** Every bucket provisioned through the module is private, encrypted with KMS + Bucket Keys, TLS-enforced, ACL-free, versioned, and lifecycle-managed by default; directly supports hosting Terraform remote state with `use_lockfile = true`.
- **Negative:** Callers that genuinely require public static hosting or cross-region replication cannot use this module as-is and would need a separate, explicitly reviewed pattern (e.g., CloudFront OAC in front of a private bucket).
- **Alternatives Rejected:**
  - *Exposing `allow_public_access = false` toggle:* Creates an unnecessary footgun violating our fail-closed guardrail contract.
  - *Defaulting to `AES256` instead of `aws:kms`:* Fails Checkov `CKV_AWS_145` and makes upgrading to a CMK later less uniform.
  - *Requiring a separate KMS module before building S3:* Unnecessary coupling; optional `kms_key_arn` lets `aws/s3` work immediately and plugs into a future `kms-key` module cleanly.
