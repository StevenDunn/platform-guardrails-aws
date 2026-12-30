# Change Plan: Automated Tests for `guarded-s3-bucket`

## Goal
Add deterministic, offline automated tests for `infra/modules/guarded-s3-bucket/`:
1. Static contract & security guardrail tests in `tests/test_guarded_s3_bucket_contract.py` (plus automatic execution of `terraform test` when `terraform` is on `PATH`).
2. Native Terraform `mock_provider "aws"` unit tests in `infra/modules/guarded-s3-bucket/tests/guarded_s3_bucket.tftest.hcl` covering secure defaults, optional CMK/logging/policy/versioning/lifecycle overrides, and every variable `validation` failure case.

## Target Files
- `specs/changes/guarded-s3-bucket-tests.md` (add — this change plan)
- `tests/test_guarded_s3_bucket_contract.py` (add — static guardrail assertions + `terraform test` runner)
- `infra/modules/guarded-s3-bucket/tests/guarded_s3_bucket.tftest.hcl` (add — offline Terraform `mock_provider` unit tests)

## Invariants
- All tests execute offline with zero AWS credentials and zero extra pip dependencies beyond `pytest`.
- Only synthetic placeholder values (`000000000000`, `acme-guarded-dev-bucket`) appear in test fixtures.
- `scripts/verify.py` and `.github/workflows/verify.yml` remain untouched (avoiding Copier drift with `agent-harness`).
- `python3 scripts/verify.py` (`pytest -q`, native `terraform test`, `terraform fmt -check`, `terraform validate`, `checkov`, secret scan, JSON config check, ADR check) passes cleanly.

## Rollback Steps
1. Delete `tests/test_guarded_s3_bucket_contract.py`, `infra/modules/guarded-s3-bucket/tests/guarded_s3_bucket.tftest.hcl`, and `specs/changes/guarded-s3-bucket-tests.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/guarded-s3-bucket-tests`.
