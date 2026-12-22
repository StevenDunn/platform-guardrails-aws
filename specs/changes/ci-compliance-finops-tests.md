# Change Plan: Automated Contract & Unit Tests for ADR-0011

## Objective
Add comprehensive automated pytest coverage verifying `.tflint.hcl`, upgraded `.github/workflows/terraform-plan-dev.yml`, `.github/workflows/drift-detection.yml`, and deterministic formatting/edge-case behavior of `scripts/ci/render_pr_summary.py` and `scripts/ci/render_drift_report.py`.

## Target Files
- `specs/changes/ci-compliance-finops-tests.md` (this plan)
- `tests/test_ci_compliance_and_drift_contract.py` (new test suite)

## Invariants
- All tests run offline in milliseconds with zero network or AWS calls.
- Security invariants (fork-PR guard, no `pull_request_target`, no `terraform apply`/`destroy`, no `upload-artifact`, zero hardcoded AWS ARNs/account IDs, length capping under GitHub's 65,536-char limit) are enforced fail-closed.

## Rollback Steps
- Revert this test commit; no infrastructure or workflow runtime code is modified.
