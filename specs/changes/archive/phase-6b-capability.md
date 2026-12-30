# Change Plan: Phase 6b Container & OIDC Environment Capability Baseline

## Goal
Publish the living capability baseline (`specs/capabilities/guarded-ecs-ecr-and-oidc-environments.md`) documenting the merged `infra/modules/guarded-ecr-repo/`, `infra/modules/guarded-ecs-fargate/`, and `infra/modules/github-oidc-role/` environment-claim interfaces, security guardrails, Checkov justifications, and `$0.00/month` idle cost invariants per `ADR-0009`.

## Target Files
- `specs/changes/phase-6b-capability.md` (add — this change plan)
- `specs/capabilities/guarded-ecs-ecr-and-oidc-environments.md` (add — living capability baseline)

## Invariants
- Documentation accurately reflects the merged implementation on `main` (`ADR-0009`).
- Zero secrets, account IDs, or hardcoded identifiers in tracked documentation.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/guarded-ecs-ecr-and-oidc-environments.md` and `specs/changes/phase-6b-capability.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/phase-6b-ecs-ecr-oidc-capability`.
