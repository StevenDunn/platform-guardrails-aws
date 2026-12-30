# Change Plan: OIDC Capability Baseline Spec

## Goal
Document the living baseline specification for the GitHub Actions OIDC AWS authentication capability in `specs/capabilities/github-oidc-role.md`, capturing the implemented module interface, security invariants, `dev` environment wiring, and E2E verification workflow.

## Target Files
- `specs/changes/oidc-capability-baseline.md` (add — this change plan)
- `specs/capabilities/github-oidc-role.md` (add — living capability baseline document)

## Invariants
- Capability doc accurately reflects the current implementation on `main` (`infra/modules/github-oidc-role`, `infra/envs/dev`, `.github/workflows/oidc-e2e-test.yml`, and `ADR-0002`).
- No AWS account IDs, role ARNs, or credentials are recorded in the spec.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/github-oidc-role.md` and `specs/changes/oidc-capability-baseline.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/oidc-capability-baseline`.
