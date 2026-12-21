# ADR-0009: Guarded Container Registry (`guarded-ecr-repo`), Hardened Fargate Runtime (`guarded-ecs-fargate`), and OIDC Environment Claims

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Steven Dunn

## Context
With multi-account AWS Organizations (`ADR-0006`), reusable Security Baseline & KMS modules (`ADR-0007`), and 3-tier networking & fail-closed security group modules (`ADR-0008`) in place, workload environments (`dev`, `staging`, `prod`, and ephemeral `preview`) need two final core platform building blocks before multi-account deployment:

1. **Container Supply Chain & Compute Guardrails:** Cloud-native services deployed on AWS require an immutable, scan-on-push Amazon ECR repository and a hardened ECS Fargate cluster/task/service foundation that enforces non-root execution, read-only root filesystems, private-only networking, least-privilege execution/task IAM separation, optional sidecar containers, and optional progressive delivery (`CODE_DEPLOY` / ALB target-group hooks)—while maintaining our hard **`$0.00/month` idle cost guardrail**.
2. **Environment-Scoped GitHub Actions OIDC Claims:** When a GitHub Actions job declares `environment: <name>` (e.g. `dev`, `staging`, `prod`, `preview`), GitHub emits an OIDC `sub` claim ending in `:environment:<name>` instead of `:ref:refs/heads/<branch>`. Extending `infra/modules/github-oidc-role/` with first-class `allowed_environments`, `allowed_branches`, and `allow_pull_requests` inputs eliminates hand-assembled subject strings, preserves `ADR-0002` immutable ID prefixes automatically, and pairs AWS IAM trust policies with GitHub Environment protection rules (required reviewers and branch deployment restrictions).

## Decision
Implement two new reusable modules under `infra/modules/` and extend `infra/modules/github-oidc-role/` backward-compatibly, all pinned to Terraform `~> 1.9` and `hashicorp/aws ~> 5.0`:

1. **Reusable `infra/modules/guarded-ecr-repo/` Module (`$0.00/month` Empty):**
   - **Immutable Image Tags:** Hardcode `image_tag_mutability = "IMMUTABLE"` (`CKV_AWS_51`) so published digests/tags cannot be silently overwritten.
   - **Vulnerability Scanning:** Hardcode `image_scanning_configuration { scan_on_push = true }` (`CKV_AWS_163`).
   - **Encryption at Rest (`$0.00/month` Default + Opt-In CMK):** Default to `AES256` (`$0.00/month`) when `kms_key_arn == ""` and automatically switch to `KMS` with `kms_key = var.kms_key_arn` when a customer-managed KMS key ARN is supplied (narrow inline Checkov skip for `CKV_AWS_136` referencing `ADR-0009`).
   - **Bounded Storage Lifecycle Policy:** Always attach `aws_ecr_lifecycle_policy.this` expiring untagged images after `untagged_image_expiry_days` (default `7`, range `1..90`) and capping total retained images at `max_image_count` (default `20`, range `1..500`).
   - **Least-Privilege Repository Policy (Optional):** When `pull_principal_arns`, `push_principal_arns`, or `pull_organization_id` are supplied, generate a scoped `aws_ecr_repository_policy` forbidding unauthenticated public access (`CKV_AWS_32`):
     - Pull principals (or accounts matching `aws:PrincipalOrgID == var.pull_organization_id`) receive read-only pull actions (`ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer`, `ecr:BatchCheckLayerAvailability`).
     - Push principals receive scoped push/pull actions without `ecr:*` or repository-deletion rights.
   - **Deletion Protection:** Default `force_delete = false` (`nullable = false`), allowing explicit opt-in (`true`) only for disposable/ephemeral preview repositories.

