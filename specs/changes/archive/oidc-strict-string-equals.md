# Change Plan: Strict `StringEquals` OIDC Subject Condition When Wildcards Are Absent

- **Slug:** `oidc-strict-string-equals`
- **ADR:** Conforms to [ADR-0002](../../docs/adr/ADR-0002-immutable-oidc-subjects.md) (Immutable GitHub OIDC Subject Claims); no new ADR required.

## Goal
Harden `infra/modules/github-oidc-role/main.tf` so `token.actions.githubusercontent.com:sub` uses `StringEquals` by default whenever none of `local.effective_subs` contain `*` or `?` wildcards, falling back to `StringLike` only when an explicit wildcard pattern is supplied in `allowed_subs`.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/oidc-strict-string-equals.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `infra/modules/github-oidc-role/main.tf` (compute `sub_condition_test = anytrue([for s in local.effective_subs : strcontains(s, "*") || strcontains(s, "?")]) ? "StringLike" : "StringEquals"`)
  - `infra/modules/github-oidc-role/tests/*.tftest.hcl` (verify `StringEquals` for literal branch/env/PR claims and `StringLike` when an explicit wildcard is provided)
  - `tests/test_github_oidc_contract.py` (assert dynamic `StringEquals` / `StringLike` selection in `github-oidc-role/main.tf`)
- **Phase 3 — Higher-Scope Tests:**
  - **N/A** — Condition operator selection is a pure Terraform policy evaluation verified deterministically by native offline `terraform test` (`*.tftest.hcl`) in `verify.yml` and the Phase 2 contract test. Explicit approval of this N/A is requested in Phase 1.
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/github-oidc-role.md` (document strict `StringEquals` default for literal OIDC `sub` claims)
  - Archive `specs/changes/oidc-strict-string-equals.md` -> `specs/changes/archive/oidc-strict-string-equals.md`

## Invariants
1. Literal OIDC `sub` claims (branches, environments, `pull_request`) evaluate under strict `StringEquals`.
2. Explicit wildcard `allowed_subs` patterns remain backwards-compatible via `StringLike`.
3. `python3 scripts/verify.py` (including offline `terraform test`, TFLint, and Checkov) passes cleanly.

## Rollback Steps
1. Revert Phase 2 and Phase 4 commits via `git revert <sha>`.
2. Re-run `python3 scripts/verify.py`.
