# Change Plan: `github-oidc-role` Terraform Module

## Goal
Establish the `github-oidc-role` Terraform module scaffold under `infra/modules/github-oidc-role/` with empty standard files (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`) as the base for implementing least-privilege GitHub Actions OIDC IAM roles.

## Target Files
- `specs/changes/github-oidc-role.md` (add — this change plan)
- `infra/modules/github-oidc-role/versions.tf` (add — empty stub file)
- `infra/modules/github-oidc-role/variables.tf` (add — empty stub file)
- `infra/modules/github-oidc-role/main.tf` (add — empty stub file)
- `infra/modules/github-oidc-role/outputs.tf` (add — empty stub file)

## Invariants
- All stub `.tf` files under `infra/modules/github-oidc-role/` start completely empty (0 bytes) until module architecture/ADR and implementation are added.
- No AWS credentials, account IDs, or static IAM access keys are introduced.
- Existing harness files (`AGENTS.md`, `docs/adr/INDEX.md`, `scripts/verify.py`, hooks) remain unchanged.
- `python3 scripts/verify.py` (secret scan, JSON config validation, ADR index check, `terraform fmt -check`, and `checkov`) passes cleanly.

## Rollback Steps
1. Delete `infra/modules/github-oidc-role/` and `specs/changes/github-oidc-role.md` (or close Draft PR #2 without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete the feature branch.