2. **Reusable `infra/modules/guarded-ecs-fargate/` Module (`$0.00/month` Idle at `desired_count = 0`):**
   - **Fargate-Only Cluster (`$0.00/month` Idle):** Provision `aws_ecs_cluster.this` + `aws_ecs_cluster_capacity_providers.this` (`FARGATE` and `FARGATE_SPOT`). Default `enable_container_insights = false` to avoid CloudWatch Container Insights custom metric charges while idle (narrow inline Checkov skip for `CKV_AWS_65` referencing `ADR-0009`; verified enabled in offline tests).
   - **Dedicated CloudWatch Log Group:** Create `/ecs/${var.name_prefix}` with `log_retention_days` defaulting to `365` (satisfies `CKV_AWS_338` at `$0.00/month` when zero logs are ingested; validated `>= 7`) and optional `log_group_kms_key_arn` (narrow inline Checkov skip for `CKV_AWS_158` referencing `ADR-0009`).
   - **Strict Execution vs. Task IAM Role Separation:**
     - **Task Execution Role (`aws_iam_role.execution`):** Trust policy restricted to `ecs-tasks.amazonaws.com` with `aws:SourceAccount` and `aws:SourceArn` confused-deputy conditions. Least-privilege inline policy grants `logs:CreateLogStream` and `logs:PutLogEvents` strictly on `${aws_cloudwatch_log_group.this.arn}:*`, plus optional scoped ECR pull on `var.ecr_repository_arns` (with AWS-required `ecr:GetAuthorizationToken` on `*` documented inline) and optional Secrets Manager / SSM Parameter reads scoped strictly to `var.secret_arns`.
     - **Task Role (`aws_iam_role.task`):** Separate workload IAM role with identical confused-deputy trust conditions and zero default permissions; attaches caller-provided `var.task_role_inline_policy_json` only when non-empty.
   - **Hardened Fargate Task Definition (`awsvpc`, Non-Root, Read-Only Root FS):**
     - Enforce `readonlyRootFilesystem = true` (`CKV_AWS_336`), `privileged = false`, `linuxParameters.capabilities.drop = ["ALL"]`, `initProcessEnabled = true`, and `awslogs` logging on the primary container and every optional sidecar container.
     - Validate `container_user` (default `"65532:65532"`) to reject `root`, `0`, or `0:*`.
     - Support optional writable `/tmp` ephemeral volume (`enable_tmp_volume = true`) and optional `sidecar_containers` (e.g., telemetry collectors or sidecar proxies).
     - Validate `container_environment` keys to reject obvious secret names (`PASSWORD`, `SECRET`, `TOKEN`, `PRIVATE_KEY`, `API_KEY`), steering callers to `container_secrets` (Secrets Manager / SSM ARNs, `CKV_AWS_97`).
   - **Private-Only Service & Progressive Delivery Hooks:**
     - Hardcode `assign_public_ip = false` in `network_configuration` (`CKV_AWS_333`) with caller-supplied private subnets and guarded security groups.
     - Default `desired_count = 0` (`$0.00/month` idle cost), `enable_execute_command = false`, and `deployment_controller_type = "ECS"` (also supporting `"CODE_DEPLOY"` for blue/green and canary releases alongside optional `load_balancers`).

3. **Backward-Compatible Extension to `infra/modules/github-oidc-role/` (Extends `ADR-0002`):**
   - Add structured, wildcard-free claim builder inputs:
     - `allowed_branches` (`list(string)`, default `[]`) → `${local.repo_sub_prefix}ref:refs/heads/<branch>`
     - `allowed_environments` (`list(string)`, default `[]`) → `${local.repo_sub_prefix}environment:<env>`
     - `allow_pull_requests` (`bool`, default `false`) → `${local.repo_sub_prefix}pull_request`
   - Merge structured claims with any explicit `allowed_subs` via `distinct(concat(...))`, falling back to `local.default_subs` (`main` + `pull_request`) when no structured claims and no `allowed_subs` are supplied—preserving 100% compatibility with existing callers and all 12 existing tests.
   - Export `effective_subs` (`list(string)`) so environments and contract tests can audit resolved trust claims directly.

## Consequences
- **Positive:**
  - Completes the reusable AWS guardrail module library (`github-oidc-role`, `guarded-s3-bucket`, `org-scp-guardrails`, `guarded-kms-key`, `aws-security-baseline`, `guarded-vpc`, `guarded-security-group`, `guarded-ecr-repo`, `guarded-ecs-fargate`) at `$0.00/month` idle cost.
  - Enforces container runtime hardening (non-root, read-only root FS, dropped Linux capabilities, private-only ENIs, separated IAM roles) and immutable ECR tags at plan time before any container runs.
  - Enables isolated per-environment GitHub Actions OIDC roles (`dev`, `staging`, `prod`, `preview`) backed by GitHub Environment protection rules.
- **Negative:**
  - Containers that require runtime scratch files must write to `/tmp` (via the optional ephemeral volume) rather than the immutable container root filesystem.
  - `ecr:GetAuthorizationToken` in AWS IAM does not support resource-level ARN constraints and therefore requires `resources = ["*"]` when `ecr_repository_arns` is non-empty; this single AWS-mandated statement is isolated and annotated with a narrow inline Checkov justification.
- **Alternatives Rejected:**
  - *Using `AmazonECSTaskExecutionRolePolicy` AWS managed policy:* Grants overly broad `logs:CreateLogStream`/`PutLogEvents` and `ecr:*` read access across `*` resources instead of scoping logs to the single service log group and ECR pulls to explicit repository ARNs.
  - *Allowing `MUTABLE` ECR tags by default:* Permits tag mutability drift (`latest` overwrites) and undermines digest-pinned supply-chain verification.
  - *Running a live `desired_count = 1` sample service by default:* Costs ~$8–$15/month per idle environment across `dev`/`staging`/`prod`, violating our `$0.00/month` idle cost guardrail.
