# Change Plan: Sync `agent-harness` `v0.1.2`

## Goal
Sync `platform-guardrails-aws` to `gh:StevenDunn/agent-harness` `v0.1.2`, adopting the optional `.tflint.hcl`-triggered `tflint` gate in `scripts/verify.py` & `.github/workflows/verify.yml`, Node 24-compatible GitHub Action majors (`actions/checkout@v7`, `actions/setup-python@v7`, `hashicorp/setup-terraform@v4`, `terraform-linters/setup-tflint@v6`), expanded secret scanning (`ASIA...`, `ghp_...`, `github_pat_...`), explicit AWS tag-schema enforcement in `AGENTS.md`, `aws organizations close-account` hook guards, and `skills/terraform-guardrails/SKILL.md` fixes—plus unit tests in `tests/test_verify.py` covering the new secret patterns.

## Target Files
- `specs/changes/harness-v0-1-2-sync.md` (add — this change plan)
- `.copier-answers.yml` (edit — bump `_commit` from `v0.1.1` to `v0.1.2`)
- `AGENTS.md` (edit — synced with `agent-harness@v0.1.2`; `CLAUDE.md` & `GEMINI.md` symlinks follow automatically)
- `scripts/verify.py` (edit — synced with `agent-harness@v0.1.2`)
- `.github/workflows/verify.yml` (edit — synced with `agent-harness@v0.1.2`)
- `.gemini/hooks.json` (edit — synced with `agent-harness@v0.1.2`)
- `.claude/settings.json` (edit — synced with `agent-harness@v0.1.2`)
- `skills/terraform-guardrails/SKILL.md` (edit — synced with `agent-harness@v0.1.2`)
- `tests/test_verify.py` (edit — add unit tests for `ASIA...`, `ghp_...`, and `github_pat_...` secret patterns)

## Invariants
- All Copier-managed files match `StevenDunn/agent-harness@v0.1.2` byte-for-byte with zero drift.
- Because `.tflint.hcl` is added in the upcoming Phase 7b PR (`ADR-0011`), `tflint` skips cleanly on this sync PR.
- `python3 scripts/verify.py` and `pytest -v` pass cleanly with zero Node 20 deprecation warnings on `verify.yml`.

## Rollback Steps
1. Revert the commit or close the draft PR without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `chore/harness-v0-1-2-sync`.
