# platform-guardrails-aws

Production-hardened, multi-account AWS platform foundation and Terraform guardrails repository—combining an AWS Organizations Landing Zone, CIS AWS Foundations Benchmark v3.0 security baselines, zero-static-key GitHub Actions OIDC federation, FinOps cost controls, continuous compliance (`tflint`, Checkov, Infracost), and automated multi-account drift detection.

Built on a spec-driven agent engineering contract (`AGENTS.md`, `docs/adr/`, `specs/`) synced with `agent-harness@v0.1.2` and enforced by fail-closed deterministic verification gates.

## Multi-Account Architecture

```text
AWS Organizations (Management Account)
├── infra/envs/bootstrap   → Remote Terraform state S3 bucket (native .tflock) + 1 shared CMK ($1/mo)
├── infra/envs/org         → OUs, 5 member accounts, 4 non-bypassable Deny SCPs, $5/mo consolidated budget
│
├── Security OU
│   └── infra/envs/security  → Centralized CIS security baseline + SSE-S3 server access logging
│
├── Workloads OU
│   ├── NonProd OU
│   │   ├── infra/envs/dev     (10.10.0.0/16) → Isolated workload foundation + dev OIDC plan/drift role
│   │   └── infra/envs/staging (10.20.0.0/16) → Isolated workload foundation + staging OIDC drift role
│   └── Prod OU
│       └── infra/envs/prod    (10.30.0.0/16) → Isolated workload foundation + environment-only prod OIDC role
│
└── Sandbox OU
    ├── infra/envs/preview-bootstrap → Preview account singletons + environment-only preview OIDC deployer role
    └── infra/envs/preview (10.40/16)→ Opt-in per-PR ephemeral /22 stacks (previews/pr-<N>/terraform.tfstate)
```

All permanent foundations (`bootstrap`, `org`, `security`, `dev`, `staging`, `prod`) and ephemeral preview layers (`preview-bootstrap`, `preview`) are isolated behind non-overlapping VPC CIDRs, `allowed_account_ids` provider safety locks, and single-hop cross-account S3/KMS remote state grants (`ADR-0010`, `ADR-0012`).

## Reusable Guarded Terraform Modules (`infra/modules/`)

