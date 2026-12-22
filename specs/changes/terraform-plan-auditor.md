# Change Plan: `terraform-plan-auditor` AI Skill & PR Plan Risk Gate (ADR-0013)

## Objective
Implement `ADR-0013` by authoring a progressive-disclosure `skills/terraform-plan-auditor/` AI skill backed by a deterministic Python `terraform show -json tfplan` analyzer (`TPA-001`–`TPA-010`) and wiring it into `.github/workflows/terraform-plan-dev.yml` and `scripts/ci/render_pr_summary.py`.

## Planned Delivery Sequence
1. **PR A (this PR — Docs & Plan):** Add `ADR-0013`, register it in `docs/adr/INDEX.md`, and commit this change plan.
2. **PR B (Implementation):**
   - `skills/terraform-plan-auditor/SKILL.md`: progressive-disclosure skill instructions for AI coding agents.
   - `skills/terraform-plan-auditor/scripts/audit_plan.py`: deterministic Python 3.12 plan-JSON analyzer covering destructive changes (`TPA-001`/`TPA-002`), security group public CIDRs (`TPA-003`/`TPA-004`), IAM wildcards/broad trusts/static keys (`TPA-005`/`TPA-006`/`TPA-007`), S3/KMS/CloudTrail/EBS baseline regressions (`TPA-008`/`TPA-009`), and FinOps idle cost-shock resources (`TPA-010`).
   - `scripts/ci/render_pr_summary.py`: add `Plan Risk Audit` table row and findings section.
   - `.github/workflows/terraform-plan-dev.yml`: run `audit_plan.py` against ephemeral `$RUNNER_TEMP/tfplan.json`, pass results to `render_pr_summary.py`, fail closed on `CRITICAL` findings, and purge `$RUNNER_TEMP/plan-audit.json` in `if: always()`.
3. **PR C (Living Capability Baseline, Security Controls & Final README Update):**
   - `specs/capabilities/terraform-plan-auditor.md`
   - `docs/SECURITY_CONTROLS.md` (record Phase 9 AI Plan Auditor controls as implemented)
   - `README.md` (final update reflecting all completed core phases, skills, workflows, and tests)
4. **PR D (Automated Unit & Contract Tests):**
   - `tests/test_terraform_plan_auditor.py` with comprehensive fixture-driven unit tests for every rule (`TPA-001`–`TPA-010`), explicit `Deny`-statement non-false-positive verification, CLI exit codes (`--fail-on`), PR summary integration, and `SKILL.md` / workflow contract checks.

## Target Files
- `docs/adr/ADR-0013-terraform-plan-auditor-skill.md` (new — PR A)
- `docs/adr/INDEX.md` (updated — PR A)
- `specs/changes/terraform-plan-auditor.md` (new — PR A)
- `skills/terraform-plan-auditor/SKILL.md` (new — PR B)
- `skills/terraform-plan-auditor/scripts/audit_plan.py` (new — PR B)
- `scripts/ci/render_pr_summary.py` (updated — PR B)
- `.github/workflows/terraform-plan-dev.yml` (updated — PR B)
- `specs/capabilities/terraform-plan-auditor.md` (new — PR C)
- `docs/SECURITY_CONTROLS.md` (updated — PR C)
- `README.md` (updated — PR C)
- `tests/test_terraform_plan_auditor.py` (new — PR D)

## Invariants
1. **Zero Secret Leakage:** `audit_plan.py` inspects structural plan fields only and never prints raw secret/environment variable values.
2. **Zero False Positives on Explicit `Deny` Guardrails:** Explicit `Deny` IAM/bucket/SCP statements (such as `DenyInsecureTransport` with `s3:*`) must never be flagged as IAM wildcard findings.
3. **Fail-Closed Critical Gate:** `CRITICAL` findings fail `Terraform Plan (dev)` in CI while `HIGH`/`MEDIUM` findings render clearly in the sticky PR comment for human review.
4. **Zero External Dependencies & `$0.00/mo` Cost:** Pure Python 3.12 standard library; zero new AWS resources.

## Verification
- Local pre-push checks: `py_compile`, `bash -n`, `node --check`, secret scan, JSON validation, and `pytest -q`.
- CI checks: `Deterministic Verification Gate` + live `Terraform Plan (dev)` posting the updated 4-gate sticky PR summary comment (Plan + Checkov + Infracost + Plan Risk Audit).

## Rollback Steps
- Revert the PRs in Git; no AWS resources or Terraform state are modified by this phase.
- Append a superseding ADR in `docs/adr/INDEX.md` if permanently reversing `ADR-0013`.
