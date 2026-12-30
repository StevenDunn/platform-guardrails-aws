# Change Plan: Eliminate Perpetual ECS Task Definition Drift (`capabilities.add`)

## Context & Root Cause
Live `terraform plan` against `infra/envs/dev` showed perpetual forced replacement of `aws_ecs_task_definition.this` due to AWS ECS returning `"capabilities": { "add": [], "drop": ["ALL"] }` while `guarded-ecs-fargate` omitted `"add"`.

Inspection of `hashicorp/terraform-provider-aws` (`internal/service/ecs/container_definitions.go`) confirmed that `containerDefinitions.reduce()` normalizes top-level empty slices (`systemControls`, `secrets`, `mountPoints`, etc.) to `nil`, but does not normalize `linuxParameters.capabilities.add`, causing `containerDefinitionsAreEquivalent()` to return `false` whenever `add` is omitted.

## Target Files
- `specs/changes/fix-ecs-capabilities-add-drift.md` (this plan)
- `infra/modules/guarded-ecs-fargate/main.tf` (explicitly set `add = []` alongside `drop = ["ALL"]` on primary and sidecar containers)

## Invariants
- Zero Linux capabilities added (`add = []`) and all dropped (`drop = ["ALL"]`).
- Zero breaking changes to module inputs/outputs; `guarded_ecs_fargate.tftest.hcl` and Checkov remain green.
- Eliminates perpetual replacement drift on `aws_ecs_task_definition.this` across `dev`, `staging`, and `prod`.

## Rollback Steps
- Revert the 2-line addition in `infra/modules/guarded-ecs-fargate/main.tf`.
