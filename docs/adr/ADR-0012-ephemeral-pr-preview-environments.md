# ADR-0012: Automated Ephemeral PR Preview Environments & Scheduled Orphan Janitor

- **Status:** Accepted
- **Date:** 2026-12-22
- **Deciders:** Steven Dunn

## Context
Our AWS Organizations landing zone (`ADR-0006`) provisioned a dedicated `preview` member account inside the `Sandbox` OU protected by two non-bypassable Service Control Policies (`RestrictAllowedRegions` and `SandboxCostAndScopeGuardrail`, which blocks NAT Gateways, RDS instances/clusters, EKS, Redshift, SageMaker, and EMR). Our `bootstrap` remote state architecture (`ADR-0010`) also supports `allow_state_write = true` for single-hop cross-account S3/KMS state prefixes.

To support automated, isolated pull-request preview environments safely on a public repository while maintaining strict **`$0.00/month`** idle cost and zero blast radius into `dev`, `staging`, `prod`, or `security`, we must solve four architectural challenges:

1. **Account Singleton vs. Ephemeral Resource Separation:** Account-level controls (`aws_s3_account_public_access_block`, `aws_ebs_encryption_by_default`, `aws_iam_account_password_policy`, IAM Access Analyzer, CloudTrail, GitHub OIDC provider, and the CI deployer IAM role) exist once per AWS account and must never be created or destroyed by individual pull requests.
2. **Privilege-Escalation Prevention for an Automated Deploy/Destroy Role:** Unlike the strictly read-only plan roles in `dev`, `staging`, and `prod`, an ephemeral preview deployer must create and destroy VPC, Security Group, ECR, ECS, CloudWatch Logs, and ECS task/execution IAM roles in the `preview` account. Without strict prefix scoping (`preview-pr-*`) and `iam:PassRole` service conditions, an automated deployer could escalate privileges or tamper with account baselines.
3. **Zero Cost Leakage & Guaranteed Cleanup:** Event-driven PR close triggers can occasionally miss edge cases (e.g., transient API errors, label removal races, or long-lived stale draft PRs). A second line of defense is required so ephemeral stacks never leak indefinitely.
4. **Fork PR Isolation:** Untrusted fork pull requests on a public repository must never mint OIDC credentials or trigger `terraform apply` / `terraform destroy`.

## Decision
Implement a two-layer `preview` account architecture paired with an opt-in PR lifecycle workflow and a daily scheduled orphan janitor:

### 1. Account Singleton Bootstrap (`infra/envs/preview-bootstrap/`)
Provisioned once by a human operator via `OrganizationAccountAccessRole` into the `preview` member account (remote state key `preview-bootstrap/terraform.tfstate`, protected by `allowed_account_ids`):
- Wires `aws-security-baseline` + SSE-S3 `access_logs` bucket (`$0.00/mo`: account S3 Block Public Access, default EBS encryption, IAM password policy, IAM Access Analyzer, multi-region CloudTrail; all paid toggles `false`).
- Wires `github-oidc-role` creating the `preview` account's GitHub OIDC provider and `github-actions-preview-deployer` IAM role strictly restricted to **GitHub Environment `preview` only** (`allowed_environments = ["preview"]`, `allowed_branches = []`, `allow_pull_requests = false`).
- Attaches a least-privilege, prefix-scoped inline IAM policy granting:
  - **S3 Remote State (`previews/*` only):** `s3:ListBucket` (`StringLike` `s3:prefix = ["previews/*"]`), `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` strictly on `<tfstate_bucket>/previews/*`, plus `kms:Decrypt`/`DescribeKey`/`GenerateDataKey*` on the shared state CMK conditioned on `kms:ViaService = s3.<region>.amazonaws.com` and `kms:EncryptionContext:aws:s3:arn`. Zero access to `bootstrap/*`, `org/*`, `security/*`, `dev/*`, `staging/*`, `prod/*`, or `preview-bootstrap/*`.
  - **Prefix-Scoped Ephemeral Workloads (`preview-pr-*` only):**
    - ECR lifecycle strictly on `repository/preview-pr-*`.
    - ECS cluster/service/task-definition lifecycle strictly on `cluster/preview-pr-*`, `service/preview-pr-*/*`, `task-definition/preview-pr-*:*` (plus AWS-required unrestrictable `ecs:DescribeTaskDefinition`, `ecs:RegisterTaskDefinition`, `ecs:ListClusters`).
    - CloudWatch Logs strictly on `log-group:/ecs/preview-pr-*`.
    - IAM role CRUD strictly on `arn:<partition>:iam::<account_id>:role/preview-pr-*` with `iam:PassRole` conditioned on `iam:PassedToService = ecs-tasks.amazonaws.com` (preventing modification of `github-actions-preview-deployer`, `OrganizationAccountAccessRole`, or any non-preview role).
    - EC2 VPC/subnet/IGW/route-table/gateway-endpoint/security-group CRUD inside the isolated `preview` sandbox account (where `ec2:CreateNatGateway` is non-bypassably denied by `SandboxCostAndScopeGuardrail` SCP).
