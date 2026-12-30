# ADR-0016: CI Workflow Supply-Chain Hardening, Hygiene, and Opt-Out of Generic Starter `terraform.yml`

- **Status:** Accepted
- **Date:** 2026-12-30

## Context
During the `agent-harness` `v0.12.0` sync, an audit of `.github/workflows/` revealed three conformance gaps:
1. `.github/workflows/higher-scope-tests.yml` (protected under `_skip_if_exists`) remained on an older `v0.5.0` template missing `timeout-minutes: 10`, PR `concurrency` cancellation, `persist-credentials: false`, `~/.cache/pip` caching, `pyyaml==6.0.2`, and `VERIFY_STRICT_TOOLS: "true"`.
2. Five repository-specific workflows (`drift-detection.yml`, `oidc-e2e-test.yml`, `preview-environment.yml`, `preview-janitor.yml`, `terraform-plan-dev.yml`) used 24 mutable floating action tags (e.g., `@v7`, `@v6.3.3`, `@v4`, `@v9`, `@v5`) instead of immutable 40-character commit SHAs, omitted `timeout-minutes`, and omitted `persist-credentials: false` on `actions/checkout` steps (`oidc-e2e-test.yml` also lacked `concurrency`).
3. Copier rendered the generic opt-in starter `.github/workflows/terraform.yml` because no file with that exact name existed, duplicating the repository's specialized `terraform-plan-dev.yml` and `drift-detection.yml` workflows.

## Decision
1. Bring `.github/workflows/higher-scope-tests.yml` into full lockstep with `agent-harness` `v0.12.0` (`timeout-minutes: 10`, PR `concurrency`, `persist-credentials: false`, SHA-pinned actions, `~/.cache/pip` cache, `pyyaml==6.0.2`, `VERIFY_STRICT_TOOLS: "true"`).
2. Harden all five repository-specific workflows so every `uses:` action reference is pinned to a full 40-character commit SHA (with version comment), every `actions/checkout` step sets `persist-credentials: false`, every job sets `timeout-minutes`, and every workflow defines appropriate `concurrency`.
3. Delete the duplicate starter `.github/workflows/terraform.yml` and retain the repository's dedicated `terraform-plan-dev.yml` and `drift-detection.yml` workflows as the canonical Terraform CI surface.

## Consequences
- **Positive:** Eliminates tag-mutability supply-chain risk across all GitHub Actions workflows, prevents runaway billing from hung runners, prevents credential leakage from `.git/config` after checkout, and removes duplicate workflow execution on PRs and schedules.
- **Trade-offs:** Future `agent-harness` releases that modify `terraform.yml.jinja` may surface a delete/modify conflict during `copier update`; this is explicitly accepted until/unless the template adds a dedicated opt-out variable.
