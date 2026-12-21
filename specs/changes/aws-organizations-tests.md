# Change Plan: AWS Organizations & SCP Guardrails Automated Tests

## Goal
Add offline native Terraform `mock_provider "aws"` unit tests for `infra/modules/org-scp-guardrails/` and a Python contract test suite (`tests/test_aws_organizations_contract.py`) enforcing all `ADR-0006` security, lifecycle, and cost-guardrail invariants—bridged automatically into `scripts/verify.py` via `pytest`.

## Target Files
- `specs/changes/aws-organizations-tests.md` (add — this change plan)
- `infra/modules/org-scp-guardrails/tests/org_scp_guardrails.tftest.hcl` (add — 8 offline native Terraform unit tests covering enabled/disabled toggles and all variable validations)
- `tests/test_aws_organizations_contract.py` (add — static contract assertions, `ADR-0006` check, and `terraform test` bridge)

## Invariants
- All 4 SCPs in `infra/modules/org-scp-guardrails/main.tf` use `effect = "Deny"` exclusively and preserve `OrganizationAccountAccessRole` for account-level S3 Public Access Block bootstrapping.
- `infra/envs/org/` pins Terraform `~> 1.10`, AWS provider `~> 5.0`, enforces `org/terraform.tfstate` with `encrypt = true` and `use_lockfile = true`, hardcodes `close_on_deletion = false` and `iam_user_access_to_billing = "DENY"`, ignores `role_name` drift, and provisions a consolidated `aws_budgets_budget`.
- `org_scp_guardrails.tftest.hcl` executes 100% offline via `mock_provider "aws"` with zero AWS API calls.
- Committed `*.example` templates contain zero personal emails or 12-digit AWS account IDs.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete `infra/modules/org-scp-guardrails/tests/org_scp_guardrails.tftest.hcl`, `tests/test_aws_organizations_contract.py`, and `specs/changes/aws-organizations-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/aws-organizations-tests`.
