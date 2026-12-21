# Change Plan: Isolated Multi-Account Workload Foundations (`dev`, `staging`, `prod`) (Phase 7a)

## Goal
Upgrade `infra/envs/bootstrap/` with a single shared `$1.00/month` customer-managed KMS key (`guarded-kms-key`) and cross-account per-prefix S3/KMS grants for single-hop remote state access, compose our reusable guardrail modules into `infra/modules/workload-foundation/`, migrate `infra/envs/dev/` out of the Management Account into the dedicated `dev` member account, and provision isolated `infra/envs/staging/` and `infra/envs/prod/` stacks into their dedicated AWS Organizations member accounts—keeping all workload accounts at **`$0.00/month` idle cost** per `ADR-0010`.

*(This PR delivers `ADR-0010` and this change plan only. Module/environment `.tf` files, workflow updates, capability docs, and automated tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0010-multi-account-workload-foundations.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0010)
- `specs/changes/multi-account-workload-foundations.md` (add — this change plan)

### Planned Implementation PR
- `infra/modules/guarded-kms-key/{variables,main}.tf` (edit — add backward-compatible `additional_policy_json = ""` merged via `source_policy_documents` for conditioned cross-account KMS grants)
- `infra/envs/bootstrap/{variables,main,outputs}.tf` & `terraform.tfvars.example` (edit — provision shared `guarded-kms-key` (`enable_state_cmk = true` default, `$1.00/mo`), wire into `tfstate_bucket.kms_key_arn`, and add `workload_state_principals` map generating per-prefix S3 bucket policy + `ViaService`/`EncryptionContext`-conditioned KMS key policy using `account root + aws:PrincipalArn`)
- `infra/modules/workload-foundation/{versions,variables,main,outputs}.tf` (add — composes `aws-security-baseline` + SSE-S3 `access_logs` bucket, `guarded-vpc`, `guarded-security-group`, `guarded-ecr-repo`, `guarded-ecs-fargate` at `desired_count = 0`, and `github-oidc-role` with metadata-only read plan policy + scoped S3 state-key & KMS state-CMK permissions)
- `infra/envs/dev/{versions,variables,main,outputs}.tf`, `terraform.tfvars.example`, `backend.tfbackend.example` (edit — migrate from Management-Account OIDC-only stack to full `workload-foundation` in `dev` member account with `10.10.0.0/16` CIDR and dual-mode `assume_role`)
- `infra/envs/staging/{versions,variables,main,outputs}.tf`, `terraform.tfvars.example`, `backend.tfbackend.example` (add — full `workload-foundation` in `staging` member account with `10.20.0.0/16` CIDR and `staging/terraform.tfstate`)
- `infra/envs/prod/{versions,variables,main,outputs}.tf`, `terraform.tfvars.example`, `backend.tfbackend.example` (add — full `workload-foundation` in `prod` member account with `10.30.0.0/16` CIDR and `prod/terraform.tfstate`)
- `.github/workflows/terraform-plan-dev.yml` (edit — pass non-secret `TF_VAR_*` inputs including `TF_STATE_KMS_KEY_ARN` for single-hop read-only plans in the `dev` member account)
- `tests/test_ci_terraform_plan_contract.py` (edit — align assertions with `ADR-0010` shared-CMK cross-account state grants in `bootstrap` and `workload-foundation` read-only plan policy)
- `docs/SECURITY_CONTROLS.md` (edit — update Implemented Controls for Phases 1–7a)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/multi-account-workload-foundations.md` (add — living capability baseline)
- `infra/modules/workload-foundation/tests/workload_foundation.tftest.hcl` (add — offline `mock_provider "aws"` unit tests verifying all 6 composed modules, `$0` idle defaults, OIDC environment claims, and validations)
- `tests/test_workload_foundations_contract.py` (add — static contract tests across `bootstrap`, `guarded-kms-key`, `workload-foundation`, and `dev`/`staging`/`prod` roots + `terraform test` bridge)

## Planned Environment Allocation & Cost Matrix
| Environment | AWS Account OU | State Key | VPC CIDR | OIDC Claims | Idle Cost |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `bootstrap` | Management Account | `bootstrap/terraform.tfstate` | *(N/A)* | *(local admin)* | `$1.00/mo` (shared state CMK) |
| `dev` | `Workloads/NonProd` | `dev/terraform.tfstate` | `10.10.0.0/16` | `environment:dev`, `ref:refs/heads/main`, `pull_request` | `$0.00/mo` |
| `staging` | `Workloads/NonProd` | `staging/terraform.tfstate` | `10.20.0.0/16` | `environment:staging`, `ref:refs/heads/main` | `$0.00/mo` |
| `prod` | `Workloads/Prod` | `prod/terraform.tfstate` | `10.30.0.0/16` | `environment:prod` only | `$0.00/mo` |

## Invariants
- Zero hardcoded AWS account IDs, real bucket names, personal emails, or static IAM credentials anywhere in tracked files.
- Every root stack pins `required_version = "~> 1.10"`, `hashicorp/aws ~> 5.0`, S3 `encrypt = true`, and `use_lockfile = true`, and configures `allowed_account_ids` when `target_account_id` is set.
- Every workload account defaults ALL paid add-ons off (`enable_kms_cmk = false`, `enable_guardduty = false`, `enable_security_hub = false`, `enable_aws_config = false`, `enable_cloudtrail_cloudwatch_logs = false`, `enable_nat_gateway = false`, `interface_endpoints = []`, `enable_flow_logs = false`, `desired_count = 0`, `enable_container_insights = false`) for **`$0.00/month` workload idle cost**.
- `bootstrap` cross-account S3 bucket policy and KMS key policy use `account root + ArnEquals(aws:PrincipalArn)` (avoiding `MalformedPolicyDocumentException` and stale `AROA...` IDs), bind KMS usage to `kms:ViaService = s3.<region>.amazonaws.com` and `kms:EncryptionContext:aws:s3:arn = arn:aws:s3:::<bucket>`, and never grant `s3:PutObject`/`s3:DeleteObject` on `*.tfstate` when `allow_state_write = false`.
- `prod` OIDC role trusts **only** `:environment:prod` (never `:pull_request` or unapproved branches).
- `scripts/verify.py` automatically discovers and validates all 6 root stacks (`bootstrap`, `dev`, `org`, `prod`, `security`, `staging`) and passes Checkov with zero failures.

## Live Cutover & Rollback Steps
1. **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/phase-7a-workload-foundations-spec`.
2. **For live AWS cutover (after implementation PR merges):**
   - Destroy the legacy 3-resource Management-Account OIDC stack in `infra/envs/dev` (`terraform -chdir=infra/envs/dev destroy`) so the Management Account has zero orphaned IAM resources.
   - Apply `infra/envs/bootstrap` to create the shared state CMK (`$1.00/mo`) and cross-account S3/KMS grants for `dev`, `staging`, and `prod`.
   - Apply `infra/envs/dev`, `infra/envs/staging`, and `infra/envs/prod` into their respective AWS Organizations member accounts using `OrganizationAccountAccessRole`, then verify `No changes` on drift check.
   - Update GitHub Actions variables (`AWS_OIDC_ROLE_ARN` → `dev` member account OIDC role ARN, plus `TF_STATE_KMS_KEY_ARN`) and run `Terraform Plan (dev)` live end-to-end.
3. **Rollback:** Destroy any individual workload stack (`terraform -chdir=infra/envs/<env> plan -destroy -out=destroy.tfplan && terraform apply destroy.tfplan`) without affecting `org`, `security`, or other member accounts.
