# System Architecture — `platform-guardrails-aws`

> Living architecture map for `platform-guardrails-aws` (updated in Phase 4 whenever system boundaries, AWS account topology, Terraform roots/modules, or CI/CD flows change).

## 1. High-Level System Boundaries

`platform-guardrails-aws` delivers an opinionated, multi-account AWS Landing Zone and guarded Terraform module library governed by `agent-harness` (`v0.12.0`).

```mermaid
flowchart LR
  subgraph GitHub["GitHub Control Plane"]
    PR["Pull Requests"]
    GHA["GitHub Actions\n(OIDC Federation)"]
  end

  subgraph AWSOrg["AWS Organizations Landing Zone"]
    Mgmt["Management / Org\n(infra/envs/org)"]
    Boot["Bootstrap / State\n(infra/envs/bootstrap)"]
    Sec["Security Account\n(infra/envs/security)"]
    subgraph Workloads["Isolated Workload Accounts"]
      Dev["dev\n(infra/envs/dev)"]
      Stg["staging\n(infra/envs/staging)"]
      Prod["prod\n(infra/envs/prod)"]
      Prev["preview\n(infra/envs/preview\n+ preview-bootstrap)"]
    end
  end

  PR --> GHA
  GHA -->|"Short-lived OIDC tokens\n(no static IAM keys)"| Boot
  GHA -->|"Environment-scoped\nOIDC roles"| Workloads
  Mgmt -->|"SCPs & Budgets"| Workloads
  Mgmt -->|"SCPs & Budgets"| Sec
  Boot -->|"Encrypted S3 State\n(use_lockfile = true + CMK)"| Workloads
```

## 2. Terraform Root Environments (`infra/envs/`)

All eight Terraform roots use native S3 state locking (`use_lockfile = true`, no DynamoDB lock table) and commit cross-platform `.terraform.lock.hcl` files (`linux_amd64` + `darwin_arm64`).

| Environment Root | Purpose | Primary Guardrails |
| :--- | :--- | :--- |
| [`infra/envs/bootstrap`](../infra/envs/bootstrap) | Remote Terraform state S3 bucket, KMS CMK, and bootstrap OIDC roles | KMS encryption, versioning, TLS-only, public access block |
| [`infra/envs/org`](../infra/envs/org) | AWS Organizations OUs, accounts, SCPs, and consolidated budget alerts | `org-scp-guardrails` (region, IMDSv2, encryption, CloudTrail protection) |
| [`infra/envs/security`](../infra/envs/security) | Central security baseline account | CloudTrail, GuardDuty, AWS Config, Security Hub, KMS CMK |
| [`infra/envs/dev`](../infra/envs/dev) | Development workload foundation | Isolated account, read-only CI plan role, workload foundation |
| [`infra/envs/staging`](../infra/envs/staging) | Staging workload foundation | Isolated account, environment-scoped OIDC role |
| [`infra/envs/prod`](../infra/envs/prod) | Production workload foundation | Isolated account, environment-scoped OIDC role |
| [`infra/envs/preview-bootstrap`](../infra/envs/preview-bootstrap) | Dedicated bootstrap for ephemeral PR preview account | Scoped preview OIDC deployer role and state isolation |
| [`infra/envs/preview`](../infra/envs/preview) | Ephemeral per-PR preview stack | Automated PR label lifecycle + scheduled orphan janitor |

## 3. Reusable Guarded Modules (`infra/modules/`)

| Domain | Modules |
| :--- | :--- |
| **Identity & OIDC** | `github-oidc-role`, `app-deploy-oidc-role` |
| **Governance & Security** | `org-scp-guardrails`, `aws-security-baseline`, `guarded-kms-key`, `workload-foundation` |
| **Storage & Networking** | `guarded-s3-bucket`, `guarded-vpc`, `guarded-security-group` |
| **Containers & Delivery** | `guarded-ecr-repo`, `guarded-ecs-fargate`, `guarded-alb`, `guarded-aurora-postgres`, `guarded-codedeploy-ecs` |

## 4. CI/CD & Verification Pipelines

- **Deterministic Verification (`scripts/verify.py` + `.github/workflows/verify.yml`):** Enforces ADR index presence, secret scanning (`gitleaks` + built-in PEM/credential checks), `ruff`, `pytest`, Terraform `fmt`/`validate`/`test` auto-discovery, `.terraform.lock.hcl` presence, FinOps static checks, `tflint`, and `checkov`.
- **PR Governance (`scripts/check_pr_governance.py` + `.github/workflows/pr-governance.yml`):** Enforces `AGENTS.md` Rules 6–8 (4-phase gated PRs, Phase 1 motivation prose, Phase 2–4 gating PR references, and zero hardcoded personal identity).
- **Higher-Scope Tests (`.github/workflows/higher-scope-tests.yml`):** Runs decoupled integration/E2E/security suites (`--scope integration`) with `VERIFY_STRICT_TOOLS: "true"`.
- **Terraform Plan, FinOps & Plan Audit (`.github/workflows/terraform-plan-dev.yml`):** Runs OIDC-authenticated `terraform plan`, Checkov, optional Infracost cost delta, and deterministic `terraform-plan-auditor` risk analysis, posting a sticky PR summary.
- **Drift Detection & Preview Lifecycle (`.github/workflows/drift-detection.yml`, `preview-environment.yml`, `preview-janitor.yml`):** Daily detect-only drift checks across configured environments plus label-driven ephemeral PR preview provisioning and orphan cleanup.

## 5. Related Living Baselines
- [Engineering Contract](../AGENTS.md)
- [Architecture Decision Records](adr/INDEX.md)
- [Security Controls Register](SECURITY_CONTROLS.md)
- [Living Capability Baselines](../specs/capabilities/)
