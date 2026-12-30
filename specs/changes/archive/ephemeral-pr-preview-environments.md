# Change Plan: Automated Ephemeral PR Preview Environments & Janitor (ADR-0012)

## Objective
Implement `ADR-0012` end-to-end inside the isolated `preview` AWS Organizations member account (`Sandbox` OU) at `$0.00/month` idle cost:
1. Provision account singletons (`aws-security-baseline` + `github-actions-preview-deployer` OIDC role with `preview-pr-*` scoped IAM) in `infra/envs/preview-bootstrap/`.
2. Create the per-PR ephemeral stack (`infra/envs/preview/`) composing `guarded-vpc`, `guarded-security-group`, `guarded-ecr-repo` (`force_delete = true`), and `guarded-ecs-fargate` (`desired_count = 0`, 7-day logs) with deterministic `/22` CIDR isolation.
3. Automate opt-in `preview` label deployment, guaranteed auto-destroy on PR unlabel/close (`.github/workflows/preview-environment.yml`), and daily orphan/TTL sweeping (`.github/workflows/preview-janitor.yml`) backed by unit-tested Python helpers in `scripts/ci/`.

## Planned Delivery Sequence
1. **PR A (this PR — Docs & Plan):** Add `ADR-0012`, register it in `docs/adr/INDEX.md`, and commit this change plan.
2. **PR B (Implementation):**
   - `infra/envs/preview-bootstrap/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `backend.tfbackend.example`, `terraform.tfvars.example`).
   - `infra/envs/preview/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `backend.tfbackend.example`, `terraform.tfvars.example`).
   - `infra/envs/bootstrap/terraform.tfvars.example` (document `preview` entry in `workload_state_principals` with `state_key = "previews/*"` and `allow_state_write = true`).
   - `scripts/ci/render_preview_comment.py` (deterministic sticky PR comment renderer for deployed/destroyed/janitor states).
   - `scripts/ci/preview_janitor.py` (deterministic staleness & TTL classifier for S3 preview state keys vs GitHub PR metadata).
   - `.github/workflows/preview-environment.yml` (opt-in `preview` label deploy + guaranteed auto-destroy on unlabel/close).
   - `.github/workflows/preview-janitor.yml` (daily scheduled orphan sweeper + `workflow_dispatch` dry-run/force sweep).
3. **PR C (Living Capability Baseline, Security Controls & README):**
   - `specs/capabilities/ephemeral-pr-preview-environments.md`
   - `docs/SECURITY_CONTROLS.md` (record Phase 8 Ephemeral PR Previews controls)
   - `README.md` (update multi-account architecture, workflows, root stacks, and roadmap per project convention)
4. **PR D (Automated Contract & Unit Tests):**
   - `tests/test_ephemeral_preview_contract.py` covering `preview-bootstrap`, `preview`, IAM prefix/service-condition boundaries, both workflows, and full unit tests for `render_preview_comment.py` and `preview_janitor.py`.
5. **Live AWS Verification:**
   - Apply `infra/envs/bootstrap` (`preview` cross-account state grant) and `infra/envs/preview-bootstrap` into the `preview` member account, and set `PREVIEW_OIDC_ROLE_ARN` in GitHub Actions variables.
   - Verify a live end-to-end PR preview deploy (via `preview` label or `workflow_dispatch`) -> sticky PR comment -> automatic destroy -> clean S3 state removal -> live `preview-janitor` dry-run check!

## Target Files
- `docs/adr/ADR-0012-ephemeral-pr-preview-environments.md` (new — PR A)
- `docs/adr/INDEX.md` (updated — PR A)
- `specs/changes/ephemeral-pr-preview-environments.md` (new — PR A)
- `infra/envs/preview-bootstrap/*` (new — PR B)
- `infra/envs/preview/*` (new — PR B)
- `infra/envs/bootstrap/terraform.tfvars.example` (updated — PR B)
- `scripts/ci/render_preview_comment.py` (new — PR B)
- `scripts/ci/preview_janitor.py` (new — PR B)
- `.github/workflows/preview-environment.yml` (new — PR B)
- `.github/workflows/preview-janitor.yml` (new — PR B)
- `specs/capabilities/ephemeral-pr-preview-environments.md` (new — PR C)
- `docs/SECURITY_CONTROLS.md` (updated — PR C)
- `README.md` (updated — PR C)
- `tests/test_ephemeral_preview_contract.py` (new — PR D)

## Invariants
1. **Strict Account & Prefix Isolation:** `github-actions-preview-deployer` can only touch `previews/*` S3 state keys and `preview-pr-*` IAM/ECR/ECS/Log resources inside the `preview` Sandbox OU account, with `iam:PassRole` conditioned on `ecs-tasks.amazonaws.com`.
2. **Fork-PR Safety & Environment-Only OIDC:** Never uses `pull_request_target`; enforces same-repo fork guard and binds OIDC exclusively to `environment: preview`.
3. **No `-auto-approve` & Zero Plan Artifact Leakage:** Applies saved `$RUNNER_TEMP/*.tfplan` files only, purges them in `if: always()`, and never uploads plan artifacts.
4. **Zero Cost Leakage:** `$0.00/mo` baseline (`desired_count = 0`, `force_delete = true` on ECR, no NAT Gateway/Interface Endpoints/Flow Logs, backed by `SandboxCostAndScopeGuardrail` SCP) plus guaranteed event-driven destroy and 72-hour daily janitor sweep.
5. **Fail-Closed Verification:** All 8 root stacks pass `terraform fmt`/`init`/`validate`, `tflint --recursive`, `checkov`, and `pytest`.

## Verification
- Local pre-push checks: `pytest -q`, secret scan, JSON config validation, `bash -n`, `node --check`, and HCL alignment checks.
- CI checks: `Deterministic Verification Gate` (TFLint + Checkov + pytest + all 8 Terraform roots) plus live end-to-end preview deploy, auto-destroy, and janitor verification.

## Rollback Steps
1. Destroy any active PR preview stacks (`preview-janitor.yml` or `preview-environment.yml` `destroy`), then destroy `infra/envs/preview-bootstrap` if retiring the preview capability completely, and remove the `preview` entry from `bootstrap`'s `workload_state_principals`.
2. Revert the PRs in Git and append a superseding ADR in `docs/adr/INDEX.md` if permanently reversing `ADR-0012`.
