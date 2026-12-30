# Change Plan: Automated Test Suite for Harness & `github-oidc-role`

## Goal
Add a deterministic, zero-credential automated test suite covering:
1. Unit tests for `scripts/verify.py` (secret scanner and JSON config validation).
2. Static contract & security guardrail tests for `infra/modules/github-oidc-role`, `infra/envs/dev`, `.github/workflows/oidc-e2e-test.yml`, and the ADR trail.
3. Native Terraform `mock_provider "aws"` unit tests (`infra/modules/github-oidc-role/tests/github_oidc_role.tftest.hcl`) exercising classic and immutable OIDC subjects, `nullable = false` fallbacks, provider toggle, policy attachments, and every variable `validation` failure case, invoked automatically by `pytest` whenever `terraform` is available (locally and in CI).

## Target Files
- `specs/changes/oidc-automated-tests.md` (add — this change plan)
- `tests/test_verify.py` (add — unit tests for `scripts/verify.py`)
- `tests/test_github_oidc_contract.py` (add — static contract tests + `terraform test` runner)
- `infra/modules/github-oidc-role/tests/github_oidc_role.tftest.hcl` (add — native Terraform mock-provider unit tests)

## Invariants
- All tests run offline with zero AWS credentials and zero extra pip dependencies beyond `pytest` (already installed by `.github/workflows/verify.yml` when `tests/` exists).
- No real AWS account IDs, role ARNs, or secrets appear in test fixtures (secret-scanner test fixtures are constructed dynamically so `verify.py` does not false-positive).
- `pytest -q`, `terraform fmt -check -recursive infra`, `terraform validate`, `terraform test`, and `checkov` all pass in CI via `python3 scripts/verify.py`.

## Rollback Steps
1. Delete `tests/test_verify.py`, `tests/test_github_oidc_contract.py`, `infra/modules/github-oidc-role/tests/github_oidc_role.tftest.hcl`, and `specs/changes/oidc-automated-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/oidc-automated-tests`.
