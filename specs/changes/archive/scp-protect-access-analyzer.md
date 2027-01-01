# Change Plan: Protect IAM Access Analyzer in `org-scp-guardrails` SCP

- **Slug:** `scp-protect-access-analyzer`
- **ADR:** Conforms to [ADR-0006](../../docs/adr/ADR-0006-aws-organizations-landing-zone.md) (Multi-Account AWS Organizations Topology & SCP Guardrails); no new ADR required.

## Goal
Add `access-analyzer:DeleteAnalyzer` to the `DenyDisableCoreSecurityControls` statement in `infra/modules/org-scp-guardrails/main.tf` so member accounts cannot disable IAM Access Analyzer deployed by `aws-security-baseline`.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/scp-protect-access-analyzer.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `infra/modules/org-scp-guardrails/main.tf` (add `"access-analyzer:DeleteAnalyzer"` to `DenyDisableCoreSecurityControls`)
  - `infra/modules/org-scp-guardrails/tests/*.tftest.hcl` (assert `access-analyzer:DeleteAnalyzer` is denied by `ProtectSecurityBaselineControls`)
  - `tests/test_aws_organizations_contract.py` (assert `"access-analyzer:DeleteAnalyzer"` in `org-scp-guardrails/main.tf`)
- **Phase 3 — Higher-Scope Tests:**
  - **N/A** — SCP policy document action membership is verified deterministically by native offline `terraform test` (`*.tftest.hcl`) in `verify.yml` and the Phase 2 contract test. Explicit approval of this N/A is requested in Phase 1.
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/aws-organizations-landing-zone.md` (note `access-analyzer:DeleteAnalyzer` under `ProtectSecurityBaselineControls`)
  - Archive `specs/changes/scp-protect-access-analyzer.md` -> `specs/changes/archive/scp-protect-access-analyzer.md`

## Invariants
1. `ProtectSecurityBaselineControls` SCP explicitly denies `access-analyzer:DeleteAnalyzer` alongside CloudTrail, GuardDuty, Config, Security Hub, EBS encryption, and S3 Public Access Block.
2. SCP policy size stays well under AWS's 5,120-character limit.
3. `python3 scripts/verify.py` (including offline `terraform test`, TFLint, and Checkov) passes cleanly.

## Rollback Steps
1. Revert Phase 2 and Phase 4 commits via `git revert <sha>`.
2. Re-run `python3 scripts/verify.py`.
