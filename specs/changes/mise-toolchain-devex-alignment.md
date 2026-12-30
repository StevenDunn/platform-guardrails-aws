# Change Plan: `mise.toml` Toolchain Lockstep & DevEx Tasks Alignment

- **Slug:** `mise-toolchain-devex-alignment`
- **ADR:** Conforms to [ADR-0001](../../docs/adr/ADR-0001-harness.md) (Shared Spec-Driven Agent Harness & Fail-Closed Gates); no new repo-level ADR required.
- **Target Harness Version:** `agent-harness` `v0.12.0`

## Goal
Bring `mise.toml` (protected under `_skip_if_exists` in Copier) into full lockstep with `agent-harness` `v0.12.0` by pinning `tflint = "0.55.0"` (matching `.github/workflows/verify.yml`'s `tflint_version: "v0.55.0"`) and adding the four `v0.11.0`+ DevEx tasks (`doctor`, `new-slice`, `new-adr`, `check-pr`).

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/mise-toolchain-devex-alignment.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `mise.toml` (pin `tflint = "0.55.0"` and add `[tasks.doctor]`, `[tasks.new-slice]`, `[tasks.new-adr]`, `[tasks.check-pr]`)
  - `tests/test_mise_toolchain_contract.py` (unit contract test verifying `mise.toml` parses cleanly, `tflint` matches `.github/workflows/verify.yml` exact version, and all required DevEx tasks exist)
- **Phase 3 — Higher-Scope Tests:**
  - **N/A** — `mise.toml` version lockstep and task declarations are pure static configuration contracts verified deterministically in Phase 2 (`tests/test_mise_toolchain_contract.py`) and exercised by `scripts/verify.py --doctor` in CI. Explicit approval of this N/A is requested in Phase 1.
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/mise-toolchain-devex.md`
  - Archive `specs/changes/mise-toolchain-devex-alignment.md` -> `specs/changes/archive/mise-toolchain-devex-alignment.md`

## Invariants
1. `mise.toml` parses as valid TOML (enforced by `scripts/verify.py`).
2. `tools.tflint` in `mise.toml` exactly matches `tflint_version` (sans leading `v`) in `.github/workflows/verify.yml`.
3. All existing `[tools]` and `[tasks]` entries in `mise.toml` remain intact; the four new DevEx tasks (`doctor`, `new-slice`, `new-adr`, `check-pr`) invoke the exact `scripts/*.py` entrypoints shipped in `v0.12.0`.

## Rollback Steps
1. Revert the Phase 2–4 commits via `git revert <sha>`.
2. Run `python3 scripts/verify.py` to confirm TOML validation and pytest pass cleanly.
