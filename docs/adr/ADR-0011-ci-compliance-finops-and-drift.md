# ADR-0011: Continuous Compliance (`tflint`, Checkov), FinOps Cost Deltas (Infracost) & Scheduled Drift Detection

- **Status:** Accepted
- **Date:** 2026-12-22
- **Deciders:** Steven Dunn
- **Supersedes:** Decision #4 of [ADR-0005](ADR-0005-ci-terraform-plan-workflow.md) (PR summary delivery mechanism only; Decisions #1, #2, #3, and #5 remain in full effect)

## Context
With isolated multi-account workload foundations live (`ADR-0010`) and the repository synced to `agent-harness@v0.1.2` (which adds an automatic `.tflint.hcl`-triggered TFLint gate to `scripts/verify.py` and `.github/workflows/verify.yml`), three operational guardrails remain before adding automated ephemeral PR environments:

1. **Static Terraform & AWS Schema Linting:** `terraform validate` and `checkov` catch syntax errors and security misconfigurations, but do not catch unused variables/locals, deprecated HCL constructs, missing variable type/description hygiene, or invalid AWS provider enum values (e.g., invalid instance types, deprecated attributes, malformed AWS-specific arguments).
2. **Reviewer Visibility on Pull Requests:** `ADR-0005` Decision #4 restricted `.github/workflows/terraform-plan-dev.yml` to `$GITHUB_STEP_SUMMARY` so no `pull-requests: write` token permission was needed. While minimal, reviewers must click into Actions logs to inspect live Terraform plans, Checkov policy results, and monthly cloud cost deltas — slowing review and making accidental cost regressions harder to spot before merge.
3. **Out-of-Band Console Drift:** Even with strict SCPs and least-privilege IAM, manual console edits or out-of-band AWS changes can silently cause live accounts to diverge from Git state until the next pull request touches `infra/`.

## Decision
Implement three layered, fail-closed, `$0.00/month` CI compliance, FinOps, and drift-detection controls:

### 1. Root `.tflint.hcl` Enabling Static & AWS Schema Linting
- Commit `.tflint.hcl` at the repository root, automatically activating `TFLint Init` (`tflint --init`) and `TFLint Recursive` (`tflint --recursive`) inside both `scripts/verify.py` and `.github/workflows/verify.yml`.
- Enable two plugins:
  - Built-in `terraform` plugin with `preset = "recommended"` (unused declarations, deprecated syntax, typed/documented variables and outputs, pinned required version/providers, standard module structure).
  - Pinned `aws` plugin (`source = "github.com/terraform-linters/tflint-ruleset-aws"`, `version = "0.50.0"`) with `deep_check = false` so offline CI validates AWS resource schemas and enum values deterministically with zero AWS credentials required.
- Fix any surfaced warnings directly in `infra/envs/*` and `infra/modules/*` rather than adding blanket rule suppressions.

### 2. Unified Sticky PR Summary Comment (Superseding ADR-0005 Decision #4)
- Upgrade `.github/workflows/terraform-plan-dev.yml` (and align its action pins to Node 24-ready majors: `actions/checkout@v7`, `actions/setup-python@v7`, `hashicorp/setup-terraform@v4`, `aws-actions/configure-aws-credentials@v6.3.3`, `infracost/actions/setup@v5`, `actions/github-script@v9`) while preserving every safety boundary from `ADR-0005`:
  - Trigger strictly on `pull_request` (never `pull_request_target`) and `workflow_dispatch`, retaining the same-repo fork guard `if: github.event_name == 'workflow_dispatch' || github.event.pull_request.head.repo.full_name == github.repository`.
  - Grant `pull-requests: write` solely for same-repo PR comment upserts; keep `contents: read` and `id-token: write`.
  - Keep `cancel-in-progress: false` so `.tflock` lockfiles are never stranded.
  - Keep the workflow strictly read-only (`terraform plan` only — never `apply` or `destroy`), and never upload `tfplan.binary` or `tfplan.json` as workflow artifacts.
- Run three checks and assemble one unified Markdown summary via a deterministic, unit-tested Python renderer (`scripts/ci/render_pr_summary.py`):
  1. **Live `terraform plan` (`infra/envs/dev`):** Runs `terraform plan -input=false -no-color -lock-timeout=5m -out=tfplan.binary`, exports `terraform show -json tfplan.binary > tfplan.json` ephemerally on the runner for accurate add/change/destroy/replace counts and Infracost input, and includes a safely truncated diff inside a collapsible `<details>` block.
  2. **Checkov Policy Scan:** Runs `checkov -d infra --framework terraform --output json --soft-fail` so full pass/fail/skip counts and any failed check IDs/resources render in the PR comment even on failure, then fails the workflow step if any Checkov check failed (fail-closed).
  3. **Infracost Monthly Cost Delta (Graceful Optional Secret):**
     - Checks whether `secrets.INFRACOST_API_KEY` is configured via an explicit output flag (never printing the secret).
     - When configured: installs Infracost CLI via `infracost/actions/setup@v5` and runs `infracost diff --path=tfplan.json --format=json` (leveraging both `prior_state` and `planned_values` inside `tfplan.json` for exact monthly total and delta without needing a second checkout).
     - When absent: skips Infracost cleanly without failing the PR workflow and renders an explicit setup notice in the comment explaining how to configure `INFRACOST_API_KEY`.
