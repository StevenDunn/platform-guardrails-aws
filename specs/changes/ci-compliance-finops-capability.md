# Change Plan: Capability Baseline & Security Controls for ADR-0011

## Objective
Document the merged `ADR-0011` continuous compliance (`tflint`, Checkov), FinOps cost delta (Infracost), and scheduled multi-environment drift-detection capabilities as living repository baselines and update the CIS security controls matrix.

## Target Files
- `specs/changes/ci-compliance-finops-capability.md` (this plan)
- `specs/capabilities/ci-compliance-finops-and-drift.md` (new living capability baseline)
- `specs/capabilities/ci-terraform-plan-workflow.md` (cross-reference `ADR-0011` upgrades)
- `docs/SECURITY_CONTROLS.md` (record implemented Phase 7b controls)

## Invariants
- Documentation accurately mirrors live merged workflows (`.tflint.hcl`, `.github/workflows/terraform-plan-dev.yml`, `.github/workflows/drift-detection.yml`, `scripts/ci/`).
- Zero hardcoded AWS account IDs, ARNs, bucket names, or secrets.

## Rollback Steps
- Revert this documentation commit; no infrastructure or runtime behavior is affected.
