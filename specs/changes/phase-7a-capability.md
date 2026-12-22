# Change Plan: Phase 7a Multi-Account Workload Foundations Capability Baseline

## Goal
Publish the living capability baseline (`specs/capabilities/multi-account-workload-foundations.md`) documenting the merged `bootstrap` shared state CMK & cross-account grants, `infra/modules/workload-foundation/`, and isolated `infra/envs/{dev,staging,prod}` stacks per `ADR-0010`.

## Target Files
- `specs/changes/phase-7a-capability.md` (add — this change plan)
- `specs/capabilities/multi-account-workload-foundations.md` (add — living capability baseline)

## Invariants
- Documentation accurately reflects the merged implementation on `main` (`ADR-0010`).
- Zero secrets, real AWS account IDs, or real bucket names in tracked documentation.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/multi-account-workload-foundations.md` and `specs/changes/phase-7a-capability.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/phase-7a-workload-foundations-capability`.
