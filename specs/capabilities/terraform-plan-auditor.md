# Capability Baseline: Deterministic `terraform-plan-auditor` AI Skill & PR Plan Risk Gate

- **Status:** Active (verified live in 4-gate sticky PR summary comment; merged on `main`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0005](../../docs/adr/ADR-0005-ci-terraform-plan-workflow.md), [ADR-0011](../../docs/adr/ADR-0011-ci-compliance-finops-and-drift.md), [ADR-0013](../../docs/adr/ADR-0013-terraform-plan-auditor-skill.md)
- **Implementation:**
  - Progressive-disclosure AI skill: `skills/terraform-plan-auditor/SKILL.md`
  - Deterministic Python analyzer: `skills/terraform-plan-auditor/scripts/audit_plan.py`
  - CI integrations: `.github/workflows/terraform-plan-dev.yml`, `scripts/ci/render_pr_summary.py`, `.github/workflows/preview-environment.yml`

## Purpose
Provide both AI coding agents and GitHub Actions reviewers with a single deterministic, zero-dependency analyzer for resolved `terraform show -json <tfplan>` outputs — catching state-dependent destructive replacements, resolved overly broad security group CIDRs, IAM wildcard/trust escalations, S3/KMS/CloudTrail/EBS baseline regressions, and unexpected recurring paid AWS resources before merge or apply.

## Rule Catalog (`TPA-001`–`TPA-010`)

| Rule ID | Severity | Scope |
| :--- | :--- | :--- |
| `TPA-001` | `CRITICAL` | Destroy or forced replacement of stateful/foundational resources (`aws_s3_bucket`, `aws_kms_key`, `aws_vpc`, `aws_cloudtrail`, `aws_ecr_repository`, `aws_iam_openid_connect_provider`, `aws_db_instance`, `aws_rds_cluster`, `aws_organizations_*`) |
| `TPA-002` | `HIGH` | Destroy or forced replacement of any other resource |
| `TPA-003` | `CRITICAL` | Public CIDR (`0.0.0.0/0`, `::/0`) ingress on management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`) or all protocols (`-1`/`all`) across standalone, legacy, and inline security group rules |
| `TPA-004` | `HIGH` / `MEDIUM` | Public ingress on non-web ports (outside `80`/`443`), or unrestricted all-protocol public egress |
| `TPA-005` | `CRITICAL` | `Allow` IAM policy statements with `Action: "*"`, `iam:*`, or `sts:*`, or wildcard `Principal: "*"` in an `AssumeRole` trust policy |
| `TPA-006` | `HIGH` | `Allow` IAM policy statements with `<service>:*` wildcards (explicit `Deny` guardrail statements such as `DenyInsecureTransport` are cleanly ignored) |
| `TPA-007` | `CRITICAL` | Planned static `aws_iam_access_key` creation or modification |
| `TPA-008` | `CRITICAL` | Disabled S3 Public Access Block flags (bucket or account level) or public S3 bucket ACLs |
| `TPA-009` | `HIGH` | Disabled KMS key rotation, disabled CloudTrail logging/log-file validation, or disabled default EBS encryption |
| `TPA-010` | `MEDIUM` | Planned creation or enablement of recurring paid AWS resources (NAT Gateways, Interface VPC Endpoints, GuardDuty, Security Hub, AWS Config, RDS, EKS, ALB, Fargate `desired_count > 0`, or new KMS CMKs) |

## CLI & CI Integration Contract
- **Local / Agent Invocation:**
  `python3 skills/terraform-plan-auditor/scripts/audit_plan.py --plan-json <path> --format markdown --fail-on high`
  - Exits `0` when clean (below threshold), `2` when any finding meets/exceeds `--fail-on`, `1` on invalid input.
- **GitHub Actions Integration (`.github/workflows/terraform-plan-dev.yml`):**
  - Runs automatically whenever `$RUNNER_TEMP/tfplan.json` is generated.
  - Feeds `$RUNNER_TEMP/plan-audit.json` into `scripts/ci/render_pr_summary.py`, populating the 4th **`Plan Risk Audit`** gate row and findings table inside the sticky PR comment.
  - Fails closed in `Enforce fail-closed gates` whenever `critical_count > 0`, while surfacing `HIGH`/`MEDIUM` findings for human review.
  - Purges `$RUNNER_TEMP/plan-audit.json` alongside `$RUNNER_TEMP/tfplan.binary` and `$RUNNER_TEMP/tfplan.json` in `if: always()`.
- **Ephemeral Preview Integration (`.github/workflows/preview-environment.yml`):**
  - Converts `${RUNNER_TEMP}/preview.tfplan` to `${RUNNER_TEMP}/preview.tfplan.json` via `terraform show -json` and runs `audit_plan.py --plan-json "${PLAN_JSON}" --format text --fail-on critical` strictly before `terraform apply`.
  - Fails closed before mutating the `preview` account whenever any `CRITICAL` finding is detected, and purges `${RUNNER_TEMP}/preview.tfplan` and `${RUNNER_TEMP}/preview.tfplan.json` in `if: always()` without uploading artifacts.

## Security Invariants
1. **Strictly read-only:** Never modifies AWS infrastructure or Terraform state.
2. **Zero secret leakage:** Inspects structural plan attributes only and never logs environment/secret values.
3. **Zero false positives on `Deny` guardrails:** Explicit `Deny` policy statements and pure resource deletions are never misclassified as escalations or cost increases.
4. **Zero external dependencies & `$0.00/mo` cost:** Standard-library Python 3.12 only.