- Reuses `infra/envs/bootstrap`'s existing `workload_state_principals` variable (`state_key = "previews/*"`, `allow_state_write = true`) with **zero changes** to `bootstrap` Terraform code.

### 2. Per-PR Ephemeral Terraform Stack (`infra/envs/preview/`)
Parameterized by `pr_number` (`1..99999`), storing isolated state per PR via partial backend key `-backend-config="key=previews/pr-${PR_NUMBER}/terraform.tfstate"`:
- Derives a deterministic, non-overlapping `/22` VPC CIDR inside `10.40.0.0/16` (`10.40.<(pr_number % 64) * 4>.0/22`) and six `/25` subnets (`public`, `private_app`, `private_data`) via `cidrsubnet`, keeping concurrent PR previews isolated from each other and from `dev`/`staging`/`prod`.
- Sets `name_prefix = "preview-pr-${var.pr_number}"` and tags every resource via provider `default_tags` with `Project`, `Environment = "preview"`, `ManagedBy = "terraform"`, `Owner`, `PreviewPR = "pr-${var.pr_number}"`, and `Ephemeral = "true"`.
- Composes four guarded modules directly at **`$0.00/month`** idle cost:
  - `guarded-vpc` (`create_db_subnet_group = false`, free S3/DynamoDB Gateway Endpoints, `enable_nat_gateway = false`, `interface_endpoints = []`, `enable_flow_logs = false`).
  - `guarded-security-group` (`allow_public_web_ingress = false`, private VPC-only ingress/egress).
  - `guarded-ecr-repo` (**`force_delete = true`** so `terraform destroy` never hangs on pushed test images).
  - `guarded-ecs-fargate` (`desired_count = 0`, `enable_container_insights = false`, `log_retention_days = 7`, `enable_execute_command = false`).

### 3. Opt-In PR Preview Lifecycle Workflow (`.github/workflows/preview-environment.yml`)
- **Triggers:** `pull_request` (`types: [labeled, unlabeled, synchronize, reopened, closed]`, strictly never `pull_request_target`) plus `workflow_dispatch` (`action`: `deploy`/`destroy`, `pr_number`).
- **Safety Boundaries:**
  - Enforces same-repo fork guard `github.event_name == 'workflow_dispatch' || github.event.pull_request.head.repo.full_name == github.repository`.
  - Binds both `deploy` and `destroy` jobs to `environment: preview`.
  - Uses per-PR lock-safe concurrency (`group: preview-pr-<N>`, `cancel-in-progress: false`).
  - Permissions strictly `id-token: write`, `contents: read`, `pull-requests: write`.
  - Never uses `-auto-approve` — saves an explicit plan (`-out=$RUNNER_TEMP/preview.tfplan` or `-destroy -out=$RUNNER_TEMP/destroy.tfplan`), applies that exact plan file (`terraform apply -input=false <plan>`), purges ephemeral plan files on `always()`, and never uploads plan artifacts.
