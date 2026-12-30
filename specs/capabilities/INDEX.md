# Living Capability Baselines Index

> Index of all active capability baselines under `specs/capabilities/` (updated in Phase 4 of every vertical slice). See also [`docs/ARCHITECTURE.md`](../../docs/ARCHITECTURE.md) and [`docs/SECURITY_CONTROLS.md`](../../docs/SECURITY_CONTROLS.md).

| Capability | Summary |
| :--- | :--- |
| [app-deploy-oidc-role](app-deploy-oidc-role.md) | App-Scoped GitHub Actions Deploy OIDC Role |
| [aws-organizations-landing-zone](aws-organizations-landing-zone.md) | AWS Organizations Topology, SCP Guardrails & Consolidated Budget |
| [aws-security-baseline](aws-security-baseline.md) | Guarded KMS Key, AWS Security Baseline & `security` Account Stack |
| [ci-compliance-finops-and-drift](ci-compliance-finops-and-drift.md) | Continuous Compliance (`tflint`, Checkov), FinOps (Infracost) & Scheduled Drift Detection |
| [ci-terraform-plan-workflow](ci-terraform-plan-workflow.md) | OIDC-Authenticated CI `terraform plan` Workflow (`dev`) |
| [ci-workflow-hygiene](ci-workflow-hygiene.md) | CI Workflow Supply-Chain Hardening & Hygiene (ADR-0016) |
| [ephemeral-pr-preview-environments](ephemeral-pr-preview-environments.md) | Automated Ephemeral PR Preview Environments & Scheduled Janitor |
| [github-oidc-role](github-oidc-role.md) | GitHub Actions AWS OIDC Federation (`github-oidc-role`) |
| [guarded-aurora-alb-codedeploy](guarded-aurora-alb-codedeploy.md) | Guarded Aurora Serverless v2, Weighted ALB & CodeDeploy ECS |
| [guarded-ecs-ecr-and-oidc-environments](guarded-ecs-ecr-and-oidc-environments.md) | Guarded ECR (`guarded-ecr-repo`), Hardened Fargate (`guarded-ecs-fargate`), & OIDC Environment Claims |
| [guarded-s3-bucket](guarded-s3-bucket.md) | Guarded S3 Bucket (`guarded-s3-bucket`) |
| [guarded-vpc-and-security-group](guarded-vpc-and-security-group.md) | Guarded 3-Tier VPC (`guarded-vpc`) & Fail-Closed Security Group (`guarded-security-group`) |
| [mise-toolchain-devex](mise-toolchain-devex.md) | `mise.toml` Toolchain Lockstep & DevEx Tasks |
| [multi-account-workload-foundations](multi-account-workload-foundations.md) | Multi-Account Workload Foundations (`dev`, `staging`, `prod`) & Shared-CMK State Access |
| [remote-terraform-state](remote-terraform-state.md) | Remote Terraform State Backend (`infra/envs/bootstrap` & S3 Locking) |
| [terraform-plan-auditor](terraform-plan-auditor.md) | Deterministic `terraform-plan-auditor` AI Skill & PR Plan Risk Gate |
