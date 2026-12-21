# Change Plan: `guarded-ecr-repo`, `guarded-ecs-fargate`, & `github-oidc-role` Environment Claims (Phase 6b)

## Goal
Implement two reusable, `$0.00/month`-idle AWS container guardrail modules—`infra/modules/guarded-ecr-repo/` (immutable tags, scan-on-push, bounded lifecycle policy, optional KMS & least-privilege org/principal repository policy) and `infra/modules/guarded-ecs-fargate/` (hardened Fargate cluster/task/service enforcing non-root, read-only root FS, dropped capabilities, private-only ENIs, separated execution/task IAM roles, optional sidecars & CodeDeploy/ALB hooks, `desired_count = 0` idle)—and extend `infra/modules/github-oidc-role/` backward-compatibly with first-class `allowed_environments`, `allowed_branches`, and `allow_pull_requests` claim builders per `ADR-0009`.

*(This PR delivers `ADR-0009` and this change plan only. Module `.tf` files, `SECURITY_CONTROLS.md` updates, capability baseline docs, and automated unit/contract tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0009)
- `specs/changes/guarded-ecs-ecr-and-oidc-environments.md` (add — this change plan)

### Planned Implementation PR
- `infra/modules/guarded-ecr-repo/{versions,variables,main,outputs}.tf` (planned — immutable ECR repo, scan-on-push, AES256/KMS encryption, lifecycle policy, optional least-privilege pull/push repo policy)
- `infra/modules/guarded-ecs-fargate/{versions,variables,main,outputs}.tf` (planned — Fargate cluster, CloudWatch log group, confused-deputy-protected least-privilege execution & task IAM roles, hardened non-root read-only task definition with optional sidecars, private-only ECS service at `desired_count = 0` default)
- `infra/modules/github-oidc-role/{variables,main,outputs}.tf` (planned edit — add backward-compatible `allowed_branches`, `allowed_environments`, `allow_pull_requests`, and `effective_subs` output)
- `docs/SECURITY_CONTROLS.md` (planned edit — move container runtime, immutable registry, and environment-scoped OIDC controls from planned to implemented)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/guarded-ecs-ecr-and-oidc-environments.md` (planned — living capability baseline)
- `infra/modules/guarded-ecr-repo/tests/guarded_ecr_repo.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests covering immutable/scan-on-push defaults, KMS opt-in, org/principal repo policies, and validations)
- `infra/modules/guarded-ecs-fargate/tests/guarded_ecs_fargate.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests covering `$0` idle defaults, hardened container JSON assertions, sidecars, CodeDeploy/ALB hooks, ECR/Secrets execution permissions, and root/secret-env rejections)
- `infra/modules/github-oidc-role/tests/github_oidc_role.tftest.hcl` (planned edit — add unit tests for `allowed_environments`, `allowed_branches`, `allow_pull_requests`, immutable-ID environment subjects, and wildcard rejection)
- `tests/test_guarded_containers_contract.py` (planned — static guardrail assertions, `ADR-0009` & `SECURITY_CONTROLS.md` checks, and `terraform test` bridges for both new modules)

## Planned Interfaces

### Module 1: `infra/modules/guarded-ecr-repo/`
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `name` | `string` | *(required)* | Lowercase ECR repository name (`2..256` chars, `^[a-z0-9]+([._/-][a-z0-9]+)*$`). |
| `kms_key_arn` | `string` | `""` (`nullable = false`) | Optional KMS key ARN; empty uses `AES256` (`$0/mo`), non-empty switches to `KMS` (validated ARN). |
| `untagged_image_expiry_days` | `number` | `7` (`nullable = false`) | Days before expiring untagged images (`1..90`). |
| `max_image_count` | `number` | `20` (`nullable = false`) | Maximum number of retained images in lifecycle policy (`1..500`). |
| `pull_principal_arns` | `list(string)` | `[]` (`nullable = false`) | Optional AWS IAM principal ARNs granted least-privilege ECR pull access. |
| `push_principal_arns` | `list(string)` | `[]` (`nullable = false`) | Optional AWS IAM principal ARNs granted scoped ECR push/pull access (no delete). |
| `pull_organization_id` | `string` | `""` (`nullable = false`) | Optional AWS Organizations ID (`^o-[a-z0-9]{10,32}$`) granted read-only pull via `aws:PrincipalOrgID`. |
| `force_delete` | `bool` | `false` (`nullable = false`) | Protection against deleting non-empty repos (opt-in `true` only for ephemeral previews). |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

- **Outputs:** `repository_arn`, `repository_url`, `repository_name`, `registry_id`.

### Module 2: `infra/modules/guarded-ecs-fargate/`
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `name_prefix` | `string` | *(required)* | Lowercase prefix (`3..32` chars) for cluster, service, roles, and `/ecs/<prefix>` log group. |
| `private_subnet_ids` | `list(string)` | *(required)* | At least 2 private subnet IDs (`^subnet-[0-9a-f]+$`). |
| `security_group_ids` | `list(string)` | *(required)* | At least 1 security group ID (`^sg-[0-9a-f]+$`). |
| `container_name` | `string` | `"app"` (`nullable = false`) | Primary container name (`^[a-z0-9][a-z0-9-]{0,62}$`). |
| `container_image` | `string` | *(required)* | Non-empty container image URI (digest-pinned or immutable tag recommended). |
| `container_port` | `number` | `8080` (`nullable = false`) | Primary application port (`1..65535`). |
| `container_user` | `string` | `"65532:65532"` (`nullable = false`) | Non-root UID or `UID:GID`; rejects `root`, `0`, or `0:*`. |
| `cpu` | `number` | `256` (`nullable = false`) | Fargate task CPU units (`256`, `512`, `1024`, `2048`, `4096`). |
| `memory` | `number` | `512` (`nullable = false`) | Fargate task memory in MiB (`>= 512`). |
| `desired_count` | `number` | `0` (`nullable = false`) | Service task count (`>= 0`; defaults to `0` for `$0.00/month` idle cost). |
| `enable_container_insights` | `bool` | `false` (`nullable = false`) | Paid toggle: CloudWatch Container Insights (off by default for `$0/mo` idle). |
| `enable_execute_command` | `bool` | `false` (`nullable = false`) | ECS Exec interactive shell toggle (disabled by default for least privilege). |
| `enable_tmp_volume` | `bool` | `true` (`nullable = false`) | Mounts ephemeral writable `/tmp` volume so read-only root FS apps have scratch space. |
| `log_retention_days` | `number` | `365` (`nullable = false`) | CloudWatch Logs retention (`>= 7`, default `365` satisfies `CKV_AWS_338` at `$0/mo` idle). |
| `log_group_kms_key_arn` | `string` | `""` (`nullable = false`) | Optional KMS CMK ARN for CloudWatch Logs encryption. |
| `ecr_repository_arns` | `list(string)` | `[]` (`nullable = false`) | Optional ECR repository ARNs granted pull permission on the execution role. |
| `secret_arns` | `list(string)` | `[]` (`nullable = false`) | Optional Secrets Manager / SSM Parameter ARNs granted read access on the execution role. |
| `container_environment` | `map(string)` | `{}` (`nullable = false`) | Non-sensitive environment variables (rejects keys matching `PASSWORD`, `SECRET`, `TOKEN`, `PRIVATE_KEY`, `API_KEY`). |
| `container_secrets` | `map(string)` | `{}` (`nullable = false`) | Map of env var name → Secrets Manager / SSM ARN (`valueFrom`). |
| `sidecar_containers` | `list(object({ name = string, image = string, user = optional(string, "65532:65532"), essential = optional(bool, false), port = optional(number), environment = optional(map(string), {}), command = optional(list(string), []) }))` | `[]` (`nullable = false`) | Optional hardened sidecars (non-root, `readonlyRootFilesystem = true`, `privileged = false`, dropped `ALL` caps, shared `awslogs` group). |
| `deployment_controller_type` | `string` | `"ECS"` (`nullable = false`) | `"ECS"` (rolling) or `"CODE_DEPLOY"` (blue/green & canary releases). |
| `load_balancers` | `list(object({ target_group_arn = string, container_name = string, container_port = number }))` | `[]` (`nullable = false`) | Optional ALB target group attachments. |
| `task_role_inline_policy_json` | `string` | `""` (`nullable = false`) | Optional least-privilege inline policy JSON attached to the separate task IAM role. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

- **Outputs:** `cluster_id`, `cluster_arn`, `cluster_name`, `service_id`, `service_name`, `task_definition_arn`, `task_execution_role_arn`, `task_role_arn`, `log_group_name`, `log_group_arn`.

### Module 3 Extension: `infra/modules/github-oidc-role/`
| New Variable / Output | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `allowed_branches` | `list(string)` | `[]` (`nullable = false`) | Branch names (no `*`, no leading `refs/heads/`) expanded to `${local.repo_sub_prefix}ref:refs/heads/<branch>`. |
| `allowed_environments` | `list(string)` | `[]` (`nullable = false`) | GitHub Deployment Environment names (no `*`, non-empty) expanded to `${local.repo_sub_prefix}environment:<env>`. |
| `allow_pull_requests` | `bool` | `false` (`nullable = false`) | When `true`, appends `${local.repo_sub_prefix}pull_request` to structured claims. |
| `output.effective_subs` | `list(string)` | *(output)* | Final resolved list of OIDC `sub` claims configured in the IAM role trust policy. |

## Invariants
- `guarded-ecr-repo` hardcodes `image_tag_mutability = "IMMUTABLE"`, `scan_on_push = true`, mandatory lifecycle retention policy, `force_delete = false` default, and zero unauthenticated public repository policies.
- `guarded-ecs-fargate` hardcodes `assign_public_ip = false`, `readonlyRootFilesystem = true`, `privileged = false`, dropped `ALL` Linux capabilities, non-root user validation, separated execution/task IAM roles with `aws:SourceAccount`/`aws:SourceArn` confused-deputy conditions, and `desired_count = 0` / `enable_container_insights = false` defaults for **`$0.00/month` idle cost**.
- `github-oidc-role` preserves 100% backward compatibility with existing callers and all 12 existing tests while forbidding wildcards in `allowed_branches` and `allowed_environments`.
- All modules pin `required_version = "~> 1.9"` and `hashicorp/aws ~> 5.0`.
- `python3 scripts/verify.py` passes cleanly offline with zero AWS credentials.

## Teardown & Rollback Steps
- **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/phase-6b-ecs-ecr-oidc-spec`.
- **For future AWS deployments (Phase 7a/8):** Scale ECS services to `desired_count = 0`, destroy services/task definitions/clusters/roles/log groups and ECR repositories via `terraform plan -destroy -out=destroy.tfplan`.
