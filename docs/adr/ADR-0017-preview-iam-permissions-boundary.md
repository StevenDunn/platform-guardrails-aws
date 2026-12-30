# ADR-0017: Mandatory IAM Permissions Boundary for Ephemeral PR Preview Roles

- **Status:** Accepted
- **Date:** 2026-12-30

## Context
In `infra/envs/preview-bootstrap/main.tf`, the ephemeral PR preview deployer OIDC role (`github-actions-preview-deployer`) holds `iam:CreateRole`, `iam:PutRolePolicy`, and `iam:UpdateAssumeRolePolicy` on `arn:aws:iam::<account>:role/preview-pr-*` so preview stacks can create ECS execution and task roles. Without an IAM Permissions Boundary requirement on `iam:CreateRole`, a compromised PR workflow could create `role/preview-pr-admin` with an unrestricted inline policy and an assume-role policy trusting itself, escalating to full administrator privileges within the `preview` sandbox account (bypassing prefix-scoped resource boundaries).

## Decision
1. Define a dedicated managed IAM policy (`preview-role-permissions-boundary`) in `infra/envs/preview-bootstrap/main.tf` that caps the maximum effective permissions of any `preview-pr-*` role strictly to ECS task execution (ECR pull on `preview-pr-*` repositories + `ecr:GetAuthorizationToken`, and CloudWatch Logs write on `/ecs/preview-pr-*` log groups).
2. Enforce `StringEquals: { "iam:PermissionsBoundary": aws_iam_policy.preview_role_boundary.arn }` on `iam:CreateRole` (and `iam:PutRolePermissionsBoundary`) in the preview deployer policy, and explicitly `Deny` `iam:DeleteRolePermissionsBoundary` on `role/preview-pr-*` plus `iam:CreatePolicyVersion` / `iam:DeletePolicy` / `iam:SetDefaultPolicyVersion` on the boundary policy itself.
3. Add an optional `permissions_boundary_arn` variable (default `null`) to `infra/modules/guarded-ecs-fargate` and wire `preview_role_permissions_boundary_arn` through `infra/envs/preview` so every preview ECS role attaches the boundary automatically.

## Consequences
- **Positive:** Closes the IAM privilege-escalation vector in the `preview` sandbox account using AWS-native IAM enforcement; even if a PR workflow attempts to attach `*:*` to a `preview-pr-*` role, effective permissions are strictly intersected with the boundary.
- **Trade-offs:** Deploying `infra/envs/preview` requires passing `permissions_boundary_arn` (output from `infra/envs/preview-bootstrap`).
