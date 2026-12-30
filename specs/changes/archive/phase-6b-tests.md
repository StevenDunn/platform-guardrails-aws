# Change Plan: Phase 6b Container & OIDC Environment Automated Tests

## Goal
Add offline native Terraform `mock_provider "aws"` unit tests for `infra/modules/guarded-ecr-repo/` (8 tests) and `infra/modules/guarded-ecs-fargate/` (10 tests), extend `infra/modules/github-oidc-role/tests/github_oidc_role.tftest.hcl` (+5 tests for `allowed_environments`, `allowed_branches`, and `allow_pull_requests`), and add a Python contract test suite (`tests/test_guarded_containers_contract.py`) enforcing all `ADR-0009` invariants—bridged automatically into `scripts/verify.py` via `pytest`.

## Target Files
- `specs/changes/phase-6b-tests.md` (add — this change plan)
- `infra/modules/guarded-ecr-repo/tests/guarded_ecr_repo.tftest.hcl` (add — 8 offline native Terraform unit tests covering immutable/scan-on-push/AES256 `$0` defaults, KMS CMK + org/principal repository policies, and 6 validation failure cases)
- `infra/modules/guarded-ecs-fargate/tests/guarded_ecs_fargate.tftest.hcl` (add — 10 offline native Terraform unit tests covering `$0` idle defaults, hardened container JSON assertions, `CODE_DEPLOY`/ALB/sidecar/ECR/Secrets opt-in, and 8 fail-closed validation rejection cases)
- `infra/modules/github-oidc-role/tests/github_oidc_role.tftest.hcl` (edit — append 5 unit tests covering environment/branch/PR claim builders and wildcard rejections)
- `tests/test_guarded_containers_contract.py` (add — static guardrail assertions, `ADR-0009` & `SECURITY_CONTROLS.md` checks, and `terraform test` bridges for both new modules)

## Invariants
- `guarded-ecr-repo` hardcodes `image_tag_mutability = "IMMUTABLE"`, `scan_on_push = true`, bounded lifecycle policy, and `force_delete = false` default.
- `guarded-ecs-fargate` hardcodes `readonlyRootFilesystem = true`, `privileged = false`, dropped `ALL` capabilities, `assign_public_ip = false`, separated execution/task IAM roles, non-root user validation, plaintext secret-key rejection, and `desired_count = 0` / `enable_container_insights = false` defaults.
- `github-oidc-role` preserves all 12 existing unit tests while verifying new structured environment/branch claim builders and wildcard rejections.
- All `.tftest.hcl` suites execute 100% offline via `mock_provider "aws"` with zero AWS API calls.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete the new test files, revert `github_oidc_role.tftest.hcl`, and delete `specs/changes/phase-6b-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/phase-6b-ecs-ecr-oidc-tests`.
