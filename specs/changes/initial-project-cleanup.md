# Change Plan: Initial Project Cleanup (`platform-guardrails-aws`)

## Goal
Transition `platform-guardrails-aws` from a fresh copy of the `agent-harness` template into a concrete AWS platform guardrails project and fix template-origin bugs in hooks and the verification gate.

## Target Files
- `specs/changes/initial-project-cleanup.md` (add — this change plan)
- `.gemini/hooks.json` (edit — fix leading `i` JSON syntax error and align blocked destructive commands with `.claude/settings.json`)
- `copier.yaml` (delete — template-only scaffolding file not needed in a concrete project repo)
- `README.md` (edit — replace generic `Agent Harness` template documentation with `platform-guardrails-aws` project documentation)
- `scripts/verify.py` (edit — decouple `pytest` detection from `infra/`, fix `*_test.py` glob typo, validate JSON hook/settings configs, and handle Terraform root environment directories under `infra/envs/<env>/`)

## Invariants
- `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, and `docs/adr/ADR-0001-harness.md` remain intact and consistent with ADR-0001.
- No AWS credentials, account IDs, or secrets are introduced.
- Both `.gemini/hooks.json` and `.claude/settings.json` are valid JSON and block destructive commands (`terraform apply -auto-approve`, `terraform destroy -auto-approve`, `rm -rf /`, `aws iam create-access-key`).
- `python3 scripts/verify.py` exits `0` cleanly when `infra/` and `tests/` do not yet exist, and runs fail-closed gates automatically once files are added.

## Rollback Steps
1. Revert the cleanup commit or close the pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete the feature branch (`git branch -D chore/initial-project-cleanup`).
