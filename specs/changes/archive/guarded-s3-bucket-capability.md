# Change Plan: `guarded-s3-bucket` Capability Baseline Spec

## Goal
Document the living capability baseline for the `guarded-s3-bucket` Terraform module in `specs/capabilities/guarded-s3-bucket.md`, capturing its implemented AWS resources, security invariants, input/output contract, and documented Checkov exceptions (`ADR-0003`).

## Target Files
- `specs/changes/guarded-s3-bucket-capability.md` (add — this change plan)
- `specs/capabilities/guarded-s3-bucket.md` (add — living capability baseline document)

## Invariants
- Capability baseline accurately reflects the merged module on `main` (`infra/modules/guarded-s3-bucket/` and `ADR-0003`).
- No real AWS account IDs, bucket ARNs, or credentials are recorded in the spec.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/guarded-s3-bucket.md` and `specs/changes/guarded-s3-bucket-capability.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/guarded-s3-bucket-capability`.
