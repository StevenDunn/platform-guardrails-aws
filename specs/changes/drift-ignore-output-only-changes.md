# Change Plan: Ignore Output-Only Terraform Plan Changes in Drift Detection

## Goal
Prevent false-positive out-of-band drift alerts (such as issues #67, #68, and #69) when `terraform plan -detailed-exitcode` exits with code `2` solely because new or updated Terraform root outputs have not yet been saved to state (`+0 add, ~0 change, -0 destroy, ±0 replace`) while zero live AWS resources drifted.

## Phased Delivery Plan for This Vertical Slice

### Phase 1 — Preamble PR (This PR — Draft)
- `specs/changes/drift-ignore-output-only-changes.md` (add — this single slice plan covering all phases; refines `docs/adr/ADR-0011-ci-compliance-finops-and-drift.md`)
- **Gate:** Requires user approval/merge before Phase 2 starts.

### Phase 2 — Implementation + File/Function-Scoped Tests PR (Gated on Phase 1)
- `scripts/ci/render_drift_report.py` (edit — add `resolve_effective_exit_code(exit_code, plan_json_path)` that returns `0` when `exit_code == 2` and `plan_json_path` is a valid Terraform plan JSON with zero resource changes (`add == change == destroy == replace == 0`) while keeping exit code `2` whenever any resource changed or `plan_json_path` is missing/unparseable (fail-closed); add `--effective-exit-code-output` CLI flag writing `effective_exit_code=<N>` to `$GITHUB_OUTPUT` and noting output-only changes in the clean summary body)
- `.github/workflows/drift-detection.yml` (edit — capture `effective_exit_code` from `Render Drift Report` and pass it to `Manage Deduplicated Drift Issue` and `Fail job on drift or plan error` so output-only plans pass green and automatically close false-positive drift issues #67, #68, and #69)
- `tests/test_ci_compliance_and_drift_contract.py` (edit — add unit tests verifying output-only exit-2 plans resolve to `effective_exit_code == 0`, real resource drift keeps `2`, missing/invalid plan JSON fails closed as `2`, plan errors stay `1`, and `drift-detection.yml` wires `effective_exit_code` into issue management and job exit)
- **Gate:** Requires user approval/merge before Phase 4 starts.

### Phase 3 — Higher-Scope Tests (N/A — Explicit Approval Requested in Phase 1)
- **Justification:** `platform-guardrails-aws` does not yet have a decoupled `tests/integration/` suite for drift reporting; live end-to-end verification is performed by re-running `.github/workflows/drift-detection.yml` via `workflow_dispatch` after Phase 2 merges, which will validate against live AWS state and automatically close issues #67, #68, and #69.

### Phase 4 — Contracts & Living Baseline PR (Gated on Phases 1–2)
- `specs/capabilities/ci-compliance-finops-and-drift.md` (edit — document that output-only Terraform plan changes with zero resource changes do not trigger false-positive drift issues)
- `specs/changes/drift-ignore-output-only-changes.md` → `specs/changes/archive/drift-ignore-output-only-changes.md` (move — archive completed plan)

## Invariants
1. Any real AWS resource change (`create`, `update`, `delete`, or `replace`) in `resource_changes` still returns `effective_exit_code == 2`, opens/updates the deduplicated drift issue, and fails the job.
2. If `tfplan.json` is missing or malformed when `PLAN_EXIT == 2`, `resolve_effective_exit_code` fails closed and keeps `effective_exit_code == 2`.
3. Plan errors (`PLAN_EXIT == 1`) remain `effective_exit_code == 1` and continue opening failure issues.
4. No hardcoded credentials, account IDs, or personal identity are introduced (Rules 4 & 6).
5. `pytest -q` and `ruff check .` pass at every phase.

## Rollback Steps
1. Close the active draft PR without merging, or revert the merged commit(s) on `main` via `git revert <commit-sha>`.
2. Re-run `.github/workflows/drift-detection.yml` via `workflow_dispatch`.
