# Capability Baseline: Automated Ephemeral PR Preview Environments & Scheduled Janitor

- **Status:** Active (merged on `main`)
- **Related ADRs:** [ADR-0002](../../docs/adr/ADR-0002-immutable-oidc-subjects.md), [ADR-0004](../../docs/adr/ADR-0004-remote-terraform-state.md), [ADR-0006](../../docs/adr/ADR-0006-aws-organizations-landing-zone.md), [ADR-0008](../../docs/adr/ADR-0008-guarded-vpc-and-security-group.md), [ADR-0009](../../docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md), [ADR-0010](../../docs/adr/ADR-0010-multi-account-workload-foundations.md), [ADR-0012](../../docs/adr/ADR-0012-ephemeral-pr-preview-environments.md), [ADR-0017](../../docs/adr/ADR-0017-preview-iam-permissions-boundary.md)
- **Implementation:**
  - Account singleton bootstrap: `infra/envs/preview-bootstrap/`
  - Per-PR ephemeral stack: `infra/envs/preview/`
  - Cross-account state grant template: `infra/envs/bootstrap/terraform.tfvars.example` (`state_key = "previews/*"`, `allow_state_write = true`)
  - Lifecycle & janitor workflows: `.github/workflows/preview-environment.yml`, `.github/workflows/preview-janitor.yml`
  - Deterministic CI helpers: `scripts/ci/render_preview_comment.py`, `scripts/ci/preview_janitor.py`

## Purpose
Enable reviewers to provision isolated, production-hardened per-PR AWS preview stacks inside the dedicated `preview` AWS Organizations member account (`Sandbox` OU) on an opt-in basis (`preview` PR label), with guaranteed event-driven teardown on PR unlabel/close and a daily 72-hour TTL janitor sweeper — keeping both idle and active baseline preview spend at `$0.00/month`.

## 1. Account Singleton Layer (`infra/envs/preview-bootstrap/`)
Provisioned once by a human administrator via `OrganizationAccountAccessRole` (`preview-bootstrap/terraform.tfstate`):
- **`aws-security-baseline` + SSE-S3 `access_logs`:** Account S3 Block Public Access, default EBS encryption, strong IAM password policy, IAM Access Analyzer, and free multi-region CloudTrail (all paid toggles `false`).
- **`aws_iam_service_linked_role.ecs`:** Pre-creates `AWSServiceRoleForECS` once so the automated preview deployer never requires `iam:CreateServiceLinkedRole`.
- **`aws_iam_policy.preview_role_boundary` (`ADR-0017`):** Managed IAM Permissions Boundary policy (`preview-role-permissions-boundary`, exported as `preview_role_permissions_boundary_arn`) capping every `preview-pr-*` role to scoped `preview-pr-*` ECR image pulls and `/ecs/preview-pr-*` CloudWatch Log writes.
- **`github-oidc-role` (`github-actions-preview-deployer`):** Strictly restricted to GitHub Environment `preview` (`allowed_environments = ["preview"]`, `allowed_branches = []`, `allow_pull_requests = false`), with least-privilege prefix-scoped IAM permissions:
  - Remote state S3/KMS access strictly limited to `previews/*` (zero access to `bootstrap/*`, `org/*`, `security/*`, `dev/*`, `staging/*`, `prod/*`, or `preview-bootstrap/*`).
  - IAM role creation (`CreatePreviewIamRolesWithBoundary`) strictly requires `StringEquals: { "iam:PermissionsBoundary": aws_iam_policy.preview_role_boundary.arn }` on `role/preview-pr-*`, paired with explicit `DenyPreviewBoundaryTampering` blocking `iam:DeleteRolePermissionsBoundary`, `iam:PutRolePermissionsBoundary`, and boundary policy mutation; `iam:PassRole` is conditioned on `iam:PassedToService = ecs-tasks.amazonaws.com`.
  - ECR (`repository/preview-pr-*`), CloudWatch Logs (`/ecs/preview-pr-*`), ECS (`cluster/preview-pr-*`, `service/preview-pr-*/*`, `task-definition/preview-pr-*`), and EC2 networking scoped to the isolated `preview` account and region (where `SandboxCostAndScopeGuardrail` SCP non-bypassably blocks NAT Gateways, RDS instances/clusters, EKS, Redshift, SageMaker, and EMR).

