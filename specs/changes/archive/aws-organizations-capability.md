# Change Plan: AWS Organizations & SCP Guardrails Capability Baseline Spec

## Goal
Document the living capability baseline for the multi-account AWS Organizations foundation (`infra/envs/org/` and `infra/modules/org-scp-guardrails/`) in `specs/capabilities/aws-organizations-landing-zone.md`, aligned with `ADR-0006`.

## Target Files
- `specs/changes/aws-organizations-capability.md` (add — this change plan)
- `specs/capabilities/aws-organizations-landing-zone.md` (add — living capability baseline document)

## Invariants
- Capability baseline accurately reflects the merged implementation on `main` (`infra/modules/org-scp-guardrails/`, `infra/envs/org/`, and `ADR-0006`).
- Zero personal email addresses, real AWS account IDs, live S3 bucket names, or static credentials appear in tracked files.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/aws-organizations-landing-zone.md` and `specs/changes/aws-organizations-capability.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/aws-organizations-capability`.
