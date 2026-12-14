# Change Plan: `guarded-s3-bucket` Terraform Module

## Goal
Establish the `guarded-s3-bucket` Terraform module scaffold under `infra/modules/guarded-s3-bucket/` with empty standard files (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`) as the base for implementing secure-by-default S3 buckets (public access block, encryption, TLS-only policy).

## Target Files
- `specs/changes/guarded-s3-bucket.md` (add — this change plan)
- `infra/modules/guarded-s3-bucket/versions.tf` (add — empty stub file)
- `infra/modules/guarded-s3-bucket/variables.tf` (add — empty stub file)
- `infra/modules/guarded-s3-bucket/main.tf` (add — empty stub file)
- `infra/modules/guarded-s3-bucket/outputs.tf` (add — empty stub file)

## Invariants
- All stub `.tf` files under `infra/modules/guarded-s3-bucket/` start completely empty (0 bytes) until module architecture/ADR and implementation are added.
- No AWS credentials, account IDs, or public bucket configurations are introduced.
- Existing harness files (`AGENTS.md`, `docs/adr/INDEX.md`, `scripts/verify.py`, hooks) remain unchanged.
- `python3 scripts/verify.py` (secret scan, JSON config validation, ADR index check, `terraform fmt -check`, and `checkov`) passes cleanly.

## Rollback Steps
1. Delete `infra/modules/guarded-s3-bucket/` and `specs/changes/guarded-s3-bucket.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `feat/guarded-s3-bucket`.
