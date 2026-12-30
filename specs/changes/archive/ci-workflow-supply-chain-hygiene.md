# Change Plan: CI Workflow Supply-Chain Hardening & Hygiene

- **Slug:** `ci-workflow-supply-chain-hygiene`
- **ADR:** [ADR-0016](../../docs/adr/ADR-0016-ci-workflow-supply-chain-hygiene.md)
- **Target Harness Version:** `agent-harness` `v0.12.0`

## Goal
Bring all GitHub Actions workflows in `platform-guardrails-aws` into full `agent-harness` `v0.12.0` supply-chain and CI hygiene conformance, and remove the duplicate starter `.github/workflows/terraform.yml` rendered during Copier sync.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `docs/adr/ADR-0016-ci-workflow-supply-chain-hygiene.md`
  - `docs/adr/INDEX.md`
  - `specs/changes/ci-workflow-supply-chain-hygiene.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `.github/workflows/higher-scope-tests.yml` (align to `v0.12.0`: `timeout-minutes: 10`, PR `concurrency`, `persist-credentials: false`, SHA-pinned `actions/cache` for `~/.cache/pip`, `pyyaml==6.0.2`, `VERIFY_STRICT_TOOLS: "true"`)
  - `.github/workflows/drift-detection.yml` (40-char SHA pinning, `timeout-minutes`, `persist-credentials: false`)
  - `.github/workflows/oidc-e2e-test.yml` (40-char SHA pinning, `timeout-minutes`, `persist-credentials: false`, `concurrency`)
  - `.github/workflows/preview-environment.yml` (40-char SHA pinning, `timeout-minutes`, `persist-credentials: false`)
  - `.github/workflows/preview-janitor.yml` (40-char SHA pinning, `timeout-minutes`, `persist-credentials: false`)
  - `.github/workflows/terraform-plan-dev.yml` (40-char SHA pinning, `timeout-minutes`, `persist-credentials: false`)
  - Delete `.github/workflows/terraform.yml` (duplicate starter workflow)
  - `tests/test_ci_workflow_hygiene.py` (unit contract tests asserting SHA pinning, `timeout-minutes`, `persist-credentials: false`, `concurrency`, `higher-scope-tests.yml` strictness, and absence of duplicate `terraform.yml`)
- **Phase 3 — Higher-Scope Tests:**
  - `tests/integration/test_ci_workflow_supply_chain_e2e.py` (decoupled end-to-end validation across all `.github/workflows/*.yml` files + `scripts/verify.py --scope hook` subprocess verification)
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/ci-workflow-hygiene.md`
  - `docs/SECURITY_CONTROLS.md` (record workflow supply-chain SHA-pinning & hygiene control)
  - Archive `specs/changes/ci-workflow-supply-chain-hygiene.md` -> `specs/changes/archive/ci-workflow-supply-chain-hygiene.md`

## Invariants
1. Every external `uses:` action in every `.github/workflows/*.yml` file is pinned to an immutable 40-character hexadecimal commit SHA (with human-readable version comment).
2. Every `actions/checkout` step explicitly sets `persist-credentials: false`.
3. Every job sets an explicit `timeout-minutes` bound.
4. `.github/workflows/higher-scope-tests.yml` matches `agent-harness` `v0.12.0` (`VERIFY_STRICT_TOOLS: "true"`, `~/.cache/pip`, `pyyaml==6.0.2`, `timeout-minutes: 10`, PR `concurrency`).
5. Existing workflow contract tests (`tests/test_ci_terraform_plan_contract.py`, `tests/test_ci_compliance_and_drift_contract.py`, `tests/test_github_oidc_contract.py`, `tests/test_ephemeral_preview_contract.py`, `tests/test_terraform_plan_auditor.py`) continue to pass without regression.
6. No hardcoded personal usernames, account IDs, or long-lived credentials are introduced.

## Rollback Steps
1. Revert the Phase 2–4 commits via `git revert <sha>` if any workflow SHA resolution or job timeout causes unexpected CI failures.
2. Re-run `python3 scripts/verify.py` to confirm all gates pass after rollback.
