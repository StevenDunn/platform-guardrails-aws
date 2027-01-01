# Change Plan: Mandatory IAM Permissions Boundary for Ephemeral PR Preview Roles

- **Slug:** `preview-iam-permissions-boundary`
- **ADR:** [ADR-0017](../../docs/adr/ADR-0017-preview-iam-permissions-boundary.md)

## Goal
Close the IAM privilege-escalation vector in `infra/envs/preview-bootstrap` by requiring an IAM Permissions Boundary on every `preview-pr-*` role created by the preview OIDC deployer, explicitly denying boundary removal/tampering, and wiring optional `permissions_boundary_arn` support into `infra/modules/guarded-ecs-fargate` and `infra/envs/preview`.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `docs/adr/ADR-0017-preview-iam-permissions-boundary.md`
  - `docs/adr/INDEX.md`
  - `specs/changes/preview-iam-permissions-boundary.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `infra/envs/preview-bootstrap/main.tf` (create `aws_iam_policy.preview_role_boundary`, require `iam:PermissionsBoundary` on `iam:CreateRole`, deny `iam:DeleteRolePermissionsBoundary` and boundary policy tampering)
  - `infra/envs/preview-bootstrap/outputs.tf` (export `preview_role_permissions_boundary_arn`)
  - `infra/modules/guarded-ecs-fargate/variables.tf` & `infra/modules/guarded-ecs-fargate/main.tf` (add optional `permissions_boundary_arn = null` attached to execution & task IAM roles)
  - `infra/modules/guarded-ecs-fargate/tests/*.tftest.hcl` (verify `permissions_boundary` attachment when provided)
  - `infra/envs/preview/variables.tf`, `infra/envs/preview/main.tf`, `infra/envs/preview/terraform.tfvars.example` (wire optional `preview_role_permissions_boundary_arn` into `guarded-ecs-fargate`)
  - `tests/test_ephemeral_preview_contract.py` (assert permissions boundary policy, `iam:PermissionsBoundary` condition on `iam:CreateRole`, and explicit boundary-tamper `Deny` statement)
- **Phase 3 — Higher-Scope Tests:**
  - `tests/integration/test_preview_permissions_boundary_e2e.py` (cross-boundary E2E check verifying `preview-bootstrap` boundary enforcement, `guarded-ecs-fargate` propagation, and `preview` wiring stay in lockstep)
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/ephemeral-pr-preview-environments.md` (document IAM Permissions Boundary enforcement)
  - `docs/SECURITY_CONTROLS.md` (record preview IAM permissions boundary control)
  - Archive `specs/changes/preview-iam-permissions-boundary.md` -> `specs/changes/archive/preview-iam-permissions-boundary.md`

## Invariants
1. Preview OIDC deployer CANNOT call `iam:CreateRole` on `role/preview-pr-*` without attaching `aws_iam_policy.preview_role_boundary.arn`.
2. Preview OIDC deployer is explicitly denied from deleting/altering the permissions boundary on any role or modifying the boundary policy itself.
3. Existing `guarded-ecs-fargate` callers remain 100% backwards-compatible (`permissions_boundary_arn` defaults to `null`).
4. `python3 scripts/verify.py` (including Terraform validate, offline `terraform test`, TFLint, and Checkov) passes cleanly.

## Rollback Steps
1. Revert Phase 2–4 commits via `git revert <sha>`.
2. Run `python3 scripts/verify.py`.
