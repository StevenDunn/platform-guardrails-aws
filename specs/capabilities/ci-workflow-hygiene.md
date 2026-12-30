# Capability Baseline: CI Workflow Supply-Chain Hardening & Hygiene

- **Status:** Active
- **Reference ADR:** [ADR-0016](../../docs/adr/ADR-0016-ci-workflow-supply-chain-hygiene.md)
- **Archived Change Plan:** [`specs/changes/archive/ci-workflow-supply-chain-hygiene.md`](../changes/archive/ci-workflow-supply-chain-hygiene.md)

## Overview
All GitHub Actions workflows under `.github/workflows/` enforce immutable 40-character commit-SHA pinning, checkout credential hardening, bounded job timeouts, and concurrency controls in alignment with `agent-harness` `v0.12.0`.

## Guarantees
1. **Immutable Action Pinning:** Every external `uses:` reference across all workflows is pinned to a 40-character hexadecimal commit SHA (with human-readable version comment).
2. **Checkout Credential Hardening:** Every `actions/checkout` step explicitly sets `persist-credentials: false`.
3. **Bounded Execution & Concurrency:** Every job sets `timeout-minutes` (1–30 minutes) and every workflow defines a concurrency group; `higher-scope-tests.yml` matches `agent-harness` `v0.12.0` (`timeout-minutes: 10`, PR `cancel-in-progress`, `~/.cache/pip`, `pyyaml==6.0.2`, `VERIFY_STRICT_TOOLS: "true"`).
4. **No Duplicate Terraform Workflows:** The generic starter `.github/workflows/terraform.yml` is removed in favor of the repository's specialized `terraform-plan-dev.yml` and `drift-detection.yml`.
5. **Automated Regression Gates:** Enforced by `tests/test_ci_workflow_hygiene.py` (unit) and `tests/integration/test_ci_workflow_supply_chain_e2e.py` (higher-scope E2E).
