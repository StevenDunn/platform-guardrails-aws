# Change Plan: Update `README.md` to Reflect Current Architecture & Live State

## Objective
Replace the initial scaffold `README.md` with an up-to-date overview of the repository's implemented multi-account AWS Landing Zone, guarded Terraform modules, CIS v3.0 security baseline, CI/FinOps/drift automation, cost guardrails, verification gates, and remaining roadmap. Also update the Infracost setup hint in `scripts/ci/render_pr_summary.py` and `specs/capabilities/ci-compliance-finops-and-drift.md` for Infracost CLI v2 (which removed `infracost configure`).

## Target Files
- `specs/changes/update-readme-current-state.md` (this plan)
- `README.md`
- `scripts/ci/render_pr_summary.py`
- `specs/capabilities/ci-compliance-finops-and-drift.md`
- `tests/test_ci_compliance_and_drift_contract.py`

## Invariants
- Zero hardcoded AWS account IDs, ARNs, real S3 bucket names, org IDs, or personal emails.
- Standalone repository framing with no external portfolio numbering references.
- All local and CI verification gates (including live `Terraform Plan (dev)` with Infracost) remain green.

## Rollback Steps
- Revert this commit; no infrastructure or AWS state is affected.
