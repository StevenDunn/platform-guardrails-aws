# Change Plan: Capability Baseline, Security Controls & Final README Update for ADR-0013

## Objective
Document the merged `ADR-0013` `terraform-plan-auditor` AI skill and deterministic 4-gate PR risk audit in living repository specs, `docs/SECURITY_CONTROLS.md`, and `README.md`.

## Target Files
- `specs/changes/terraform-plan-auditor-capability.md` (this plan)
- `specs/capabilities/terraform-plan-auditor.md` (new living capability baseline)
- `docs/SECURITY_CONTROLS.md` (record Phase 9 Plan Risk Auditing controls as implemented)
- `README.md` (update skills, 4-gate PR workflow, repo layout, and completion summary)

## Invariants
- Zero hardcoded AWS account IDs, ARNs, bucket names, org IDs, or personal emails.
- Standalone repository framing with no external portfolio numbering.

## Rollback Steps
- Revert this documentation commit; no infrastructure or runtime behavior is affected.
