# Architecture Decision Records

| ID | Status | Title | Date | 
| :--- | :--- | :--- | :--- |
| [ADR-0001](ADR-0001-harness.md) | Accepted | Shared Spec-Driven Agent Harness & Fail-Closed Gates | 2026-12-11 |
| [ADR-0002](ADR-0002-immutable-oidc-subjects.md) | Accepted | Support Immutable GitHub OIDC Subject Claims | 2026-12-17 |
| [ADR-0003](ADR-0003-guarded-s3-bucket.md) | Accepted | Opinionated Guarded S3 Bucket Module Design | 2026-12-17 |
| [ADR-0004](ADR-0004-remote-terraform-state.md) | Accepted | Remote Terraform State Backend with Native S3 Locking | 2026-12-17 |
| [ADR-0005](ADR-0005-ci-terraform-plan-workflow.md) | Accepted | OIDC-Authenticated Read-Only CI `terraform plan` Workflow | 2026-12-17 |
| [ADR-0006](ADR-0006-aws-organizations-landing-zone.md) | Accepted | Multi-Account AWS Organizations Topology, SCP Guardrails & Consolidated Budget | 2026-12-21 |
| [ADR-0007](ADR-0007-aws-security-baseline.md) | Accepted | Reusable `guarded-kms-key`, `aws-security-baseline`, and `security` Account Stack | 2026-12-21 |
| [ADR-0008](ADR-0008-guarded-vpc-and-security-group.md) | Accepted | Guarded 3-Tier VPC (`guarded-vpc`) & Fail-Closed Security Group (`guarded-security-group`) Modules | 2026-12-21 |
| [ADR-0009](ADR-0009-guarded-ecs-ecr-and-oidc-environments.md) | Accepted | Guarded Container Registry (`guarded-ecr-repo`), Hardened Fargate Runtime (`guarded-ecs-fargate`), and OIDC Environment Claims | 2026-12-21 |
| [ADR-0010](ADR-0010-multi-account-workload-foundations.md) | Accepted | Isolated Multi-Account Workload Foundations (`dev`, `staging`, `prod`) & Shared-CMK Cross-Account State Access | 2026-12-21 |
| [ADR-0011](ADR-0011-ci-compliance-finops-and-drift.md) | Accepted | Continuous Compliance (`tflint`, Checkov), FinOps Cost Deltas (Infracost) & Scheduled Drift Detection | 2026-12-22 |
| [ADR-0012](ADR-0012-ephemeral-pr-preview-environments.md) | Accepted | Automated Ephemeral PR Preview Environments & Scheduled Orphan Janitor | 2026-12-22 |
| [ADR-0013](ADR-0013-terraform-plan-auditor-skill.md) | Accepted | Deterministic `terraform-plan-auditor` AI Skill & PR Plan Risk Gate | 2026-12-22 |
| [ADR-0014](ADR-0014-guarded-aurora-alb-codedeploy.md) | Accepted | Guarded Aurora Serverless v2 PostgreSQL, Weighted ALB & CodeDeploy ECS Canary Modules | 2026-12-22 |
| [ADR-0015](ADR-0015-app-scoped-deploy-oidc-role.md) | Accepted | Dedicated App-Scoped GitHub Actions Deploy OIDC Role | 2026-12-22 |
| [ADR-0016](ADR-0016-ci-workflow-supply-chain-hygiene.md) | Accepted | CI Workflow Supply-Chain Hardening, Hygiene, and Opt-Out of Generic Starter `terraform.yml` | 2026-12-30 |
| [ADR-0017](ADR-0017-preview-iam-permissions-boundary.md) | Accepted | Mandatory IAM Permissions Boundary for Ephemeral PR Preview Roles | 2026-12-30 |
