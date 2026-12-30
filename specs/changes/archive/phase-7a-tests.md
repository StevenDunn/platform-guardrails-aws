# Change Plan: Phase 7a Multi-Account Workload Foundations Automated Tests

## Goal
Add offline native Terraform `mock_provider "aws"` unit tests for `infra/modules/workload-foundation/` (6 tests), extend `infra/modules/guarded-kms-key/tests/guarded_kms_key.tftest.hcl` (+1 test for `additional_policy_json`), and add a Python contract test suite (`tests/test_workload_foundations_contract.py`) enforcing all `ADR-0010` invariants across `bootstrap`, `workload-foundation`, and `dev`/`staging`/`prod`—bridged automatically into `scripts/verify.py` via `pytest`.

## Target Files
- `specs/changes/phase-7a-tests.md` (add — this change plan)
- `infra/modules/guarded-kms-key/tests/guarded_kms_key.tftest.hcl` (edit — append unit test covering `additional_policy_json`)
- `infra/modules/workload-foundation/tests/workload_foundation.tftest.hcl` (add — 6 offline native Terraform unit tests covering full 6-layer composition, `$0` workload idle defaults, `prod` environment-only OIDC claims, and state-key/KMS-ARN validations)
- `tests/test_workload_foundations_contract.py` (add — static guardrail assertions for `bootstrap` shared CMK & cross-account `root + aws:PrincipalArn` policies, non-overlapping CIDRs, `prod` strict OIDC boundary, `allowed_account_ids` locks, and `terraform test` bridge for `workload-foundation`)

## Invariants
- All `.tftest.hcl` suites execute 100% offline via `mock_provider "aws"` with zero AWS API calls.
- `bootstrap` enforces shared CMK encryption, `account root + ArnEquals(aws:PrincipalArn)`, `kms:ViaService = s3`, and bucket-level `kms:EncryptionContext:aws:s3:arn`.
- `dev` (`10.10.0.0/16`), `staging` (`10.20.0.0/16`), and `prod` (`10.30.0.0/16`) use non-overlapping CIDRs, unique S3 state keys, dual-mode `assume_role`, `allowed_account_ids`, and `$0.00/mo` workload idle defaults.
- `prod` restricts OIDC exclusively to `:environment:prod`.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete the new test files, revert `guarded_kms_key.tftest.hcl`, and delete `specs/changes/phase-7a-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/phase-7a-workload-foundations-tests`.
