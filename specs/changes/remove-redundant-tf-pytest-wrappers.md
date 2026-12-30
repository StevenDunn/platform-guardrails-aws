# Change Plan: Remove Redundant Pytest `terraform test` Wrappers

- **Slug:** `remove-redundant-tf-pytest-wrappers`
- **ADR:** Conforms to [ADR-0001](../../docs/adr/ADR-0001-harness.md) (`scripts/verify.py` native `terraform test` auto-discovery introduced in `agent-harness` `v0.7.0`); no new ADR required.

## Goal
Eliminate duplicate `terraform init` + `terraform test` execution in CI by removing the 10 legacy pytest subprocess wrappers across 7 contract test files, relying on `scripts/verify.py`'s built-in `*.tftest.hcl` auto-discovery to run every module's native Terraform test suite once.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/remove-redundant-tf-pytest-wrappers.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `tests/test_aws_organizations_contract.py` (remove `test_org_scp_terraform_native_module_tests`)
  - `tests/test_aws_security_baseline_contract.py` (remove `test_guarded_kms_key_terraform_native_tests`, `test_aws_security_baseline_terraform_native_tests`, and unused helper)
  - `tests/test_github_oidc_contract.py` (remove `test_terraform_native_module_tests`)
  - `tests/test_guarded_containers_contract.py` (remove `test_guarded_ecr_repo_terraform_native_tests`, `test_guarded_ecs_fargate_terraform_native_tests`, and unused helper)
  - `tests/test_guarded_networking_contract.py` (remove `test_guarded_vpc_terraform_native_tests`, `test_guarded_security_group_terraform_native_tests`, and unused helper)
  - `tests/test_guarded_s3_bucket_contract.py` (remove `test_guarded_s3_terraform_native_module_tests`)
  - `tests/test_workload_foundations_contract.py` (remove `test_workload_foundation_terraform_native_tests` and unused helper)
  - Add unit guard in `tests/test_verify.py` asserting that `scripts/verify.py` discovers all 10 `infra/modules/*/tests` directories natively (so removing the pytest wrappers cannot silently drop coverage)
- **Phase 3 — Higher-Scope Tests:**
  - **N/A** — Native `terraform test` execution is already exercised end-to-end by `scripts/verify.py` in CI (`verify.yml`), and the Phase 2 discovery assertion guarantees all 10 module test suites are covered. Explicit approval of this N/A is requested in Phase 1.
- **Phase 4 — Contracts & Living Baseline:**
  - Update `README.md` (note native `terraform test` auto-discovery via `scripts/verify.py`)
  - Archive `specs/changes/remove-redundant-tf-pytest-wrappers.md` -> `specs/changes/archive/remove-redundant-tf-pytest-wrappers.md`

## Invariants
1. Zero loss of Terraform test coverage: every `*.tftest.hcl` suite under `infra/modules/` continues to execute via `scripts/verify.py`'s native `terraform test` auto-discovery.
2. All static HCL/YAML/IAM/security contract assertions in the 7 `tests/test_*_contract.py` files remain intact and passing.
3. Zero unused imports or dead helpers remain (`ruff check .` passes cleanly).

## Rollback Steps
1. Revert the Phase 2 and Phase 4 commits via `git revert <sha>`.
2. Re-run `python3 scripts/verify.py`.
