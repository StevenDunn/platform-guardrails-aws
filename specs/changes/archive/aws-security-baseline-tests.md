# Change Plan: AWS Security Baseline & KMS Automated Tests

## Goal
Add offline native Terraform `mock_provider "aws"` unit tests for both `infra/modules/guarded-kms-key/` (7 tests) and `infra/modules/aws-security-baseline/` (7 tests covering `$0` defaults, all paid toggles enabled, CloudTrail disabled, and input validations), plus a Python contract test suite (`tests/test_aws_security_baseline_contract.py`) enforcing all `ADR-0007` and `docs/SECURITY_CONTROLS.md` invariants—bridged automatically into `scripts/verify.py` via `pytest`.

## Target Files
- `specs/changes/aws-security-baseline-tests.md` (add — this change plan)
- `infra/modules/guarded-kms-key/tests/guarded_kms_key.tftest.hcl` (add — 7 offline native Terraform unit tests)
- `infra/modules/aws-security-baseline/tests/aws_security_baseline.tftest.hcl` (add — 7 offline native Terraform unit tests)
- `tests/test_aws_security_baseline_contract.py` (add — static contract assertions, `ADR-0007` & `SECURITY_CONTROLS.md` checks, and `terraform test` bridges for both modules)

## Invariants
- `guarded-kms-key` hardcodes `enable_key_rotation = true`, bounds `deletion_window_in_days` to `7..30`, and forbids `"*"` principals.
- `aws-security-baseline` hardcodes all 4 `aws_s3_account_public_access_block` flags to `true`, enables `aws_ebs_encryption_by_default`, enforces CIS password policy, creates `aws_accessanalyzer_analyzer`, and defaults all 5 paid toggles (`enable_kms_cmk`, `enable_guardduty`, `enable_security_hub`, `enable_aws_config`, `enable_cloudtrail_cloudwatch_logs`) to `false` for `$0.00/month` idle cost.
- Both `.tftest.hcl` suites run 100% offline via `mock_provider "aws"` with zero AWS API calls.
- `infra/envs/security/` pins Terraform `~> 1.10`, uses `assume_role` into `OrganizationAccountAccessRole`, configures `security/terraform.tfstate` with `encrypt = true` and `use_lockfile = true`, uses SSE-S3 `AES256` on `central_access_logs`, and commits zero real account IDs or bucket names.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete the test files and `specs/changes/aws-security-baseline-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/aws-security-baseline-tests`.