- Publish the rendered Markdown both to `$GITHUB_STEP_SUMMARY` (always, including `workflow_dispatch`) and to a **single sticky PR comment** (matched by HTML marker `<!-- platform-guardrails-pr-summary:dev -->` via `actions/github-script@v9`) on `pull_request` events so repeated pushes update in place without comment spam. Enforce a strict character cap well below GitHub's 65,536-character comment limit.

### 3. Scheduled Multi-Environment Drift Detection & Deduplicated GitHub Issues
- Add `.github/workflows/drift-detection.yml` triggered by a daily `schedule` (`0 13 * * *` UTC) and `workflow_dispatch` (with selectable `environment` input: `all`, `dev`, `staging`, `prod`).
- Scope permissions strictly to `id-token: write`, `contents: read`, and `issues: write` (zero `contents: write` or `pull-requests: write`).
- Use a two-job **`discover` -> `drift`** dynamic matrix pattern:
  - `discover` inspects repository Actions variables (`AWS_OIDC_ROLE_ARN` for `dev`, `STAGING_OIDC_ROLE_ARN` for `staging`, `PROD_OIDC_ROLE_ARN` for `prod`) and emits only configured environments into the matrix. This runs `dev` immediately on day 1 without auto-creating unused `staging`/`prod` GitHub Environments, and automatically activates `staging` and `prod` the moment their OIDC role variables are populated. On explicit `workflow_dispatch` targeting an unconfigured environment, `discover` fails closed with a clear diagnostic message.
  - Each `drift` matrix job binds `environment: ${{ matrix.environment }}` so GitHub Actions mints the exact environment-scoped OIDC subject claim (`repo:<owner>/<repo>:environment:<env>`) required by `ADR-0009` and `ADR-0010` (including `prod`'s environment-only trust policy).
  - Configure per-environment lock-safe concurrency (`group: terraform-drift-${{ matrix.environment }}`, `cancel-in-progress: false`).
- Run strictly read-only `terraform plan -detailed-exitcode -input=false -no-color -lock-timeout=5m`:
  - **Exit code `0` (No drift):** If an open drift Issue exists for that environment (matched by label `drift` and HTML marker `<!-- platform-guardrails-drift:<env> -->`), post a resolution comment citing the clean workflow run and close the Issue automatically.
  - **Exit code `2` (Drift detected):** Format a concise drift report via a deterministic, unit-tested Python renderer (`scripts/ci/render_drift_report.py`), ensure the `drift` label exists, **create or update** a single deduplicated open Issue for that environment (preventing daily Issue spam), and fail the job so GitHub surfaces the alert.
  - **Exit code `1` (Plan error):** Open or update the deduplicated Issue clearly marked as a plan error (with run URL and truncated error output) and fail the job.

## Consequences
- **Positive:**
  - Every PR and push to `main` is automatically linted with TFLint's Terraform recommended and AWS rulesets through the existing `scripts/verify.py` gate.
  - Reviewers get a single, auto-updating PR comment combining live `terraform plan` changes, Checkov compliance counts/violations, and Infracost monthly cost deltas — with zero friction when `INFRACOST_API_KEY` is not yet configured.
  - Out-of-band console drift in `dev` (and automatically `staging`/`prod` once wired) is caught daily and tracked in a single self-closing GitHub Issue per environment.
  - `$0.00/month` additional AWS spend: all checks run on GitHub Actions runners using existing read-only OIDC roles and Infracost's free tier.
- **Negative:**
  - `.github/workflows/terraform-plan-dev.yml` now requests `pull-requests: write` (mitigated by strict `pull_request`-only trigger and same-repo head check, never `pull_request_target`).
  - Adding `.tflint.hcl` requires TFLint plugin download (`tflint --init`) during CI runs (adds ~5–10s to `verify.yml`).
  - Enabling `environment: prod` with GitHub manual approval rules on `prod` would pause scheduled drift runs unless `prod` drift uses a dedicated unblocked read-only environment or manual dispatch (documented in capability baseline).
- **Alternatives Rejected:**
  - *Hard-failing when `INFRACOST_API_KEY` is missing:* Blocks PR merges unnecessarily before FinOps credentials are provisioned; graceful opt-in with an explicit comment notice provides visibility without blocking development.
  - *Posting a new PR comment or new drift Issue on every run:* Creates noisy PR timelines and daily Issue floods; HTML-marker sticky comments and deduplicated self-closing Issues keep signal-to-noise high.
  - *Using `pull_request_target` to comment on fork PRs:* Unacceptable security risk on a public repository due to elevated token and OIDC exposure.
  - *Running `terraform apply` automatically on drift:* Violates human-in-the-loop apply discipline; drift must be audited before remediation because console changes may indicate an active incident or unauthorized tampering.
