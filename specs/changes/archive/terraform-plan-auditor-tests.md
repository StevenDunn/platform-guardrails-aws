# Change Plan: Automated Unit & Contract Tests for ADR-0013 `terraform-plan-auditor`

## Objective
Add comprehensive fixture-driven unit and contract tests in `tests/test_terraform_plan_auditor.py` covering every rule (`TPA-001`–`TPA-010`), explicit `Deny` non-false-positive behavior, CLI exit codes (`--fail-on`), PR summary 4-gate rendering, `SKILL.md` frontmatter/catalog contract, `ADR-0013` indexing, and `.github/workflows/terraform-plan-dev.yml` wiring.

## Target Files
- `specs/changes/terraform-plan-auditor-tests.md` (this plan)
- `tests/test_terraform_plan_auditor.py` (new test suite)

## Invariants
- All tests run offline in milliseconds with zero external dependencies.
- Both positive detections and negative non-false-positive scenarios (explicit `Deny` policies, pure deletions of risky resources, private VPC CIDRs, web-only 443 ingress, zero-change plans) are verified.

## Rollback Steps
- Revert this test commit; no runtime code or infrastructure is affected.
