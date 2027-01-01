# Capability Baseline: GitHub Actions AWS OIDC Federation (`github-oidc-role`)

- **Status:** Active (E2E verified on `main`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0002](../../docs/adr/ADR-0002-immutable-oidc-subjects.md)
- **Implementation:**
  - Module: `infra/modules/github-oidc-role/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Dev Environment: `infra/envs/dev/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - E2E Workflow: `.github/workflows/oidc-e2e-test.yml`

## Purpose
Enable GitHub Actions workflows to authenticate to AWS using short-lived OIDC-federated STS credentials (`sts:AssumeRoleWithWebIdentity`) with zero static IAM access keys, scoped to a single repository and explicit subject claims.

## Architecture & Resources

| Resource / Data Source | Behavior |
| :--- | :--- |
| `aws_iam_openid_connect_provider.github` | Optional (`count = var.create_oidc_provider ? 1 : 0`). Registers `https://token.actions.githubusercontent.com` with audience `sts.amazonaws.com` and GitHub's official thumbprints. |
| `data.aws_iam_policy_document.github_assume_role` | Trust policy allowing `sts:AssumeRoleWithWebIdentity` from the federated OIDC provider when `aud == "sts.amazonaws.com"` (`StringEquals`) and `sub` matches `local.effective_subs` (`StringEquals` by default for literal claims; `StringLike` only when an explicit `*` or `?` wildcard is present). |
| `aws_iam_role.this` | Creates the target IAM role with `max_session_duration` capped between `3600` and `43200` seconds (default `3600`). |
| `aws_iam_role_policy_attachment.managed` | Attaches each ARN in `var.policy_arns` via `for_each = toset(var.policy_arns)`. |
| `aws_iam_role_policy.inline` | Optional (`count = length(var.inline_policy_json) > 0 ? 1 : 0`). Attaches a single least-privilege inline JSON policy (`${var.role_name}-inline`). |

## Subject Claim Scoping (`ADR-0002`)
- **Immutable subjects (recommended):** When both `github_org_id` and `github_repo_id` are supplied (numeric GitHub owner/repo IDs), the subject prefix is:
  `repo:<github_org>@<github_org_id>/<github_repo>@<github_repo_id>:`
- **Classic subjects (fallback):** When both IDs are omitted, the subject prefix is:
  `repo:<github_org>/<github_repo>:`
- **Strict `StringEquals` default:** `token.actions.githubusercontent.com:sub` evaluates with `StringEquals` whenever all resolved `local.effective_subs` are literal claims (no `*` or `?`), falling back to `StringLike` only when an explicit wildcard pattern is provided in `allowed_subs`.
- **Default allowed subjects (`local.default_subs`):**
  - `<prefix>ref:refs/heads/main`
  - `<prefix>pull_request`
- **Custom overrides (`var.allowed_subs`):** Must start with `local.repo_sub_prefix`, include a non-empty claim suffix, and must not end with `:*` or contain `**`.

## Module Interface

### Inputs (`infra/modules/github-oidc-role/variables.tf`)

| Variable | Type | Default | Constraints |
| :--- | :--- | :--- | :--- |
| `create_oidc_provider` | `bool` | `true` | Toggle OIDC provider creation (AWS allows one per account). |
| `existing_oidc_provider_arn` | `string` | `""` (`nullable = false`) | Required (non-empty) when `create_oidc_provider = false`. |
| `github_org` | `string` | *(required)* | GitHub org or username owning the repository. |
| `github_org_id` | `string` | `""` (`nullable = false`) | Empty or numeric (`^[0-9]+$`); must be paired with `github_repo_id`. |
| `github_repo` | `string` | *(required)* | GitHub repository name. |
| `github_repo_id` | `string` | `""` (`nullable = false`) | Empty or numeric (`^[0-9]+$`); must be paired with `github_org_id`. |
| `allowed_subs` | `list(string)` | `[]` (`nullable = false`) | Each entry must start with `local.repo_sub_prefix`, have a non-empty claim, and avoid `:*` / `**`. |
| `role_name` | `string` | *(required)* | 1–64 characters. |
| `max_session_duration` | `number` | `3600` | `3600 <= value <= 43200`. |
| `policy_arns` | `list(string)` | `[]` | Managed IAM policy ARNs to attach. |
| `inline_policy_json` | `string` | `""` (`nullable = false`) | Optional least-privilege inline policy JSON. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

### Outputs (`infra/modules/github-oidc-role/outputs.tf`)
- `role_arn` — ARN of the IAM role (`dev` output: `github_oidc_role_arn`)
- `role_name` — Name of the IAM role (`dev` output: `github_oidc_role_name`)
- `oidc_provider_arn` — ARN of the GitHub OIDC provider (`dev` output: `github_oidc_provider_arn`)
- `allowed_subs` — Resolved list of permitted OIDC `sub` claims (`dev` output: `github_oidc_allowed_subs`)

## Security & Operational Invariants
1. **No static credentials:** Zero `aws_iam_access_key` resources or hardcoded AWS account IDs/ARNs in tracked files.
2. **Pessimistic version pins:** Both module and `dev` environment pin Terraform `~> 1.9` and AWS provider `~> 5.0`.
3. **Standard provider tagging:** `infra/envs/dev/versions.tf` enforces `default_tags` (`Project`, `Environment`, `ManagedBy = "terraform"`, `Owner`).
4. **Least-privilege role default:** Role deploys with zero attached policies by default (`policy_arns = []`, `inline_policy_json = ""`), sufficient only for `sts:GetCallerIdentity` verification.
5. **Local sensitive inputs gitignored:** `.tfvars`, `*.tfstate*`, `*tfplan*`, and module-level `.terraform.lock.hcl` are excluded by `.gitignore`.

## E2E Verification Workflow (`.github/workflows/oidc-e2e-test.yml`)
- Triggered manually via `workflow_dispatch` on `main`.
- Minimal permissions: `id-token: write`, `contents: read`.
- Reads repository-level GitHub Actions variables `AWS_OIDC_ROLE_ARN` and `AWS_REGION` (never secrets/static keys).
- Assumes the role with `aws-actions/configure-aws-credentials@v6.3.2` and runs `aws sts get-caller-identity`.
- Note: If the job is later scoped to a GitHub `environment: <name>`, GitHub replaces the JWT `sub` claim with `<prefix>environment:<name>`, which must be explicitly listed in `allowed_subs`.