- **Deploy Path:** Triggered only when a same-repo PR carries the `preview` label (opt-in) or via `workflow_dispatch` (`deploy`). Applies `infra/envs/preview`, extracts Terraform outputs, and upserts a single sticky PR comment (`<!-- platform-guardrails-preview:pr-<N> -->`) formatted by `scripts/ci/render_preview_comment.py`.
- **Guaranteed Auto-Destroy Path:** Triggered when the `preview` label is removed (`unlabeled`), when any same-repo PR is `closed` (checking `aws s3api head-object` for `previews/pr-<N>/terraform.tfstate` so un-previewed PRs exit `0` cleanly in seconds while any deployed preview is guaranteed to tear down), or via `workflow_dispatch` (`destroy`). Destroys all AWS resources, deletes the empty state object `previews/pr-<N>/terraform.tfstate` from S3, and updates the sticky PR comment to `Destroyed`.

### 4. Scheduled Orphan Janitor (`.github/workflows/preview-janitor.yml`)
- Runs daily (`cron: "30 13 * * *"`) and via `workflow_dispatch` (`max_age_hours` default `72`, `dry_run` default `false`) under `environment: preview` with concurrency `cancel-in-progress: false`.
- Lists all `previews/pr-*/terraform.tfstate` keys in `$TF_STATE_BUCKET` and delegates staleness decisions to a deterministic, unit-tested Python planner (`scripts/ci/preview_janitor.py`).
- Marks a preview stale if its PR is `closed`/`merged`, no longer has the `preview` label, or has exceeded `max_age_hours` (72-hour TTL).
- Destroys stale stacks via Terraform (`plan -destroy` -> `apply <plan>`), deletes their empty S3 state objects, updates the PR's sticky comment (`Destroyed by scheduled janitor`), and opens/updates a deduplicated `preview-janitor` GitHub Issue (failing closed) if any teardown fails.

## Consequences
- **Positive:**
  - Reviewers can spin up an isolated, production-hardened AWS preview environment on any same-repo PR by adding the `preview` label, and tear it down automatically by removing the label or merging/closing the PR.
  - Zero blast radius into `dev`, `staging`, `prod`, `security`, or `preview-bootstrap` thanks to AWS Organizations account isolation, `SandboxCostAndScopeGuardrail` SCP, `previews/*` S3 prefix scoping, and `preview-pr-*` IAM prefix scoping.
  - `$0.00/month` idle and active preview baseline cost, backed by a 72-hour daily TTL janitor.
- **Negative:**
  - AWS default VPC quota in `us-east-1` is 5 VPCs per region (4 custom VPCs alongside the default VPC), capping concurrent active PR previews to 4 unless the default VPC is removed or quota increased (more than sufficient for this repository).
  - Requires a one-time human `terraform apply` on `infra/envs/bootstrap` (adding `preview` to `workload_state_principals`) and `infra/envs/preview-bootstrap`, plus setting `PREVIEW_OIDC_ROLE_ARN` in GitHub Actions variables.
- **Alternatives Rejected:**
  - *Sharing one VPC across all PR previews:* Reduces isolation and requires cross-stack remote state coupling between `preview-bootstrap` and `preview`; per-PR `/22` VPCs prove complete ephemeral lifecycle isolation.
  - *Reusing `workload-foundation` per PR:* Fails on second concurrent PR because `aws-security-baseline` and `github-oidc-role` manage account singletons (`aws_s3_account_public_access_block`, CloudTrail, OIDC provider).
  - *Using `terraform workspace` instead of explicit `-backend-config="key=..."`:* Explicit per-PR state keys under `previews/pr-<N>/terraform.tfstate` align cleanly with our S3 bucket prefix policies and janitor object listing.
