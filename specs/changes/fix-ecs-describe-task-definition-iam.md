# Change Plan: Fix `ecs:DescribeTaskDefinition` IAM Resource Scope in `ci_plan_readonly`

## Context & Root Cause
Live CI runs (`Terraform Plan (dev)` on PR #49 and `Drift Detection` run `51050311952`) reported phantom drift:
`# module.foundation.module.ecs_fargate.aws_ecs_task_definition.this has been deleted`.

Investigation against AWS's IAM Service Authorization Reference (`list_ecs.html`) and `terraform-provider-aws` (`internal/service/ecs/task_definition.go`) confirmed:
1. `ecs:DescribeTaskDefinition` does **not** support resource-level ARNs in AWS IAM; restricting it to `task-definition/<prefix>-*:*` causes AWS ECS to return `AccessDeniedException` with HTTP `400 Bad Request`.
2. `terraform-provider-aws`'s `findTaskDefinition()` treats any HTTP `400 Bad Request` as `retry.NotFoundError`, causing Terraform to silently mark the live task definition as deleted instead of raising an IAM error.
3. Because `ecs:DescribeTaskDefinition` is genuinely unrestrictable by resource ARN in AWS IAM, moving it into `ReadUnrestrictableAwsDescribeApis` (`resources = ["*"]`) preserves Checkov `CKV_AWS_356` compliance with zero skips, while `task-definition/<prefix>-*:*` remains in `ReadWorkloadSecurityAndDataMetadata` for `ecs:ListTagsForResource`.

## Target Files
- `specs/changes/fix-ecs-describe-task-definition-iam.md` (this plan)
- `infra/modules/workload-foundation/main.tf`

## Invariants
- Zero Checkov `CKV_AWS_356` skips or failures.
- All other ECS actions (`ecs:DescribeClusters`, `ecs:DescribeServices`, `ecs:ListTagsForResource`) remain scoped to explicit resource ARNs.
- Read-only CI boundary remains intact (no write/mutate permissions added).

## Verification
- Local `pytest -q`, secret scan, and HCL formatting/newline check.
- CI `Deterministic Verification Gate` (including TFLint, Checkov `CKV_AWS_356`, and all 93 native Terraform tests).
- After merge and human `terraform apply` on `dev`, re-running `Drift Detection` verifies exit code `0` and automatic closure of Issue #50.

## Rollback Steps
- Revert the single-line action move in `infra/modules/workload-foundation/main.tf` and re-apply `dev` if ever needed.
