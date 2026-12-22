# Change Plan: Capability Baseline, Security Controls & README Update for ADR-0012

## Objective
Document the merged `ADR-0012` ephemeral PR preview environment architecture (`infra/envs/preview-bootstrap`, `infra/envs/preview`, `.github/workflows/preview-environment.yml`, `.github/workflows/preview-janitor.yml`, and `scripts/ci/` helpers) as a living capability baseline, update `docs/SECURITY_CONTROLS.md`, and update `README.md`.

## Target Files
- `specs/changes/ephemeral-pr-previews-capability.md` (this plan)
- `specs/capabilities/ephemeral-pr-preview-environments.md` (new living capability baseline)
- `docs/SECURITY_CONTROLS.md` (record Phase 8 controls as implemented)
- `README.md` (update architecture, root stacks, workflows, repo tree, and roadmap)

## Invariants
- Zero hardcoded AWS account IDs, ARNs, bucket names, org IDs, or personal emails.
- Standalone repository framing with no external portfolio numbering.

## Rollback Steps
- Revert this documentation commit; no infrastructure or runtime behavior is affected.
