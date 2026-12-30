# Change Plan: Archive Legacy Completed Change Plans

- **Slug:** `archive-legacy-change-plans`
- **ADR:** Conforms to [ADR-0001](../../docs/adr/ADR-0001-harness.md) and `AGENTS.md` Rule 8 (Phase 4 Spec Archive Lifecycle); no new repo-level ADR required.
- **Target Harness Version:** `agent-harness` `v0.12.0`

## Goal
Move the 52 completed historical change plans currently sitting in `specs/changes/*.md` (dating from before `specs/changes/archive/` was introduced) into `specs/changes/archive/`, and add a lightweight unit hygiene test ensuring archived plans remain valid non-empty Markdown files.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/archive-legacy-change-plans.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `tests/test_spec_archive_hygiene.py` (unit contract test verifying `specs/changes/archive/` exists, every archived plan is non-empty Markdown with a top-level heading, and no duplicate slugs exist across `specs/changes/` and `specs/changes/archive/`)
- **Phase 3 — Higher-Scope Tests:**
  - **N/A** — Archiving completed historical spec files is a pure repository hygiene lifecycle action with no runtime, network, or multi-component integration surface. Explicit approval of this N/A is requested in Phase 1.
- **Phase 4 — Contracts & Living Baseline:**
  - Move the 52 completed legacy `specs/changes/*.md` files into `specs/changes/archive/`
  - Update `README.md` to document the `specs/changes/archive/` lifecycle and `agent-harness` `v0.12.0` conformance
  - Archive `specs/changes/archive-legacy-change-plans.md` -> `specs/changes/archive/archive-legacy-change-plans.md`

## Invariants
1. No historical change plan content is deleted or altered—all 52 files are moved verbatim via `git mv` into `specs/changes/archive/`.
2. No active in-flight change plans from sibling slices are touched or prematurely archived.
3. No duplicate filenames exist simultaneously in `specs/changes/` and `specs/changes/archive/`.

## Rollback Steps
1. Revert the Phase 2 and Phase 4 commits via `git revert <sha>`.
2. Run `python3 scripts/verify.py` to confirm all gates pass.
