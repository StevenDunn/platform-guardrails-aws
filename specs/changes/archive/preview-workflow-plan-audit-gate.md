# Change Plan: Fail-Closed `terraform-plan-auditor` Gate Before Preview `terraform apply`

- **Slug:** `preview-workflow-plan-audit-gate`
- **ADR:** Conforms to [ADR-0012](../../docs/adr/ADR-0012-ephemeral-pr-preview-environments.md) and [ADR-0013](../../docs/adr/ADR-0013-terraform-plan-auditor-skill.md); no new ADR required.

## Goal
Wire the deterministic `skills/terraform-plan-auditor/scripts/audit_plan.py` risk gate into `.github/workflows/preview-environment.yml` between `terraform plan -out="${RUNNER_TEMP}/preview.tfplan"` and `terraform apply "${RUNNER_TEMP}/preview.tfplan"` so any `CRITICAL` finding (broad SG CIDRs, IAM wildcards, public S3/baseline regressions, or idle cost-shock resources) fails closed before mutating the `preview` account, while cleaning up `${RUNNER_TEMP}/preview.tfplan.json` in `if: always()`.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/preview-workflow-plan-audit-gate.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `.github/workflows/preview-environment.yml` (convert saved `preview.tfplan` to `${RUNNER_TEMP}/preview.tfplan.json`, invoke `python3 skills/terraform-plan-auditor/scripts/audit_plan.py --fail-on-critical "${RUNNER_TEMP}/preview.tfplan.json"` before `terraform apply`, and delete `${RUNNER_TEMP}/preview.tfplan.json` in `if: always()`)
  - `tests/test_terraform_plan_auditor.py` (assert `preview-environment.yml` runs `audit_plan.py` before `terraform apply` and cleans up `preview.tfplan.json` in `if: always()`)
- **Phase 3 — Higher-Scope Tests:**
  - `tests/integration/test_preview_plan_audit_e2e.py` (E2E check verifying `preview-environment.yml` step ordering `plan` → `show -json` + `audit_plan.py` → `apply` → `always()` cleanup, plus live subprocess execution of `audit_plan.py` blocking a synthetic `CRITICAL` preview plan)
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/terraform-plan-auditor.md` (document coverage of `.github/workflows/preview-environment.yml` alongside `terraform-plan-dev.yml`)
  - Archive `specs/changes/preview-workflow-plan-audit-gate.md` -> `specs/changes/archive/preview-workflow-plan-audit-gate.md`

## Invariants
1. `terraform apply` in `preview-environment.yml` NEVER executes if `audit_plan.py` exits non-zero on a `CRITICAL` finding.
2. `${RUNNER_TEMP}/preview.tfplan` and `${RUNNER_TEMP}/preview.tfplan.json` are ALWAYS deleted in `if: always()` and NEVER uploaded as workflow artifacts.
3. All existing workflow supply-chain invariants (40-char SHA pinning, `persist-credentials: false`, `timeout-minutes`) remain intact.

## Rollback Steps
1. Revert Phase 2–4 commits via `git revert <sha>`.
2. Re-run `python3 scripts/verify.py`.
