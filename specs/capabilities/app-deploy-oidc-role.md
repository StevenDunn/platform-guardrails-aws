# Capability Baseline: App-Scoped GitHub Actions Deploy OIDC Role

## Summary
Reusable `infra/modules/app-deploy-oidc-role` module (`ADR-0015`) wired as an opt-in (`enable_app_deploy_role = false` default) role in `infra/envs/{dev,staging,prod}` for downstream application delivery repositories (pre-configured for `StevenDunn/hardened-container-supply-chain`, `org_id=959959`, `repo_id=1507538151`).

## Active Guarantees
- **Zero Shared CI Roles:** Completely separate from `github-actions-*-plan` read-only platform roles.
- **Immutable OIDC Pinning:** Requires numeric `github_org_id` + `github_repo_id`, forbids pull requests (`allow_pull_requests = false`), and restricts `prod` strictly to `environment:prod` (`allowed_branches = []`).
- **Least-Privilege Prefix & Service Boundaries:** ECR push/pull scoped to the environment's `ecr_repository_arn`; ECS, CodeDeploy, ALB, Aurora, CloudWatch, and IAM role actions scoped to `<app_name_prefix>-*`; `iam:PassRole` restricted to `ecs-tasks.amazonaws.com` and `codedeploy.amazonaws.com`; S3 state scoped to `apps/<github_repo>/*`.
