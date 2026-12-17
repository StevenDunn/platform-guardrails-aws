# Change Plan: Add `dev` `terraform.tfvars.example` & Ignore `.pytest_cache/`

## Goal
Add a tracked placeholder template `infra/envs/dev/terraform.tfvars.example` documenting required and optional inputs for the `dev` environment, and add `.pytest_cache/` to `.gitignore` so local `pytest` runs stay clean in `git status`.

## Target Files
- `specs/changes/housekeeping-tfvars-example-and-pytest-ignore.md` (add — this change plan)
- `.gitignore` (edit — add `.pytest_cache/`)
- `infra/envs/dev/terraform.tfvars.example` (add — placeholder input template, no real AWS account IDs or credentials)

## Invariants
- `infra/envs/dev/terraform.tfvars.example` contains only placeholder values (zero real AWS account IDs, secrets, or personal numeric IDs) and is not matched by `*.tfvars` in `.gitignore`.
- Real `*.tfvars` files remain gitignored.
- `.pytest_cache/` is ignored by Git.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Revert the commit or close the draft pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `chore/housekeeping-tfvars-example`.
