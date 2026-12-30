# Change Plan: CI `terraform plan` Workflow Automated Contract Tests

## Goal
Add automated Python contract tests (`tests/test_ci_terraform_plan_contract.py`) enforcing all `ADR-0005` security and least-privilege invariants across `.github/workflows/terraform-plan-dev.yml`, `infra/envs/dev/{main,variables,terraform.tfvars.example}`, and `docs/adr/INDEX.md`, executed automatically via `pytest` in `scripts/verify.py`.

## Target Files
- `specs/changes/ci-terraform-plan-tests.md` (add — this change plan)
- `tests/test_ci_terraform_plan_contract.py` (add — static guardrail and workflow contract tests for `ADR-0005`)

## Invariants
- `.github/workflows/terraform-plan-dev.yml` is strictly read-only (no `apply`/`destroy`), fork-safe (never `pull_request_target`, explicit fork skip condition), lock-safe (`cancel-in-progress: false`), minimally scoped (`id-token: write`, `contents: read` only), and contains zero hardcoded AWS account IDs or ARNs.
- `data.aws_iam_policy_document.ci_plan_readonly` contains zero wildcard actions/resources (`"*"`), restricts S3 writes/deletes exclusively to `dev/terraform.tfstate.tflock`, restricts IAM actions strictly to read-only `Get*`/`List*`, and never references `bootstrap/` or `prod/` state keys.
- `infra/envs/dev/variables.tf` validates `tfstate_bucket_name` with `nullable = false`, and `terraform.tfvars.example` uses sanitized placeholders.
- `ADR-0005` exists and is indexed in `docs/adr/INDEX.md`.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete `tests/test_ci_terraform_plan_contract.py` and `specs/changes/ci-terraform-plan-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/ci-terraform-plan-tests`.
