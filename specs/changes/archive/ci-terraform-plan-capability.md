# Change Plan: CI `terraform plan` Workflow Capability Baseline Spec

## Goal
Document the living capability baseline for the OIDC-authenticated, strictly read-only CI `terraform plan` workflow (`.github/workflows/terraform-plan-dev.yml`) and its zero-wildcard least-privilege IAM policy in `infra/envs/dev/` (`specs/capabilities/ci-terraform-plan-workflow.md`), aligned with `ADR-0005`.

## Target Files
- `specs/changes/ci-terraform-plan-capability.md` (add — this change plan)
- `specs/capabilities/ci-terraform-plan-workflow.md` (add — living capability baseline document)

## Invariants
- Capability baseline accurately reflects the merged implementation on `main` (`.github/workflows/terraform-plan-dev.yml`, `infra/envs/dev/{main,variables,terraform.tfvars.example}`, and `ADR-0005`).
- No real AWS account IDs, live S3 bucket names, personal GitHub numeric IDs, or credentials are recorded in the spec.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/ci-terraform-plan-workflow.md` and `specs/changes/ci-terraform-plan-capability.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/ci-terraform-plan-capability`.
