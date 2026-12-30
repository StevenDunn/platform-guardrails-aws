# Change Plan: Remote Terraform State Automated Contract Tests

## Goal
Add automated Python contract tests (`tests/test_remote_state_contract.py`) enforcing all `ADR-0004` remote Terraform state backend invariants across `infra/envs/bootstrap/`, `infra/envs/dev/`, `.gitignore`, and `docs/adr/INDEX.md`, executed automatically via `pytest` in `scripts/verify.py`.

## Target Files
- `specs/changes/remote-terraform-state-tests.md` (add — this change plan)
- `tests/test_remote_state_contract.py` (add — static guardrail and configuration contract tests for `ADR-0004`)

## Invariants
- `infra/envs/bootstrap/` dogfoods `../../modules/guarded-s3-bucket` with `enable_versioning = true` and `force_destroy = false`.
- Both `infra/envs/bootstrap/versions.tf` and `infra/envs/dev/versions.tf` pin `required_version = "~> 1.10"`, `hashicorp/aws ~> 5.0`, apply standard `default_tags`, and configure `backend "s3"` with `encrypt = true`, `use_lockfile = true`, distinct per-environment keys, no `dynamodb_table`, and no hardcoded `bucket`/`region` inside the `backend "s3"` block.
- `.gitignore` excludes `*.tfbackend`, `*.tfstate`, `*.tfstate.*`, and `*.tfvars`.
- Committed `*.example` templates contain placeholder values only (no 12-digit AWS account IDs).
- Tests remain safe on developer laptops that hold local gitignored `*.tfbackend` or `*.tfvars` files.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete `tests/test_remote_state_contract.py` and `specs/changes/remote-terraform-state-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/remote-terraform-state-tests`.
