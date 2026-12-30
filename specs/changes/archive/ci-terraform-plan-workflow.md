# Change Plan: OIDC-Authenticated CI `terraform plan` Workflow (`dev`)

## Goal
Implement a strictly read-only, OIDC-authenticated GitHub Actions `terraform plan` workflow for `infra/envs/dev` (per `ADR-0005`), backed by a zero-wildcard least-privilege IAM policy attached to the `dev` GitHub Actions OIDC role, so every PR modifying `infra/envs/dev` or `infra/modules` surfaces live AWS drift and plan output in the job summary without static credentials.

*(This PR delivers ADR-0005 and this change plan only. Implementation changes, live AWS policy apply, capability baseline docs, and automated contract tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0005-ci-terraform-plan-workflow.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0005)
- `specs/changes/ci-terraform-plan-workflow.md` (add — this change plan)

### Planned Implementation PR
- `infra/envs/dev/variables.tf` (planned edit — add `tfstate_bucket_name` variable, validated non-empty or empty-defaulted with `nullable = false` to attach the least-privilege CI plan policy when provided)
- `infra/envs/dev/main.tf` (planned edit — add `data "aws_caller_identity" "current"`, `data "aws_partition" "current"`, and `data "aws_iam_policy_document" "ci_plan_readonly"`, and wire into `module "github_oidc_role"`'s `inline_policy_json` while still supporting explicit `var.inline_policy_json` override/merge)
- `infra/envs/dev/terraform.tfvars.example` (planned edit — document `tfstate_bucket_name = "<globally-unique-tfstate-bucket-name>"`)
- `.github/workflows/terraform-plan-dev.yml` (planned add — OIDC-authenticated, fork-safe, lock-safe, read-only `terraform plan` workflow writing plan output to `$GITHUB_STEP_SUMMARY`)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/ci-terraform-plan-workflow.md` (planned — living capability baseline)
- `tests/test_ci_terraform_plan_contract.py` (planned — static contract tests enforcing workflow permissions, fork guard, `cancel-in-progress: false`, no `apply`/`destroy`, no `pull_request_target`, no hardcoded IDs/buckets, least-privilege IAM statements with zero wildcards, `.tflock`-only S3 writes, and ADR-0005 indexing)

## Planned IAM Policy Boundary (`data.aws_iam_policy_document.ci_plan_readonly`)

| Statement SID | Actions | Resource ARN(s) | Condition |
| :--- | :--- | :--- | :--- |
| `ListDevStateBucket` | `s3:ListBucket` | `arn:<partition>:s3:::<tfstate_bucket_name>` | `StringLike` `s3:prefix` in `["dev/terraform.tfstate", "dev/terraform.tfstate.tflock"]` |
| `ReadDevStateAndLock` | `s3:GetObject` | `.../dev/terraform.tfstate`, `.../dev/terraform.tfstate.tflock` | *(none)* |
| `ManageDevLockfileOnly` | `s3:PutObject`, `s3:DeleteObject` | `arn:<partition>:s3:::<tfstate_bucket_name>/dev/terraform.tfstate.tflock` | *(none)* |
| `ReadDevGitHubOidcProvider` | `iam:GetOpenIDConnectProvider`, `iam:ListOpenIDConnectProviderTags` | `arn:<partition>:iam::<account_id>:oidc-provider/token.actions.githubusercontent.com` | *(none)* |
| `ReadDevGitHubOidcRole` | `iam:GetRole`, `iam:ListRoleTags`, `iam:ListAttachedRolePolicies`, `iam:ListRolePolicies`, `iam:GetRolePolicy`, `iam:ListInstanceProfilesForRole` | `arn:<partition>:iam::<account_id>:role/<role_name>` | *(none)* |

## Planned GitHub Actions Workflow (`.github/workflows/terraform-plan-dev.yml`)
- **Triggers:**
  - `pull_request` on `branches: [main]` with `paths: ["infra/envs/dev/**", "infra/modules/**", ".github/workflows/terraform-plan-dev.yml"]`
  - `workflow_dispatch`
- **Permissions:** `id-token: write`, `contents: read` (strict minimum; no `pull-requests: write`).
- **Concurrency:** `group: terraform-plan-dev-${{ github.ref }}`, `cancel-in-progress: false` (prevents orphaned `.tflock` files).
- **Fork guard:** `if: github.event_name == 'workflow_dispatch' || github.event.pull_request.head.repo.full_name == github.repository`
- **Steps:**
  1. `actions/checkout@v4`
  2. `aws-actions/configure-aws-credentials@v6.3.2` using `vars.AWS_OIDC_ROLE_ARN` and `vars.AWS_REGION`
  3. `hashicorp/setup-terraform@v3` with `terraform_version: "~1.10"`, `terraform_wrapper: false`
  4. `terraform -chdir=infra/envs/dev init -input=false -backend-config="bucket=${{ vars.TF_STATE_BUCKET }}" -backend-config="region=${{ vars.AWS_REGION }}"`
  5. `terraform -chdir=infra/envs/dev plan -input=false -no-color -lock-timeout=5m` using `TF_VAR_*` mapped from `github.*` context and `vars.*`, appending sanitized plan output to `$GITHUB_STEP_SUMMARY`.

## Local Admin Activation Steps (During Implementation PR)
1. Set repository Actions variable `TF_STATE_BUCKET` to your state bucket name (`gh variable set TF_STATE_BUCKET --body "<bucket>"`).
2. Add `tfstate_bucket_name = "<bucket>"` to your local gitignored `infra/envs/dev/terraform.tfvars`.
3. Run `terraform -chdir=infra/envs/dev plan -out=dev.tfplan`, inspect the single added inline IAM policy (`module.github_oidc_role.aws_iam_role_policy.inline[0]`), and apply it locally.
4. Trigger `.github/workflows/terraform-plan-dev.yml` on the implementation PR (and/or via `workflow_dispatch`) to verify live OIDC auth, S3 lockfile acquire/release, and `No changes` plan output end to end.

## Invariants
- Workflow never runs `terraform apply` or `terraform destroy` and never uses `pull_request_target`.
- Workflow `permissions` are strictly `id-token: write` and `contents: read`.
- `concurrency.cancel-in-progress` is `false` to protect S3 lockfile integrity.
- Zero wildcard actions (`"*"`) or wildcard resources (`"*"`) in `data.aws_iam_policy_document.ci_plan_readonly`.
- S3 write/delete permissions are restricted solely to `dev/terraform.tfstate.tflock` (never `dev/terraform.tfstate`, never `bootstrap/*`).
- Zero hardcoded AWS account IDs, bucket names, personal GitHub numeric IDs, or static credentials in tracked files.
- Copier-managed `.github/workflows/verify.yml` and `scripts/verify.py` remain untouched, and `python3 scripts/verify.py` passes cleanly.

## Teardown & Rollback Steps
- **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/ci-terraform-plan-spec`.
- **For future implementation rollback:**
  1. Remove `.github/workflows/terraform-plan-dev.yml` and revert `infra/envs/dev/{main,variables}.tf`.
  2. Run `terraform -chdir=infra/envs/dev plan -out=rollback.tfplan` and apply to remove the inline IAM policy from the OIDC role.
  3. Optionally delete the `TF_STATE_BUCKET` repository Actions variable (`gh variable delete TF_STATE_BUCKET`).
