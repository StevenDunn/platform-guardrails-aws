# Change Plan: AWS Security Baseline & KMS Capability Baseline Spec

## Goal
Document the living capability baseline for `infra/modules/guarded-kms-key/`, `infra/modules/aws-security-baseline/`, `infra/envs/security/`, and `docs/SECURITY_CONTROLS.md` in `specs/capabilities/aws-security-baseline.md`, aligned with `ADR-0007`.

## Target Files
- `specs/changes/aws-security-baseline-capability.md` (add — this change plan)
- `specs/capabilities/aws-security-baseline.md` (add — living capability baseline document)

## Invariants
- Capability baseline accurately reflects the merged implementation on `main` (`infra/modules/guarded-kms-key/`, `infra/modules/aws-security-baseline/`, `infra/envs/security/`, `docs/SECURITY_CONTROLS.md`, and `ADR-0007`).
- Zero real AWS account IDs, live S3 bucket names, or static credentials appear in tracked files.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/aws-security-baseline.md` and `specs/changes/aws-security-baseline-capability.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/aws-security-baseline-capability`.