| Module | Guardrails & Key Controls | Reference |
| :--- | :--- | :--- |
| [`github-oidc-role`](infra/modules/github-oidc-role/) | Short-lived GitHub Actions OIDC federation pinned to immutable repository/org IDs, branch/environment/PR claims, zero static IAM keys | [ADR-0002](docs/adr/ADR-0002-immutable-oidc-subjects.md), [ADR-0009](docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md) |
| [`guarded-s3-bucket`](infra/modules/guarded-s3-bucket/) | Block Public Access (`all = true`), `BucketOwnerEnforced`, TLS-only policy, versioning, SSE-KMS (`aws:kms` + Bucket Keys), noncurrent lifecycle expiry, fail-safe `force_destroy = false` | [ADR-0003](docs/adr/ADR-0003-guarded-s3-bucket.md) |
| [`org-scp-guardrails`](infra/modules/org-scp-guardrails/) | Four `Deny`-only SCPs: prevent leaving org & root usage, restrict AWS regions, protect CloudTrail/EBS/S3/Access Analyzer baselines, enforce sandbox cost ceiling | [ADR-0006](docs/adr/ADR-0006-aws-organizations-landing-zone.md) |
| [`guarded-kms-key`](infra/modules/guarded-kms-key/) | Symmetric CMK with mandatory automatic rotation (`enable_key_rotation = true`), 7–30 day deletion window, explicit least-privilege key policy & optional extra policy merge | [ADR-0007](docs/adr/ADR-0007-aws-security-baseline.md), [ADR-0010](docs/adr/ADR-0010-multi-account-workload-foundations.md) |
| [`aws-security-baseline`](infra/modules/aws-security-baseline/) | Multi-region CloudTrail to encrypted S3, account S3 Block Public Access, default EBS encryption, strong IAM password policy, IAM Access Analyzer, plus opt-in GuardDuty/Security Hub/Config/CW Logs toggles (`false` by default) | [ADR-0007](docs/adr/ADR-0007-aws-security-baseline.md) |
| [`guarded-vpc`](infra/modules/guarded-vpc/) | 3-tier subnets (`public`, `private_app`, `private_data`), `map_public_ip_on_launch = false`, CIS 5.4 empty default security group, free S3/DynamoDB Gateway Endpoints & DB subnet group, opt-in NAT/Interface Endpoints/Flow Logs (`false` by default) | [ADR-0008](docs/adr/ADR-0008-guarded-vpc-and-security-group.md) |
| [`guarded-security-group`](infra/modules/guarded-security-group/) | Standalone ingress/egress rules, SG-to-SG & prefix-list support, fail-closed public CIDR validation blocking `0.0.0.0/0` and `::/0` on management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`) | [ADR-0008](docs/adr/ADR-0008-guarded-vpc-and-security-group.md) |
| [`guarded-ecr-repo`](infra/modules/guarded-ecr-repo/) | Hardcoded `IMMUTABLE` image tags, `scan_on_push = true`, AES256 (`$0/mo`) default + opt-in KMS CMK, bounded lifecycle retention, optional org/principal pull policy | [ADR-0009](docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md) |
| [`guarded-ecs-fargate`](infra/modules/guarded-ecs-fargate/) | Fargate-only cluster (`desired_count = 0` & Container Insights `false` idle defaults), non-root `65532:65532` (rejects `root`/`0`), `readonlyRootFilesystem = true`, `privileged = false`, dropped `ALL` caps (`add = []`), private-only ENIs, separated execution/task IAM roles with confused-deputy conditions, `ECS`/`CODE_DEPLOY` support | [ADR-0009](docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md) |
| [`workload-foundation`](infra/modules/workload-foundation/) | Composable 6-layer account foundation wiring `aws-security-baseline`, `guarded-vpc`, `guarded-security-group`, `guarded-ecr-repo`, `guarded-ecs-fargate`, and `github-oidc-role` with a metadata-only read-only CI plan IAM policy | [ADR-0010](docs/adr/ADR-0010-multi-account-workload-foundations.md) |
| [`guarded-aurora-postgres`](infra/modules/guarded-aurora-postgres/) | Aurora PostgreSQL Serverless v2 (`min = 0 ACU` auto-pause), mandatory `storage_encrypted = true`, AWS Secrets Manager managed master password, `rds.force_ssl = 1`, `publicly_accessible = false`, IAM DB auth, `>= 7` day backups | [ADR-0014](docs/adr/ADR-0014-guarded-aurora-alb-codedeploy.md) |
| [`guarded-alb`](infra/modules/guarded-alb/) | Application Load Balancer with `drop_invalid_header_fields = true`, blue/green IP target groups (`/healthz`), TLS 1.3 HTTPS + port-80 redirect when ACM cert supplied, and 5xx / p99 latency CloudWatch Alarms | [ADR-0014](docs/adr/ADR-0014-guarded-aurora-alb-codedeploy.md) |
| [`guarded-codedeploy-ecs`](infra/modules/guarded-codedeploy-ecs/) | ECS Blue/Green CodeDeploy (`CodeDeployDefault.ECSCanary10Percent5Minutes` default), confused-deputy IAM service role, mandatory `auto_rollback_configuration` on alarm/failure/request, and 5-minute blue task termination | [ADR-0014](docs/adr/ADR-0014-guarded-aurora-alb-codedeploy.md) |
| [`app-deploy-oidc-role`](infra/modules/app-deploy-oidc-role/) | Dedicated app-scoped GitHub Actions deploy OIDC role pinned to immutable `org_id`/`repo_id`, `allow_pull_requests = false`, environment-only in `prod`, least-privilege ECR/ECS/CodeDeploy/ALB/Aurora/state boundaries | [ADR-0015](docs/adr/ADR-0015-app-scoped-deploy-oidc-role.md) |

See [`docs/SECURITY_CONTROLS.md`](docs/SECURITY_CONTROLS.md) for the complete mapping to **CIS AWS Foundations Benchmark v3.0** controls and Checkov checks.

## CI/CD, Compliance, FinOps & Drift Automation (`.github/workflows/`)

| Workflow | Trigger | What It Enforces |
| :--- | :--- | :--- |
| [`verify.yml`](.github/workflows/verify.yml) | Push (`main`), all PRs, manual | Runs `python3 scripts/verify.py`: hardcoded-secret scan, JSON hook validation, ADR index check, `pytest` (including 93 native offline `terraform test` assertions), `terraform fmt`/`init`/`validate` across all 8 root stacks, `tflint --init && tflint --recursive` (`.tflint.hcl` Terraform `recommended` + pinned `aws` `v0.50.0`), and Checkov policy checks |
| [`terraform-plan-dev.yml`](.github/workflows/terraform-plan-dev.yml) | Same-repo PRs touching `dev`/modules/CI/auditor, manual | OIDC-authenticated read-only `terraform plan` against live `dev` state + Checkov JSON summary + live Infracost monthly cost estimate/delta + deterministic **Plan Risk Audit** (`skills/terraform-plan-auditor/scripts/audit_plan.py`), upserting a single 4-gate sticky PR comment (`scripts/ci/render_pr_summary.py`) and failing closed on `CRITICAL` plan risks |
| [`drift-detection.yml`](.github/workflows/drift-detection.yml) | Daily cron (`13:00 UTC`), manual | Dynamic `discover` → `drift` matrix running live read-only `terraform plan -detailed-exitcode` in parallel across `dev`, `staging`, and `prod` via environment-scoped OIDC roles; opens/updates one deduplicated `drift`-labeled GitHub Issue per environment (`scripts/ci/render_drift_report.py`) and auto-closes it when drift clears |
| [`preview-environment.yml`](.github/workflows/preview-environment.yml) | Same-repo PR `preview` label / unlabel / close, manual | Opt-in isolated PR preview deploy & guaranteed auto-destroy in the `preview` Sandbox OU account via `environment: preview` OIDC and saved plan files (no `-auto-approve`), upserting a sticky PR status comment (`scripts/ci/render_preview_comment.py`) and deleting empty S3 state keys on teardown |
| [`preview-janitor.yml`](.github/workflows/preview-janitor.yml) | Daily cron (`13:30 UTC`), manual (`dry_run` supported) | Scans `previews/pr-*/terraform.tfstate` in S3 via `scripts/ci/preview_janitor.py`, destroys closed, unlabeled, or >72h TTL-expired preview stacks, updates PR comments, and opens a deduplicated Issue if any teardown fails |
| [`oidc-e2e-test.yml`](.github/workflows/oidc-e2e-test.yml) | Manual (`workflow_dispatch`) | Verifies live GitHub OIDC JWT exchange with AWS STS (`aws sts get-caller-identity`) |

## AI-Assisted Engineering Skills (`skills/`)

- [`skills/terraform-guardrails/SKILL.md`](skills/terraform-guardrails/SKILL.md) — Progressive-disclosure workflow enforcing OIDC-only auth, least-privilege IAM, tagging, module layout, and Checkov discipline.
- [`skills/terraform-plan-auditor/SKILL.md`](skills/terraform-plan-auditor/SKILL.md) + [`audit_plan.py`](skills/terraform-plan-auditor/scripts/audit_plan.py) — Deterministic analyzer inspecting `terraform show -json <tfplan>` across rules `TPA-001`–`TPA-010` (destructive replacements, public SG CIDRs, IAM wildcards & trust policies, static keys, S3/KMS/CloudTrail/EBS regressions, and idle cost-shock resources).

## Cost Guardrails

- **Live Monthly Baseline:** **`$1.00/month`** total approved recurring spend (one shared `guarded-kms-key` CMK in `infra/envs/bootstrap` enabling single-hop cross-account S3 state encryption).
- **Idle Workload Cost:** **`$0.00/month`** across `dev`, `staging`, `prod`, `security`, and `preview` (including active idle PR previews at `desired_count = 0`).
- **Paid Service Toggles:** NAT Gateways, Interface VPC Endpoints, VPC Flow Logs, GuardDuty, Security Hub, AWS Config, CloudWatch Logs CloudTrail streaming, ECS Container Insights, and running Fargate tasks (`desired_count = 0`) all default off/`0` and are verified both enabled and disabled via offline `terraform test`.
- **Billing Guardrail:** `$5.00/month` consolidated AWS Budget (`aws_budgets_budget`) in `infra/envs/org`, a non-bypassable `SandboxCostAndScopeGuardrail` SCP on the `Sandbox` OU, and a daily 72-hour preview TTL janitor.

## Repository Structure

```text
.
├── AGENTS.md                        # Root engineering contract (symlinked to CLAUDE.md & GEMINI.md)
├── .tflint.hcl                      # Terraform recommended + pinned AWS v0.50.0 static lint rules
├── .gemini/hooks.json               # Pre/post-tool safety hooks (blocks destructive apply/destroy & static IAM keys)
├── .claude/settings.json            # Mirror permissions & hooks for Claude Code
├── .github/workflows/               # verify, terraform-plan-dev, drift-detection, preview-environment, preview-janitor, oidc-e2e-test
├── docs/
│   ├── ARCHITECTURE.md              # Living system architecture map (boundaries, accounts, CI/CD flows)
│   ├── SECURITY_CONTROLS.md         # CIS AWS Foundations Benchmark v3.0 controls matrix
│   └── adr/                         # Append-only Architecture Decision Records (see docs/adr/INDEX.md)
├── infra/
│   ├── envs/                        # 8 root stacks: bootstrap, org, security, dev, staging, prod, preview-bootstrap, preview
│   └── modules/                     # Reusable guarded Terraform modules + offline *.tftest.hcl suites (auto-discovered by verify.py)
├── scripts/
│   ├── verify.py                    # Single-command fail-closed deterministic verification gate (`--doctor`, `--scope`)
│   └── ci/                          # Deterministic renderers & janitor planner for PR comments, drift & previews
├── skills/                          # Progressive-disclosure AI skills (terraform-guardrails, terraform-plan-auditor)
├── specs/
│   ├── capabilities/                # Living system baselines (indexed in specs/capabilities/INDEX.md)
│   └── changes/                     # Active change plans; completed plans archived in specs/changes/archive/
└── tests/                           # Unit contract tests + decoupled higher-scope suites (`tests/integration/`)
```

## Local Verification & Workflow

1. Check workstation readiness with `mise run doctor` (or `python3 scripts/verify.py --doctor`) and enable local Git hooks with `mise run setup-hooks`.
2. Scaffold a change plan in `specs/changes/<slug>.md` (`mise run new-slice -- <slug>`) and register architectural decisions in `docs/adr/INDEX.md` before implementation. Completed plans are archived to `specs/changes/archive/<slug>.md` in Phase 4.
3. Run the fail-closed verification gate locally before committing:

```bash
python3 scripts/verify.py
```

4. Open pull requests as drafts (`gh pr create --draft`) so `Deterministic Verification Gate`, `PR Governance`, and `Terraform Plan (dev)` (4-gate sticky Plan + Checkov + Infracost + Plan Risk Audit summary) run before review. Add the `preview` label on any same-repo PR to spin up an isolated ephemeral preview environment in the `preview` account; remove the label or close/merge the PR to destroy it automatically.

## Consuming This Foundation from Downstream Repositories

- **Platform Outputs:** Consume `infra/envs/{dev,staging,prod}` outputs (`vpc_id`, `private_app_subnet_ids`, `app_security_group_id`, `ecr_repository_url`, `ecs_cluster_name`, `ecs_service_name`) via GitHub Actions variables or read-only `terraform_remote_state`, paired with a dedicated repository-scoped `github-oidc-role`.
- **Reusable Modules:** Pin any guarded module under `infra/modules/` by Git release tag (e.g., `?ref=v1.0.0`).