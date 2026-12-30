# Change Plan: Fix `.gitignore` Merge Conflict Markers & Add Python Exclusions

## Goal
Remove the leftover Git merge conflict markers (`<<<<<<< HEAD`, `=======`, `>>>>>>> main`) and stale 3-line block from `.gitignore`, and add Python bytecode exclusions (`__pycache__/`, `*.pyc`) alongside the standard Terraform exclusions.

## Target Files
- `specs/changes/fix-gitignore-conflict-markers.md` (add — this change plan)
- `.gitignore` (edit — remove merge conflict artifacts and add Python `__pycache__/` and `*.pyc` exclusions)

## Invariants
- Zero Git merge conflict markers exist anywhere in `.gitignore` or the repository.
- All standard Terraform exclusions (`**/.terraform/`, `*.tfstate*`, `*.tfvars*`, override files, `*tfplan*`, crash logs, CLI configs, and `infra/modules/**/.terraform.lock.hcl`) remain intact while root `infra/envs/**/.terraform.lock.hcl` files stay trackable.
- Python bytecode (`__pycache__/`, `*.pyc`) is ignored.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Revert the commit or close the draft pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `fix/gitignore-cleanup`.
