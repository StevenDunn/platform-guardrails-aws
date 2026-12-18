# Capability Baseline: OIDC-Authenticated CI `terraform plan` Workflow (`dev`)

- **Status:** Active (verified live E2E against AWS OIDC + remote S3 state in `dev`; merged on `main`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0002](../../docs/adr/ADR-0002-immutable-oidc-subjects.md), [ADR-0004](../../docs/adr/ADR-0004-remote-terraform-state.md), [ADR-0005](../../docs/adr/ADR-0005-ci-terraform-plan-workflow.md)
- **Implementation:**
  - GitHub Actions workflow: `.github/workflows/terraform-plan-dev.yml`
  - Least-privilege IAM policy wiring: `infra/envs/dev/main.tf`, `infra/envs/dev/variables.tf`, `infra/envs/dev/terraform.tfvars.example`

## Purpose
Automatically run read-only, OIDC-authenticated `terraform plan` checks against live `dev` AWS infrastructure on pull requests modifying `infra/envs/dev/**`, `infra/modules/**`, or the workflow itself—surfacing drift and planned changes in `$GITHUB_STEP_SUMMARY` with zero static AWS credentials and strict defense-in-depth IAM boundaries.

## Workflow Contract (`.github/workflows/terraform-plan-dev.yml`)

| Property | Configuration | Rationale |
| :--- | :--- | :--- |
| Triggers | `pull_request` (`branches: [main]`, path-filtered) and `workflow_dispatch` | Never uses `pull_request_target`; runs only when relevant infra or workflow files change. |
| Fork PR Guard | `if: github.event_name == 'workflow_dispatch' \|\| github.event.pull_request.head.repo.full_name == github.repository` | Safely skips untrusted fork PRs on a public repository. |
| Permissions | `id-token: write`, `contents: read` | Strict minimum; writes plan output to `$GITHUB_STEP_SUMMARY` without requiring `pull-requests: write`. |
| Concurrency | `group: terraform-plan-dev-${{ github.ref }}`, `cancel-in-progress: false` | Prevents mid-plan cancellation from stranding an orphaned S3 `.tflock` lockfile. |
| AWS Auth | `aws-actions/configure-aws-credentials@v6.3.2` via OIDC (`vars.AWS_OIDC_ROLE_ARN`, `vars.AWS_REGION`) | Short-lived STS session using GitHub immutable OIDC subject claims (`ADR-0002`). |
| Terraform | `hashicorp/setup-terraform@v3` (`~1.10`, `terraform_wrapper: false`) | Supports `use_lockfile = true` and preserves clean raw stdout/stderr capture. |
| Backend Init | `-backend-config="bucket=${TF_STATE_BUCKET}" -backend-config="region=${AWS_REGION}"` | Matches `ADR-0004` partial backend config with zero hardcoded bucket names. |
| Execution | `terraform -chdir=infra/envs/dev plan -input=false -no-color -lock-timeout=5m` | Strictly plan-only; never runs `apply` or `destroy`. |

### Required GitHub Actions Repository Variables
- `AWS_OIDC_ROLE_ARN` — ARN of the `dev` GitHub Actions OIDC IAM role (also parsed to derive `TF_VAR_role_name`).
- `AWS_REGION` — AWS region for OIDC auth, remote state backend, and `TF_VAR_aws_region`.
- `TF_STATE_BUCKET` — Name of the remote Terraform state S3 bucket (used for `-backend-config` and `TF_VAR_tfstate_bucket_name`).

All repository/owner identifiers (`TF_VAR_github_org`, `TF_VAR_github_org_id`, `TF_VAR_github_repo`, `TF_VAR_github_repo_id`) are derived dynamically from native GitHub Actions `github.*` context fields.

## Least-Privilege IAM Boundary (`data.aws_iam_policy_document.ci_plan_readonly`)
Attached conditionally to `module.github_oidc_role` (`inline_policy_json`) when `var.tfstate_bucket_name != ""`, merging any explicit `var.inline_policy_json` via `source_policy_documents`:

| Statement SID | Actions | Resource ARN(s) | Condition |
| :--- | :--- | :--- | :--- |
| `ListDevStateBucket` | `s3:ListBucket` | `arn:<partition>:s3:::<tfstate_bucket_name>` | `StringLike` `s3:prefix` in `["dev/terraform.tfstate", "dev/terraform.tfstate.tflock"]` |
| `ReadDevStateAndLock` | `s3:GetObject` | `.../dev/terraform.tfstate`, `.../dev/terraform.tfstate.tflock` | *(none)* |
| `ManageDevLockfileOnly` | `s3:PutObject`, `s3:DeleteObject` | `.../dev/terraform.tfstate.tflock` | *(none)* |
| `ReadDevGitHubOidcProvider` | `iam:GetOpenIDConnectProvider`, `iam:ListOpenIDConnectProviderTags` | `arn:<partition>:iam::<account_id>:oidc-provider/token.actions.githubusercontent.com` | *(none)* |
| `ReadDevGitHubOidcRole` | `iam:GetRole`, `iam:ListRoleTags`, `iam:ListAttachedRolePolicies`, `iam:ListRolePolicies`, `iam:GetRolePolicy`, `iam:ListInstanceProfilesForRole` | `arn:<partition>:iam::<account_id>:role/<role_name>` | *(none)* |

## Security Invariants
1. **Plan-only defense in depth:** Neither the workflow YAML nor the IAM role can mutate AWS infrastructure or overwrite `dev/terraform.tfstate` (nor access `bootstrap/*` or future `prod/*`).
2. **Zero wildcards:** Every IAM statement uses explicit actions and explicit resource ARNs (`"*"` never appears), passing Checkov IAM checks with zero skips.
3. **No Copier drift:** Implemented as a dedicated project workflow leaving `.github/workflows/verify.yml` and `scripts/verify.py` untouched.
4. **Controlled expansion:** Adding new AWS resource types to `infra/envs/dev` requires explicitly adding their read-only `Get*`/`List*`/`Describe*` permissions to `ci_plan_readonly` and applying locally before CI plans them.
