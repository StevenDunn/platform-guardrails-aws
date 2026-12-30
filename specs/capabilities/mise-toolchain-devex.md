# Capability Baseline: `mise.toml` Toolchain Lockstep & DevEx Tasks

- **Status:** Active
- **Reference ADR:** [ADR-0001](../../docs/adr/ADR-0001-harness.md)
- **Archived Change Plan:** [`specs/changes/archive/mise-toolchain-devex-alignment.md`](../changes/archive/mise-toolchain-devex-alignment.md)

## Overview
`mise.toml` serves as the single source of truth for pinned local and Dev Container developer tools (`python`, `ruff`, `gitleaks`, `trivy`, `terraform`, `tflint`) and standardized harness task runners.

## Guarantees
1. **CI/Local TFLint Lockstep:** `tools.tflint` in `mise.toml` (`0.55.0`) exactly matches `tflint_version` (`v0.55.0`) in `.github/workflows/verify.yml`.
2. **Standardized DevEx Tasks:** All `agent-harness` `v0.12.0` tasks are wired in `mise.toml`:
   - `mise run verify-hook`, `mise run verify`, `mise run verify-integration`, `mise run verify-all`
   - `mise run setup-hooks` (`git config core.hooksPath .githooks`)
   - `mise run doctor` (`python3 scripts/verify.py --doctor`)
   - `mise run new-slice -- <slug>` (`python3 scripts/scaffold.py slice`)
   - `mise run new-adr -- <slug>` (`python3 scripts/scaffold.py adr`)
   - `mise run check-pr -- --phase <1-4>` (`python3 scripts/check_pr_governance.py --git-diff-base origin/main`)
3. **Automated Regression Gate:** Enforced by `tests/test_mise_toolchain_contract.py` and `scripts/verify.py` TOML validation.
