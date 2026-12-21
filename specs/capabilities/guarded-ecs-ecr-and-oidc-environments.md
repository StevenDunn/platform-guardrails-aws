# Capability Baseline: Guarded ECR (`guarded-ecr-repo`), Hardened Fargate (`guarded-ecs-fargate`), & OIDC Environment Claims

- **Status:** Active (merged on `main`; `$0.00/month` live idle cost with empty ECR repos and `desired_count = 0`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0002](../../docs/adr/ADR-0002-immutable-oidc-subjects.md), [ADR-0009](../../docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md)
- **Security Controls Matrix:** [docs/SECURITY_CONTROLS.md](../../docs/SECURITY_CONTROLS.md)
- **Implementation:**
  - Reusable ECR module: `infra/modules/guarded-ecr-repo/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Reusable ECS Fargate module: `infra/modules/guarded-ecs-fargate/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Extended OIDC module: `infra/modules/github-oidc-role/` (`variables.tf`, `main.tf`, `outputs.tf`)

## Purpose
Provide reusable, `$0.00/month`-idle AWS container supply-chain and compute guardrail modules alongside environment-scoped GitHub Actions OIDC subject claim builders so multi-account workload stacks (`dev`, `staging`, `prod`, and ephemeral `preview`) enforce immutable images, non-root read-only containers, private-only networking, and GitHub Environment-gated IAM federation out of the box.

## Module 1: `infra/modules/guarded-ecr-repo/`
- **Immutable Supply-Chain Defaults:** Hardcodes `image_tag_mutability = "IMMUTABLE"` (`CKV_AWS_51`) and `scan_on_push = true` (`CKV_AWS_163`).
- **Encryption at Rest:** Defaults to `AES256` (`$0.00/month` idle; narrow `ADR-0009` skip for `CKV_AWS_136`) and switches automatically to `KMS` when `kms_key_arn` is provided.
- **Bounded Lifecycle Policy:** Always attaches `aws_ecr_lifecycle_policy.this` expiring untagged images after `untagged_image_expiry_days` (default `7`, range `1..90`) and capping retained images at `max_image_count` (default `20`, range `1..500`).
- **Optional Least-Privilege Repository Policy:** Generates `aws_ecr_repository_policy.this` only when `pull_principal_arns`, `push_principal_arns`, or `pull_organization_id` are provided, using `aws:PrincipalOrgID` for org-wide pulls and never allowing unauthenticated public access (`CKV_AWS_32`).
- **Deletion Protection:** Defaults `force_delete = false` (`nullable = false`).
- **Outputs:** `repository_arn`, `repository_url`, `repository_name`, `registry_id`.

## Module 2: `infra/modules/guarded-ecs-fargate/`
- **Fargate Cluster & Logs (`$0.00/month` Idle):**
  - Provisions `aws_ecs_cluster.this` + `aws_ecs_cluster_capacity_providers.this` (`FARGATE`, `FARGATE_SPOT`) with `enable_container_insights = false` by default (`ADR-0009` skip for `CKV_AWS_65`).
  - Provisions dedicated `/ecs/<name_prefix>` CloudWatch Log Group with `log_retention_days = 365` default (`CKV_AWS_338` at `$0/mo` idle) and optional `log_group_kms_key_arn` (`ADR-0009` skip for `CKV_AWS_158`).
- **Separated Least-Privilege IAM Roles (`CKV_AWS_249`):**
  - Both `aws_iam_role.execution` and `aws_iam_role.task` restrict `sts:AssumeRole` to `ecs-tasks.amazonaws.com` with `aws:SourceAccount` and `aws:SourceArn` confused-deputy conditions.
  - Execution role grants `logs:CreateLogStream`/`logs:PutLogEvents` strictly on `${aws_cloudwatch_log_group.this.arn}:*`, optional scoped ECR pull on `ecr_repository_arns`, and optional scoped `secretsmanager:GetSecretValue` / `ssm:GetParameters` on `secret_arns`.
  - Task role starts with zero default permissions and optionally attaches `task_role_inline_policy_json`.
- **Hardened Container Task Definition & Sidecars:**
  - Enforces `readonlyRootFilesystem = true` (`CKV_AWS_336`), `privileged = false`, `linuxParameters.capabilities.drop = ["ALL"]`, `initProcessEnabled = true`, and `awslogs` streaming on both the primary container and every optional entry in `sidecar_containers`.
  - Validates `container_user` (default `"65532:65532"`) and sidecar `user` to reject `root`, `0`, or `0:*`, and rejects secret-like plaintext keys (`PASSWORD`, `SECRET`, `TOKEN`, `PRIVATE_KEY`, `API_KEY`) in `container_environment` and sidecar `environment` (steering callers to `container_secrets`).
  - Mounts an optional ephemeral `/tmp` volume (`enable_tmp_volume = true`) for scratch files under a read-only root filesystem.
- **Private-Only Service & Progressive Delivery Hooks:**
  - Hardcodes `assign_public_ip = false` (`CKV_AWS_333`) and `platform_version = "LATEST"` (`CKV_AWS_332`) across caller-supplied private subnets (`>= 2`) and security groups (`>= 1`).
  - Defaults `desired_count = 0` (`$0.00/month` idle), `enable_execute_command = false`, and supports both `"ECS"` (rolling) and `"CODE_DEPLOY"` (blue/green & canary) deployment controllers plus optional ALB `load_balancers`.
- **Outputs:** `cluster_id`, `cluster_arn`, `cluster_name`, `service_id`, `service_name`, `task_definition_arn`, `task_execution_role_arn`, `task_role_arn`, `log_group_name`, `log_group_arn`.

## Module 3 Extension: `infra/modules/github-oidc-role/`
- Adds structured, wildcard-free claim builder inputs:
  - `allowed_branches` (`list(string)`, default `[]`) → `${local.repo_sub_prefix}ref:refs/heads/<branch>`
  - `allowed_environments` (`list(string)`, default `[]`) → `${local.repo_sub_prefix}environment:<env>`
  - `allow_pull_requests` (`bool`, default `false`) → `${local.repo_sub_prefix}pull_request`
- Preserves immutable `ADR-0002` `repo:<org>@<org_id>/<repo>@<repo_id>:` prefixes automatically and falls back to `local.default_subs` (`main` + `pull_request`) when neither structured claims nor explicit `allowed_subs` are supplied.
- Exports `effective_subs` alongside the backward-compatible `allowed_subs` output.
