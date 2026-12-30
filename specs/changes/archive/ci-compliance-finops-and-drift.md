# Change Plan: Continuous Compliance (`tflint`, Checkov), FinOps (Infracost) & Scheduled Drift Detection (ADR-0011)

## Objective
Implement `ADR-0011` across three layered CI guardrails with `$0.00/month` additional AWS spend:
1. Enable static Terraform and AWS schema linting repo-wide via `.tflint.hcl` (automatically picked up by `scripts/verify.py` and `.github/workflows/verify.yml`).
2. Upgrade `.github/workflows/terraform-plan-dev.yml` to post/update a single sticky PR comment summarizing live `terraform plan`, Checkov policy results, and optional Infracost monthly cost deltas (gracefully skipped when `INFRACOST_API_KEY` is absent).
3. Add `.github/workflows/drift-detection.yml` to run daily read-only drift checks against configured AWS environments (`dev` immediately, `staging`/`prod` automatically when configured) and manage deduplicated, self-closing GitHub Issues on console drift or plan errors.

## Planned Delivery Sequence
1. **PR A (this PR — Docs & Plan):** Add `ADR-0011`, register it in `docs/adr/INDEX.md`, and commit this change plan.
2. **PR B (Implementation):**
   - `.tflint.hcl` at repo root (`terraform` `recommended` preset + `aws` `v0.50.0` plugin) plus any clean Terraform lint fixes surfaced in `infra/envs/*` or `infra/modules/*`.
   - `scripts/ci/render_pr_summary.py`: deterministic Markdown formatter for Terraform plan JSON/text, Checkov JSON, and optional Infracost JSON (with strict length capping and zero secret leakage).
   - `scripts/ci/render_drift_report.py`: deterministic Markdown formatter for `terraform plan -detailed-exitcode` drift and error Issue reports.
   - `.github/workflows/terraform-plan-dev.yml`: Node 24 action upgrades, Checkov JSON + optional Infracost diff, sticky PR comment upsert via `actions/github-script@v9`, and `$GITHUB_STEP_SUMMARY` output.
   - `.github/workflows/drift-detection.yml`: daily cron + `workflow_dispatch`, dynamic `discover` -> `drift` matrix with environment-scoped OIDC, `-detailed-exitcode` handling, deduplicated Issue upsert, and auto-close when drift clears.
   - Update existing `tests/test_ci_terraform_plan_contract.py` where ADR-0011 supersedes ADR-0005 Decision #4 (`pull-requests: write` + Node 24 action versions).
3. **PR C (Living Capability Baseline & Security Controls):**
   - Add `specs/capabilities/ci-compliance-finops-and-drift.md` (and note supersession in `specs/capabilities/ci-terraform-plan-workflow.md`).
   - Update `docs/SECURITY_CONTROLS.md` with continuous linting, PR FinOps/compliance reporting, and automated drift detection controls.
4. **PR D (Automated Contract & Unit Tests):**
   - Add `tests/test_ci_compliance_and_drift_contract.py` verifying `.tflint.hcl`, workflow safety invariants (no `pull_request_target`, fork guard, lock-safe concurrency, read-only plan, zero hardcoded AWS IDs/ARNs, graceful optional Infracost), and unit tests for `render_pr_summary.py` and `render_drift_report.py` covering clean plans, violations, drift exit codes `0`/`1`/`2`, truncation limits, and missing Infracost keys.
5. **Live Verification:**
   - Confirm `Deterministic Verification Gate` (including live `tflint --init && tflint --recursive` + Checkov + pytest) passes on all PRs.
   - Trigger `Terraform Plan (dev)` on a same-repo PR to verify the live sticky PR comment (Plan + Checkov + Infracost status).
   - Trigger `Drift Detection` via `workflow_dispatch` on `main` to verify live OIDC auth under `environment: dev` and clean exit code `0`.

## Target Files
- `docs/adr/ADR-0011-ci-compliance-finops-and-drift.md` (new — PR A)
- `docs/adr/INDEX.md` (updated — PR A)
- `specs/changes/ci-compliance-finops-and-drift.md` (new — PR A)
- `.tflint.hcl` (new — PR B)
- `infra/**` (only if TFLint surfaces lint findings to resolve cleanly — PR B)
- `scripts/ci/render_pr_summary.py` (new — PR B)
- `scripts/ci/render_drift_report.py` (new — PR B)
- `.github/workflows/terraform-plan-dev.yml` (updated — PR B)
- `.github/workflows/drift-detection.yml` (new — PR B)
- `tests/test_ci_terraform_plan_contract.py` (updated for ADR-0011 — PR B)
- `specs/capabilities/ci-compliance-finops-and-drift.md` (new — PR C)
- `specs/capabilities/ci-terraform-plan-workflow.md` (updated — PR C)
- `docs/SECURITY_CONTROLS.md` (updated — PR C)
- `tests/test_ci_compliance_and_drift_contract.py` (new — PR D)

## Invariants
1. **Fail-Closed Verification:** Adding `.tflint.hcl` must not weaken `scripts/verify.py`, Checkov, or `terraform test`; any TFLint warnings in existing HCL are fixed cleanly rather than suppressed.
2. **Fork-PR Safety & Read-Only CI:** Neither workflow ever uses `pull_request_target`, `terraform apply`, or `terraform destroy`. Same-repo fork guard remains enforced on `terraform-plan-dev.yml`.
3. **No Plan Artifact Leakage:** Ephemeral `tfplan.binary` / `tfplan.json` files stay strictly on the runner and are never uploaded via `actions/upload-artifact`.
4. **Graceful Optional Infracost:** Absence of `secrets.INFRACOST_API_KEY` never fails `terraform-plan-dev.yml`; presence automatically enables monthly cost breakdown & delta reporting.
5. **Lock-Safe Concurrency & Deduplicated Drift Issues:** Both workflows keep `cancel-in-progress: false` to protect S3 `.tflock` lockfiles. Drift runs never create duplicate open Issues for the same environment and auto-close when drift clears.
6. **Zero Hardcoded Identifiers & `$0.00/month` AWS Delta:** No AWS account IDs, ARNs, bucket names, or secrets in tracked files; zero new paid AWS resources provisioned.

## Verification
- Local pre-push checks: `pytest -q`, secret scan, JSON validation, and Python syntax/unit tests.
- CI checks: GitHub Actions `Deterministic Verification Gate` (including `TFLint Init` + `TFLint Recursive`), `Terraform Plan (dev)`, and manual `workflow_dispatch` on `Drift Detection`.

## Rollback Steps
1. Revert the implementation PR (or remove `.tflint.hcl`, `.github/workflows/drift-detection.yml`, and `scripts/ci/`, and restore `.github/workflows/terraform-plan-dev.yml` to its `ADR-0005`/`ADR-0010` revision).
2. No AWS infrastructure changes or Terraform state migrations are performed by this change, so rollback is purely Git-based with zero AWS cleanup required.
3. Append a superseding ADR in `docs/adr/INDEX.md` if permanently reversing `ADR-0011`.
