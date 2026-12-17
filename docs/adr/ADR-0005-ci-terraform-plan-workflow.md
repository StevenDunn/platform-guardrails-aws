# ADR-0005: OIDC-Authenticated Read-Only CI `terraform plan` Workflow

- **Status:** Accepted
- **Date:** 2026-12-17
- **Deciders:** Steven Dunn

## Context
With our `github-oidc-role` federation live (`ADR-0002`) and remote Terraform state hosted in S3 with native lockfiles (`ADR-0004`), we now have all prerequisites to run live `terraform plan` checks automatically on pull requests targeting `main`.

However, running Terraform in GitHub Actions against a live AWS account introduces high-impact security risks if designed carelessly:
1. **Over-privileged CI roles** (such as `AdministratorAccess` or unrestricted `s3:*` on the state bucket) turn any compromised workflow into full account takeover or state tampering.
2. **Fork pull requests** on a public repository can attempt to exfiltrate credentials or execute untrusted Terraform providers/provisioners if triggered via `pull_request_target`.
3. **Abrupt workflow cancellation** (`cancel-in-progress: true`) during `terraform plan` can strand an orphaned S3 `.tflock` lockfile.
4. **Hardcoding environment inputs** (bucket names, account IDs, personal GitHub numeric IDs) in workflow YAML violates our repository safety contract.

## Decision
Add a dedicated, strictly read-only, OIDC-authenticated `terraform plan` workflow for `infra/envs/dev` paired with a zero-wildcard least-privilege IAM policy attached to the `dev` GitHub Actions OIDC role:

1. **Plan-Only CI Boundary (Defense in Depth):**
   - Create `.github/workflows/terraform-plan-dev.yml` running `terraform init` and `terraform plan -input=false -lock-timeout=5m` only — never `terraform apply` or `terraform destroy` (aligned with `skills/terraform-guardrails/SKILL.md`).
   - Enforce read-only behavior in **IAM**, not just YAML: the OIDC role receives no AWS infrastructure write permissions and **cannot** write to `dev/terraform.tfstate`.
2. **Zero-Wildcard Least-Privilege IAM Policy (`infra/envs/dev/main.tf`):**
   - Attach an inline IAM policy (via `module "github_oidc_role"`'s `inline_policy_json`, built with `data "aws_iam_policy_document"` and `data "aws_caller_identity"` / `data "aws_partition"` to avoid circular module references) granting strictly:
     - **S3 State Bucket Listing:** `s3:ListBucket` on `arn:<partition>:s3:::<tfstate_bucket_name>` conditioned with `StringLike` on `s3:prefix` = `["dev/terraform.tfstate", "dev/terraform.tfstate.tflock"]`.
     - **S3 State Read:** `s3:GetObject` on `arn:<partition>:s3:::<tfstate_bucket_name>/dev/terraform.tfstate` and `.../dev/terraform.tfstate.tflock`.
     - **S3 Native Lockfile Only:** `s3:PutObject` and `s3:DeleteObject` scoped **exclusively** to `arn:<partition>:s3:::<tfstate_bucket_name>/dev/terraform.tfstate.tflock` (never `dev/terraform.tfstate`, never `bootstrap/*`, never future `prod/*`).
     - **IAM Read-Only Refresh:** `iam:GetOpenIDConnectProvider` and `iam:ListOpenIDConnectProviderTags` on the exact GitHub OIDC provider ARN; `iam:GetRole`, `iam:ListRoleTags`, `iam:ListAttachedRolePolicies`, `iam:ListRolePolicies`, `iam:GetRolePolicy`, and `iam:ListInstanceProfilesForRole` on the exact `dev` OIDC role ARN.
   - Every statement uses explicit actions and explicit resource ARNs (zero `"*"` actions or resources), keeping Checkov IAM checks green with zero skips.
   - As future resources are added to `infra/envs/dev`, their corresponding read-only `Get*`/`List*`/`Describe*` permissions will be explicitly added to this policy.
3. **Safe Triggers, Fork Protection & Lock-Safe Concurrency:**
   - Trigger on `pull_request` targeting `main` (path-filtered to `infra/envs/dev/**`, `infra/modules/**`, and `.github/workflows/terraform-plan-dev.yml`) plus `workflow_dispatch`.
   - Never use `pull_request_target`. Explicitly guard the job with `if: github.event_name == 'workflow_dispatch' || github.event.pull_request.head.repo.full_name == github.repository` so fork PRs are safely skipped.
   - Configure `concurrency: { group: terraform-plan-dev-${{ github.ref }}, cancel-in-progress: false }` so in-flight plans release their `.tflock` lockfile cleanly instead of stranding locks.
4. **Minimal GitHub Token Permissions & Job Step Summary:**
   - Scope workflow `permissions` strictly to `id-token: write` and `contents: read`.
   - Publish formatted `terraform plan` output to `$GITHUB_STEP_SUMMARY` rather than requiring `pull-requests: write` or third-party PR-commenting actions.
5. **Zero Hardcoded Identifiers in Workflow YAML:**
   - Reuse existing repository Actions variables `vars.AWS_OIDC_ROLE_ARN` and `vars.AWS_REGION`, and add one new repository Actions variable `vars.TF_STATE_BUCKET`.
   - Derive `TF_VAR_github_org`, `TF_VAR_github_org_id`, `TF_VAR_github_repo`, and `TF_VAR_github_repo_id` directly from native GitHub Actions `github.*` context fields, and derive `TF_VAR_role_name` from `vars.AWS_OIDC_ROLE_ARN`.
   - Pass `bucket` and `region` into `terraform init` via `-backend-config` flags, matching `ADR-0004`.
   - Leave Copier-managed `.github/workflows/verify.yml` untouched to avoid template merge drift.

## Consequences
- **Positive:**
  - Every PR modifying `infra/envs/dev` or shared `infra/modules` gets an automated, OIDC-authenticated `terraform plan` against live AWS state with zero static credentials.
  - Strictly scoped `.tflock`-only S3 write permissions and exact-ARN IAM read permissions enforce least privilege even if a workflow run were compromised.
  - Zero duplicate personal/account identifiers stored in Git.
- **Negative:**
  - Requires a one-time human `terraform apply` on `infra/envs/dev` (after adding the inline policy) plus setting the `TF_STATE_BUCKET` repository Actions variable before the first CI plan run succeeds.
  - Adding new AWS resource types to `infra/envs/dev` requires adding their corresponding read-only refresh permissions to the CI plan policy (intentional least-privilege friction).
- **Alternatives Rejected:**
  - *Attaching AWS managed `ReadOnlyAccess` policy:* Violates least privilege by granting read access to every service and bucket in the AWS account (including `bootstrap/terraform.tfstate`).
  - *Using `pull_request_target` to comment on fork PRs:* Introduces severe credential/code-execution security risks on public repositories.
  - *Adding `terraform plan` to `.github/workflows/verify.yml`:* Causes Copier template drift with `StevenDunn/agent-harness` and couples offline deterministic gates to live AWS availability.
  - *Allowing `s3:PutObject` on `dev/terraform.tfstate`:* Unnecessary for `terraform plan` and weakens blast-radius containment.
