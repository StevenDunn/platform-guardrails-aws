# Capability Baseline: Multi-Account Workload Foundations (`dev`, `staging`, `prod`) & Shared-CMK State Access

- **Status:** Active (merged on `main`; `$1.00/month` shared state CMK in `bootstrap` + `$0.00/month` idle across all 3 workload accounts)
- **Related ADRs:** [ADR-0004](../../docs/adr/ADR-0004-remote-terraform-state.md), [ADR-0005](../../docs/adr/ADR-0005-ci-terraform-plan-workflow.md), [ADR-0006](../../docs/adr/ADR-0006-aws-organizations-landing-zone.md), [ADR-0007](../../docs/adr/ADR-0007-aws-security-baseline.md), [ADR-0008](../../docs/adr/ADR-0008-guarded-vpc-and-security-group.md), [ADR-0009](../../docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md), [ADR-0010](../../docs/adr/ADR-0010-multi-account-workload-foundations.md)
- **Security Controls Matrix:** [docs/SECURITY_CONTROLS.md](../../docs/SECURITY_CONTROLS.md)
- **Implementation:**
  - Shared State CMK & Cross-Account Grants: `infra/envs/bootstrap/` (`variables.tf`, `main.tf`, `outputs.tf`, `terraform.tfvars.example`) & `infra/modules/guarded-kms-key/` (`additional_policy_json`)
  - Composable Foundation Module: `infra/modules/workload-foundation/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Isolated Member-Account Stacks: `infra/envs/dev/`, `infra/envs/staging/`, `infra/envs/prod/`
  - Read-Only CI Plan Workflow: `.github/workflows/terraform-plan-dev.yml`

## Purpose
Provide isolated, production-hardened AWS workload foundations across separate AWS Organizations member accounts (`dev`, `staging`, `prod`) with single-hop cross-account remote state access, non-overlapping VPC CIDRs, environment-scoped GitHub Actions OIDC roles, and `$0.00/month` idle cost across all workload accounts.

## Shared State CMK & Single-Hop Cross-Account Access (`infra/envs/bootstrap/`)
- Provisions a single customer-managed, auto-rotated KMS key (`module.tfstate_kms_key` via `guarded-kms-key`, `$1.00/month` flat) encrypting `module.tfstate_bucket` with S3 Bucket Keys enabled (`bucket_key_enabled = true`).
- Accepts `workload_state_principals` (`map(object({ account_id, oidc_role_name, state_key, allow_state_write }))`), rejecting any `state_key` targeting `bootstrap/`, `org/`, or `security/`.
- Uses AWS's resilient `account root + ArnEquals(aws:PrincipalArn)` pattern on both:
  - **S3 Bucket Policy:** Per-prefix `s3:ListBucket` (`s3:prefix`), `s3:GetObject` on `<state_key>` & `.tflock`, and `s3:PutObject`/`s3:DeleteObject` strictly on `.tflock` unless `allow_state_write = true`.
  - **KMS Key Policy:** `kms:Decrypt`, `kms:DescribeKey`, and `kms:GenerateDataKey*` conditioned on `aws:PrincipalArn`, `kms:ViaService = s3.<region>.amazonaws.com`, and `kms:EncryptionContext:aws:s3:arn = arn:aws:s3:::<state-bucket>`.

## Composable Foundation Module (`infra/modules/workload-foundation/`)
Wires six guardrail layers consistently across every workload account:
1. **`aws-security-baseline` + SSE-S3 `access_logs` bucket:** Account S3 Block Public Access, EBS default encryption, CIS IAM password policy, `ACCOUNT` IAM Access Analyzer, and multi-region CloudTrail (`$0/mo` 1st management trail per account; all 5 paid security add-ons defaulted `false`).
2. **`guarded-vpc`:** 3-tier multi-AZ subnets (`public`, `private_app`, `private_data`), CIS 5.4 locked default SG, free S3/DynamoDB Gateway Endpoints, free `aws_db_subnet_group`, and all paid toggles (`enable_nat_gateway`, `interface_endpoints`, `enable_flow_logs`) defaulted `false`/`[]`.
3. **`guarded-security-group`:** Fail-closed private application SG (`allow_public_web_ingress = false`) allowing internal VPC CIDR traffic on `container_port` and explicit VPC HTTPS egress only.
4. **`guarded-ecr-repo`:** Immutable tags, scan-on-push, AES256 (`$0/mo`), bounded lifecycle policy, `force_delete = false` default.
5. **`guarded-ecs-fargate`:** Hardened non-root (`65532:65532`), `readonlyRootFilesystem = true`, `privileged = false`, dropped `ALL` caps, private-only ENIs (`assign_public_ip = false`), `desired_count = 0` & `enable_container_insights = false` (`$0/mo` idle).
6. **`github-oidc-role` + `ci_plan_readonly`:** Per-account OIDC provider and read-only plan role with metadata-only refresh permissions (zero workload `s3:GetObject`, lockfile-only `.tflock` writes, `kms:ViaService = s3`, and zero Checkov skips on `ci_plan_readonly`).

## Isolated Environment Matrix
| Environment | State Key | VPC CIDR | OIDC Claims | Idle Cost |
| :--- | :--- | :--- | :--- | :--- |
| `dev` | `dev/terraform.tfstate` | `10.10.0.0/16` | `environment:dev`, `ref:refs/heads/main`, `pull_request` | `$0.00/mo` |
| `staging` | `staging/terraform.tfstate` | `10.20.0.0/16` | `environment:staging`, `ref:refs/heads/main` | `$0.00/mo` |
| `prod` | `prod/terraform.tfstate` | `10.30.0.0/16` | `environment:prod` only | `$0.00/mo` |

Every root environment stack pins Terraform `~> 1.10`, AWS provider `~> 5.0`, native S3 lockfiles (`use_lockfile = true`), dual-mode `assume_role` (local admin via `OrganizationAccountAccessRole`, direct OIDC in CI), `allowed_account_ids` safety locks, and 20 standardized foundation outputs.
