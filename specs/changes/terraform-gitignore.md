# Change Plan: Add Standard Terraform `.gitignore` Exclusions

## Goal
Add a root `.gitignore` file covering all standard Terraform artifacts (working directories, state/lock files, `.tfvars` variable files, override files, plan files, crash logs, CLI configs, and module-level `.terraform.lock.hcl` files) at any directory depth.

## Target Files
- `specs/changes/terraform-gitignore.md` (add — this change plan)
- `.gitignore` (add — standard Terraform exclusion rules)

## Invariants
- Nested Terraform working directories (`infra/modules/**/.terraform/`, `infra/envs/**/.terraform/`) and module-level `.terraform.lock.hcl` files are ignored while root environments under `infra/envs/` can still commit `.terraform.lock.hcl`.
- Sensitive local artifacts (`*.tfstate`, `*.tfstate.*`, `*.tfvars`, `*.tfvars.json`, `*tfplan*`) are ignored everywhere.
- Existing harness files (`AGENTS.md`, `docs/adr/INDEX.md`, `scripts/verify.py`, hooks) remain unchanged.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Revert the commit or close the draft pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `chore/terraform-gitignore`.
