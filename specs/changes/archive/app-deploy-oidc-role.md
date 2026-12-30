# Delta Plan: App-Scoped GitHub Actions Deploy OIDC Role (`dev`, `staging`, `prod`)

## Goal
Add a reusable, least-privilege `app-deploy-oidc-role` module in `platform-guardrails-aws` and wire optional (`enable_app_deploy_role`) instances into `infra/envs/{dev,staging,prod}` pinned to `StevenDunn/hardened-container-supply-chain` (`github_org_id = "959959"`, `github_repo_id = "1507538151"`) for live canary demos with zero shared CI roles and zero Organizations/VPC/CloudTrail permissions.

## Target Files
- `specs/changes/app-deploy-oidc-role.md` (this delta plan)
- `specs/capabilities/app-deploy-oidc-role.md` (living capability baseline)
- `docs/adr/ADR-0015-app-scoped-deploy-oidc-role.md`
- `docs/adr/INDEX.md` (append ADR-0015)
- `infra/modules/workload-foundation/outputs.tf` (export `oidc_provider_arn`)
- `infra/modules/app-deploy-oidc-role/{versions,variables,main,outputs}.tf`
- `infra/envs/{dev,staging,prod}/{variables,main,outputs}.tf`
- `tests/test_app_deploy_oidc_contract.py`
- `README.md`

## Invariants
1. Existing read-only `github-actions-*-plan` roles remain completely untouched and separate.
2. App deploy OIDC role pins immutable `github_org_id` + `github_repo_id`, forbids pull-request assumption (`allow_pull_requests = false`), and in `prod` restricts assumption exclusively to `environment:prod`.
3. Inline IAM policy grants zero Organizations, CloudTrail, KMS admin, or wildcard IAM permissions; ECR push/pull is scoped to the environment's `ecr_repository_arn`; S3 remote state access is scoped to `apps/<app_repo>/*`; `iam:PassRole` is restricted to `ecs-tasks.amazonaws.com` and `codedeploy.amazonaws.com` on `<app_prefix>-*` roles.
4. `enable_app_deploy_role` defaults to `false` so existing `dev`/`staging`/`prod` plans have zero unexpected drift until explicitly enabled for a live demo.
5. All CI gates (`terraform fmt`, `validate`, `tflint`, `checkov`, `pytest`, `Terraform Plan (dev)`) pass cleanly.

## Rollback Steps
1. Close the draft PR or revert the commit on `main`.
