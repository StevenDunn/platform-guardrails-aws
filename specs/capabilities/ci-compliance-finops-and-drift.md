# Capability Baseline: Continuous Compliance (`tflint`, Checkov), FinOps (Infracost) & Scheduled Drift Detection

- **Status:** Active (verified live on GitHub Actions; merged on `main`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0005](../../docs/adr/ADR-0005-ci-terraform-plan-workflow.md), [ADR-0009](../../docs/adr/ADR-0009-guarded-ecs-ecr-and-oidc-environments.md), [ADR-0010](../../docs/adr/ADR-0010-multi-account-workload-foundations.md), [ADR-0011](../../docs/adr/ADR-0011-ci-compliance-finops-and-drift.md)
- **Implementation:**
  - TFLint configuration: `.tflint.hcl` (invoked automatically by `scripts/verify.py` and `.github/workflows/verify.yml`)
  - PR plan, compliance & FinOps workflow: `.github/workflows/terraform-plan-dev.yml` + `scripts/ci/render_pr_summary.py`
  - Scheduled drift detection workflow: `.github/workflows/drift-detection.yml` + `scripts/ci/render_drift_report.py`

## Purpose
Provide continuous, fail-closed static linting, pull-request visibility (live Terraform plan, Checkov security compliance, and monthly FinOps cost delta), and daily out-of-band console drift detection across multi-account AWS environments at `$0.00/month` additional AWS spend.

## 1. Repo-Wide Static & AWS Schema Linting (`.tflint.hcl`)
- Automatically triggers `tflint --init` and `tflint --recursive` in both local `python3 scripts/verify.py` and `.github/workflows/verify.yml`.
- **Enabled Rulesets:**
  - `plugin "terraform"`: `preset = "recommended"` (required version/providers, typed variables, unused declarations, deprecated syntax) plus explicit `terraform_comment_syntax`, `terraform_documented_outputs`, and `terraform_documented_variables`.
  - `plugin "aws"`: pinned `v0.50.0` (`github.com/terraform-linters/tflint-ruleset-aws`) with `deep_check = false` for deterministic offline AWS resource schema validation.
- **`call_module_type = "none"`:** Allows `tflint --recursive` to inspect every `infra/envs/*` and `infra/modules/*` directory independently without requiring `terraform init` inside child modules.

## 2. Unified Sticky PR Summary (`.github/workflows/terraform-plan-dev.yml`)
Supersedes `ADR-0005` Decision #4 (replacing `$GITHUB_STEP_SUMMARY`-only reporting with an auto-updating sticky PR comment + `$GITHUB_STEP_SUMMARY`) while retaining every `ADR-0005` safety boundary:

| Property | Configuration |
| :--- | :--- |
| Triggers | `pull_request` (`branches: [main]`, path-filtered to `infra/envs/dev/**`, `infra/modules/**`, `.tflint.hcl`, `scripts/ci/render_pr_summary.py`, workflow) + `workflow_dispatch` |
| Fork Protection | Never uses `pull_request_target`; guarded by `github.event_name == 'workflow_dispatch' \|\| github.event.pull_request.head.repo.full_name == github.repository` |
| Permissions | `id-token: write`, `contents: read`, `pull-requests: write` (zero `contents: write`) |
| Concurrency | `group: terraform-plan-dev-${{ github.ref }}`, `cancel-in-progress: false` |
| Ephemeral Plan Files | Written strictly under `$RUNNER_TEMP`, never uploaded via `actions/upload-artifact`, and deleted in `if: always()` |
| Checkov Integration | Runs `checkov -d infra --framework terraform --output json --soft-fail` so violations render in the sticky comment, then fails closed in the final gate step |
| Infracost Integration | Checks `secrets.INFRACOST_API_KEY`; runs `infracost/actions/setup@v5` + `infracost diff --path=$RUNNER_TEMP/tfplan.json --format=json` when configured, or gracefully skips with a setup hint when absent |
| Sticky Comment Upsert | `actions/github-script@v9` matches HTML marker `<!-- platform-guardrails-pr-summary:dev -->` to update in place; capped at 60,000 chars |

## 3. Scheduled Multi-Environment Drift Detection (`.github/workflows/drift-detection.yml`)

| Property | Configuration |
| :--- | :--- |
| Triggers | Daily `schedule` (`cron: "0 13 * * *"`) and `workflow_dispatch` (`environment`: `all`, `dev`, `staging`, `prod`) |
| Permissions | `id-token: write`, `contents: read`, `issues: write` |
| Environment Discovery | `discover` job inspects `vars.AWS_OIDC_ROLE_ARN` (`dev`), `vars.STAGING_OIDC_ROLE_ARN` (`staging`), and `vars.PROD_OIDC_ROLE_ARN` (`prod`), dynamically scheduling only configured environments (`dev` active on day 1; `staging`/`prod` auto-enabled once their role variables are added) |
| Environment OIDC Scope | Each `drift` matrix job binds `environment: ${{ matrix.environment }}` so GitHub mints exact `:environment:<env>` OIDC subject claims (`ADR-0009` / `ADR-0010`) |
| Concurrency | Per-environment `group: terraform-drift-${{ matrix.environment }}`, `cancel-in-progress: false` |
| Exit Code Handling | `terraform plan -detailed-exitcode` evaluated via `scripts/ci/render_drift_report.py` (`effective_exit_code`): `0` (or `2` with valid `tfplan.json` containing zero resource changes — output-only changes pending apply) auto-comments & closes any open drift Issue; `2` with resource changes (or missing/unparseable `tfplan.json`, fail-closed) upserts a single deduplicated `drift`-labeled Issue (`<!-- platform-guardrails-drift:<env> -->`) and fails the job; `1` upserts a plan-error Issue and fails the job |

### Enabling Additional Environments & Optional FinOps
- **Infracost (optional):** Copy your organization API key from Infracost Cloud (`https://dashboard.infracost.io` → Org Settings → API key) and save it to repository secrets (`gh secret set INFRACOST_API_KEY`).
- **Staging / Prod Drift Detection (optional):** Add `STAGING_OIDC_ROLE_ARN` (and optional `STAGING_CLOUDTRAIL_BUCKET` / `STAGING_ACCESS_LOGS_BUCKET`) or `PROD_OIDC_ROLE_ARN` (and optional `PROD_CLOUDTRAIL_BUCKET` / `PROD_ACCESS_LOGS_BUCKET`) to GitHub Actions repository variables. Note that if GitHub Environment manual approval rules are attached to `prod`, scheduled `prod` drift runs will wait for reviewer approval unless run manually or via a dedicated unblocked read-only environment.

## Security Invariants
1. **Strictly read-only CI:** Neither workflow ever invokes `terraform apply` or `terraform destroy`.
2. **Zero plan artifact exposure:** `tfplan.binary` and `tfplan.json` remain strictly ephemeral inside `$RUNNER_TEMP` and are purged on `always()`.
3. **Fail-closed compliance & drift:** Plan errors, Checkov violations, TFLint findings, and detected drift all exit non-zero so branch protection and workflow notifications surface issues immediately.
4. **Deduplicated noise control:** HTML markers guarantee at most one sticky PR comment per PR and at most one open `drift` Issue per environment.
