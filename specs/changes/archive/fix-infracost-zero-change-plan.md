# Change Plan: Run Infracost Breakdown on Zero-Change Terraform Plans

## Context & Root Cause
Live verification of `Terraform Plan (dev)` (run `51058199726`) with `INFRACOST_API_KEY` set showed `Set up Infracost` was skipped on a clean, zero-change plan because Terraform does not write `-out=tfplan.binary` when `No changes.` are planned, leaving `has_plan_json=false`.

## Target Files
- `specs/changes/fix-infracost-zero-change-plan.md` (this plan)
- `.github/workflows/terraform-plan-dev.yml` (gate `Set up Infracost` on `exit_code == '0'`; run `infracost diff --path=tfplan.json` when changes exist and `infracost breakdown --path=infra/envs/dev` on zero-change plans)
- `scripts/ci/render_pr_summary.py` (handle `infracost breakdown` JSON lacking `pastTotalMonthlyCost` / `diffTotalMonthlyCost` by setting `past = planned` and `diff = 0.0`, and display `Pass (no changes)` when `plan_text` contains `No changes.`)
- `tests/test_ci_compliance_and_drift_contract.py` (add unit test for `infracost breakdown` zero-change JSON and update workflow contract check)

## Invariants
- Absence of `INFRACOST_API_KEY` still skips cleanly without failing the workflow.
- Zero plan files uploaded as artifacts; `$RUNNER_TEMP` cleanup unchanged.

## Rollback Steps
- Revert this PR; no AWS state or infrastructure is affected.
