# Change Plan: Default Pull Requests to Draft

## Goal
Add Operating Rule #5 to `AGENTS.md` so all pull requests created for `platform-guardrails-aws` are opened as drafts (`--draft`) by default unless explicitly requested otherwise.

## Target Files
- `specs/changes/draft-prs-by-default.md` (add — this change plan)
- `AGENTS.md` (edit — append Operating Rule #5 for Draft Pull Requests)

## Invariants
- `AGENTS.md` remains concise (<150 lines) and retains symlinks `CLAUDE.md -> AGENTS.md` and `GEMINI.md -> AGENTS.md`.
- Existing Operating Rules #1–#4 and all verification/hook configurations remain unchanged.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Revert the commit or close the pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/draft-prs-by-default`.
