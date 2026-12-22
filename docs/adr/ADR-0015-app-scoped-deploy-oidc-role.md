# ADR-0015: Dedicated App-Scoped GitHub Actions Deploy OIDC Role

- **Status:** Accepted
- **Date:** 2026-12-22
- **Deciders:** Steven Dunn

## Context
Downstream application delivery repositories (starting with `StevenDunn/hardened-container-supply-chain`) need short-lived AWS credentials in `dev`, `staging`, and `prod` workload accounts to push immutable ECR images, spin up/tear down ephemeral app-layer Terraform stacks, register ECS task definitions, and execute AWS CodeDeploy canary releases. Reusing `platform-guardrails-aws`'s read-only plan roles would violate separation of duties and couple application delivery to landing-zone IAM.

## Decision
1. **Export `oidc_provider_arn` from `workload-foundation`:** Allow additional repository-scoped IAM roles in the same workload account to share the existing `token.actions.githubusercontent.com` OIDC provider without recreating it.
2. **Create `infra/modules/app-deploy-oidc-role`:** Wraps `infra/modules/github-oidc-role` with immutable `github_org_id` + `github_repo_id` pinning, `allow_pull_requests = false`, and a least-privilege inline policy strictly scoped to:
   - Amazon ECR push/pull on the environment's `ecr_repository_arn` (`ecr:GetAuthorizationToken` requires `*`).
   - ECS, CodeDeploy, ALB, RDS Aurora Serverless v2, CloudWatch Alarms, Secrets Manager, and Security Groups scoped to the app's `<app_prefix>-*` resources and account/region.
   - `iam:PassRole` restricted to `<app_prefix>-*` roles with `iam:PassedToService` limited to `ecs-tasks.amazonaws.com` and `codedeploy.amazonaws.com`.
   - S3 Terraform remote state (`apps/<github_repo>/*`) and shared state KMS CMK (when configured).
   - Zero AWS Organizations, CloudTrail, Access Analyzer, or wildcard IAM user/key permissions.
3. **Wire Opt-In Instances in `infra/envs/{dev,staging,prod}`:** Controlled by `enable_app_deploy_role` (default `false` so resting platform plans remain zero-change until explicitly enabled). `prod` restricts trust exclusively to `environment:prod` (`allowed_branches = []`).

## Consequences
- **Positive:** Strict zero-shared-CI-role boundary; immutable repo/org ID pinning prevents repo-rename hijacking; `$0.00/mo` IAM cost.
- **Negative:** Requires one `terraform apply -var="enable_app_deploy_role=true"` per workload environment when onboarding a live app demo.
- **Alternatives Rejected:**
  - *Granting write permissions to `github-actions-*-plan`:* Breaks read-only platform plan guarantees and widens blast radius.