## 2. Per-PR Ephemeral Layer (`infra/envs/preview/`)
Parameterized by `pr_number` (`1..99999`) with isolated remote state key `previews/pr-<N>/terraform.tfstate`:
- Deterministic non-overlapping `/22` VPC CIDR inside `10.40.0.0/16` (`10.40.<(pr_number % 64) * 4>.0/22`) partitioned into six `/25` subnets (`public`, `private_app`, `private_data`) via `cidrsubnet`.
- Composes `guarded-vpc` (`create_db_subnet_group = false`, free S3/DynamoDB Gateway Endpoints, zero paid toggles), `guarded-security-group` (private VPC-only ingress/egress), `guarded-ecr-repo` (`force_delete = true` for guaranteed clean teardown), and `guarded-ecs-fargate` (`desired_count = 0`, `enable_container_insights = false`, `enable_execute_command = false`, wiring `preview_role_permissions_boundary_arn` into `permissions_boundary_arn` on both execution and task IAM roles).
- Tags every resource via provider `default_tags` with `Project`, `Environment = "preview"`, `ManagedBy = "terraform"`, `Owner`, `PreviewPR = "pr-<N>"`, and `Ephemeral = "true"`.

## 3. Automated Lifecycle & Janitor Workflows

| Workflow | Trigger | Safety & Cleanup Controls |
| :--- | :--- | :--- |
| `.github/workflows/preview-environment.yml` | `pull_request` (`labeled`, `unlabeled`, `synchronize`, `reopened`, `closed`) + `workflow_dispatch` (`deploy`/`destroy`) | Never uses `pull_request_target`; same-repo fork guard; `environment: preview` OIDC; per-PR concurrency `cancel-in-progress: false`; applies saved `$RUNNER_TEMP/*.tfplan` without `-auto-approve`; purges ephemeral plans on `always()`; checks S3 state key on `closed` PRs; deletes empty S3 state object after destroy; upserts sticky PR comment (`<!-- platform-guardrails-preview:pr-<N> -->`) |
| `.github/workflows/preview-janitor.yml` | Daily `schedule` (`13:30 UTC`) + `workflow_dispatch` (`max_age_hours`, `dry_run`) | `environment: preview` OIDC; lists `previews/pr-*/terraform.tfstate` in S3; classifies stale previews (`pr_not_found`, `pr_closed`, `label_removed`, `ttl_expired` > 72h) via `scripts/ci/preview_janitor.py`; tears down stale stacks via saved destroy plans; removes empty S3 state keys; updates PR comments; opens deduplicated `preview-janitor` Issue and fails closed on teardown errors |

### Required GitHub Actions Variable
- `PREVIEW_OIDC_ROLE_ARN` — ARN of `github-actions-preview-deployer` exported by `infra/envs/preview-bootstrap` (workflows safely skip until this variable is set).

## Security & Cost Invariants
1. **Strict blast-radius containment:** Runs exclusively inside the `Sandbox` OU `preview` member account with non-bypassable SCP cost ceilings.
2. **No privilege escalation (`ADR-0017`):** Deployer cannot touch `github-actions-preview-deployer`, `OrganizationAccountAccessRole`, or any IAM role outside `role/preview-pr-*`, and cannot create any `role/preview-pr-*` without attaching `aws_iam_policy.preview_role_boundary` or tamper with that boundary.
3. **No `-auto-approve` & zero plan artifact exposure:** Both workflows execute saved `$RUNNER_TEMP/*.tfplan` files and never upload artifacts.
4. **`$0.00/month` idle & active baseline:** `desired_count = 0` (capped at `2`), no NAT Gateway/Interface Endpoints/Flow Logs, plus automatic event-driven teardown and 72-hour janitor sweep.
