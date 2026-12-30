# Change Plan: `guarded-vpc` & `guarded-security-group` Capability Baseline Spec

## Goal
Document the living capability baseline for `infra/modules/guarded-vpc/` and `infra/modules/guarded-security-group/` in `specs/capabilities/guarded-vpc-and-security-group.md`, aligned with `ADR-0008` and `docs/SECURITY_CONTROLS.md` (CIS 5.1–5.4).

## Target Files
- `specs/changes/guarded-vpc-and-sg-capability.md` (add — this change plan)
- `specs/capabilities/guarded-vpc-and-security-group.md` (add — living capability baseline document)

## Invariants
- Capability baseline accurately reflects the merged modules on `main` (`infra/modules/guarded-vpc/`, `infra/modules/guarded-security-group/`, `ADR-0008`, and `docs/SECURITY_CONTROLS.md`).
- Zero real AWS account IDs, VPC IDs, or credentials appear in tracked files.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/guarded-vpc-and-security-group.md` and `specs/changes/guarded-vpc-and-sg-capability.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/guarded-vpc-and-sg-capability`.
