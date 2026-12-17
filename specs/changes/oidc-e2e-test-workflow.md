# Change Plan: Add GitHub Actions OIDC Role E2E Test Workflow

## Goal
Add a manual (`workflow_dispatch`) GitHub Actions workflow at `.github/workflows/oidc-e2e-test.yml` scoped to the `dev` GitHub Environment to verify end-to-end AWS OIDC role assumption via `aws sts get-caller-identity`.

## Target Files
- `specs/changes/oidc-e2e-test-workflow.md` (add/update — this change plan)
- `.github/workflows/oidc-e2e-test.yml` (add/edit — manual OIDC E2E verification workflow scoped to `environment: dev`)

## Invariants
- No hardcoded AWS credentials, account IDs, or role ARNs; role ARN and region come from `dev` GitHub Environment variables (`vars.AWS_OIDC_ROLE_ARN`, `vars.AWS_REGION`).
- Minimal workflow permissions (`id-token: write` for OIDC JWT minting and `contents: read`).
- Triggered only on manual `workflow_dispatch` (does not run automatically on untrusted PRs).
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `.github/workflows/oidc-e2e-test.yml` and `specs/changes/oidc-e2e-test-workflow.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `ci/oidc-e2e-test`.
