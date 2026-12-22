# ADR-0013: Deterministic `terraform-plan-auditor` AI Skill & PR Plan Risk Gate

- **Status:** Accepted
- **Date:** 2026-12-22
- **Deciders:** Steven Dunn

## Context
Static Terraform linters and policy scanners (`tflint`, `checkov`) inspect HCL source files prior to variable resolution, `count`/`for_each` expansion, dynamic `jsonencode(...)` policy evaluation, and live state diffing (`prior_state` vs. `planned_values`). As a result, four high-impact risk classes only become fully visible inside the resolved `terraform show -json <tfplan>` artifact:

1. **Destructive Replacements:** State-dependent forced replacements (`["delete", "create"]` / `["create", "delete"]`) or deletions (`["delete"]`) of stateful or foundational resources (S3 buckets, KMS keys, VPCs, CloudTrail trails, ECR repositories, IAM OIDC providers, RDS instances).
2. **Resolved Network Exposure:** Dynamically constructed security group rules that resolve to `0.0.0.0/0` or `::/0` on management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`) or all-protocols (`-1`).
3. **Resolved IAM Escalations & Static Keys:** Rendered IAM policy JSON containing `Allow` statements with `Action: "*"`, `<service>:*` wildcards, overly broad `AssumeRole` trust principals (`"*"`), or `aws_iam_access_key` creation.
4. **Idle Cost-Shock Resources:** Planned creation or scaling of recurring paid AWS services (`aws_nat_gateway`, Interface `aws_vpc_endpoint`, GuardDuty, Security Hub, AWS Config, RDS, EKS, ALB, `aws_ecs_service` with `desired_count > 0`, or new KMS CMKs) that break the repository's `$0.00/month` idle workload guardrail.

## Decision
Author a progressive-disclosure AI skill (`skills/terraform-plan-auditor/`) backed by a deterministic, zero-external-dependency Python plan analyzer and integrate it directly into our unified sticky PR summary workflow:

### 1. Progressive-Disclosure Skill (`skills/terraform-plan-auditor/SKILL.md`)
- Follows the repository's `agentskills.io` skill contract (matching `skills/terraform-guardrails/SKILL.md`), keeping detailed plan-audit workflows out of root `AGENTS.md` context until a task involves reviewing or auditing Terraform plans.
- Instructs agents to always run `scripts/audit_plan.py` deterministically against `terraform show -json <tfplan>` rather than eyeballing raw plan text, summarize findings by severity (`CRITICAL`, `HIGH`, `MEDIUM`), and propose least-privilege or non-destructive remediations without ever running `-auto-approve`.

### 2. Deterministic Plan JSON Analyzer (`skills/terraform-plan-auditor/scripts/audit_plan.py`)
- Pure Python 3.12 standard-library CLI and importable module consuming `terraform show -json` files (`--plan-json`), emitting `json`, `markdown`, or `text` reports (`--format`, `--output`), and supporting configurable fail-closed thresholds (`--fail-on none|critical|high|medium`).
- Evaluates five structured rule families (`TPA-001`–`TPA-010`) strictly from structural plan fields (never printing secret values or arbitrary environment/secret maps):
  - **Destructive Changes:** `TPA-001` (`CRITICAL`, stateful/foundational destroy or replace) and `TPA-002` (`HIGH`, non-stateful destroy or replace).
  - **Security Group Exposure:** `TPA-003` (`CRITICAL`, public `0.0.0.0/0` or `::/0` ingress on management/data ports or all protocols `-1`) and `TPA-004` (`HIGH` public ingress on non-web ports outside `80`/`443`; `MEDIUM` unrestricted all-protocol public egress).
  - **IAM Least Privilege & Static Credentials:** `TPA-005` (`CRITICAL`, `Allow` `Action: "*"` / `iam:*` / `sts:*` or `Principal: "*"` on an `AssumeRole` trust policy), `TPA-006` (`HIGH`, `Allow` `<service>:*` wildcard actions while ignoring explicit `Deny` guardrail statements), and `TPA-007` (`CRITICAL`, static `aws_iam_access_key` creation).
  - **Storage & Security Baseline Integrity:** `TPA-008` (`CRITICAL`, disabled S3 Public Access Block flags or public S3 ACLs) and `TPA-009` (`HIGH`, disabled KMS rotation, disabled CloudTrail logging/validation, or disabled default EBS encryption).
  - **FinOps Cost-Shock Guardrails:** `TPA-010` (`MEDIUM`, planned creation/enablement of recurring paid AWS resources such as NAT Gateways, Interface Endpoints, GuardDuty, Security Hub, AWS Config, RDS, EKS, ALB, Fargate `desired_count > 0`, or additional KMS CMKs).

### 3. CI Sticky PR Comment Integration (`.github/workflows/terraform-plan-dev.yml` & `scripts/ci/render_pr_summary.py`)
- When `terraform-plan-dev.yml` generates an ephemeral `$RUNNER_TEMP/tfplan.json`, automatically run `skills/terraform-plan-auditor/scripts/audit_plan.py --plan-json "$RUNNER_TEMP/tfplan.json" --format json --output "$RUNNER_TEMP/plan-audit.json" --fail-on none`.
- Extend `scripts/ci/render_pr_summary.py` to render a **`Plan Risk Audit`** row in the top-level summary table and a compact findings table (`Rule`, `Severity`, `Resource`, `Message`) whenever findings exist (or `Pass (no planned changes to audit)` on zero-change plans).
- Enforce fail-closed CI blocking in `Enforce fail-closed gates` whenever `CRITICAL` findings (`critical_count > 0`) are detected, while surfacing `HIGH` and `MEDIUM` findings prominently for human review so intentional, approved changes (e.g., an approved resource replacement or opt-in cost toggle) remain reviewable without needing bypass hacks.
- Purge `$RUNNER_TEMP/plan-audit.json` alongside `$RUNNER_TEMP/tfplan.binary` and `$RUNNER_TEMP/tfplan.json` in `if: always()`.

## Consequences
- **Positive:**
  - Closes the gap between static HCL checks (`tflint`/`checkov`) and live state diffs by inspecting resolved plan JSON deterministically.
  - Both AI agents (locally via `SKILL.md`) and human PR reviewers (automatically in GitHub sticky PR comments) share the exact same deterministic rule engine and rule IDs.
  - Zero external Python dependencies, `$0.00/month` AWS cost, and millisecond runtime.
- **Negative:**
  - Intentional destructive changes to foundational resources (`TPA-001`, `CRITICAL`) will fail the `Terraform Plan (dev)` CI gate by design until explicitly reviewed and applied by a human operator (intentional safety friction).
- **Alternatives Rejected:**
  - *LLM-only plan review without a deterministic analyzer:* Non-deterministic, slower, requires external API keys in CI, and prone to missing subtle JSON fields. Pairing a deterministic Python analyzer with `SKILL.md` gives 100% reproducible signal for both CI and agents.
  - *Adding a third-party SaaS policy engine:* Adds vendor lock-in and credential overhead; a self-contained standard-library analyzer is transparent, unit-testable, and zero-cost.
