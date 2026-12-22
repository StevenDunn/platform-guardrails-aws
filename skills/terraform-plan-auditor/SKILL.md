---
name: terraform-plan-auditor
description: Deterministically audit resolved Terraform plan JSON (`terraform show -json tfplan`) for destructive replacements, overly broad security group CIDRs, IAM wildcards and broad trust policies, public S3 or disabled security baselines, and unexpected idle-cost resources. Use before approving any Terraform plan, debugging CI plan risk findings, or reviewing infrastructure pull requests.
---

# Terraform Plan Auditor Workflow

## Purpose
Static HCL scanners (`tflint`, `checkov`) inspect `.tf` source files before variable resolution, `for_each`/`count` expansion, and live state comparison. Use this skill to inspect the **resolved** Terraform execution plan (`terraform show -json tfplan`) deterministically with `scripts/audit_plan.py`.

## Non-Negotiable Safety Rules
- **Never apply or destroy unapproved plans:** This skill is strictly read-only. Never invoke `terraform apply -auto-approve` or `terraform destroy -auto-approve`.
- **Keep plan JSON ephemeral:** Write `tfplan.binary` and `tfplan.json` to a temporary directory outside the Git working tree (or delete them immediately after auditing) and never commit or upload them as CI artifacts.
- **Never echo secret values:** Report findings using rule IDs, resource addresses, and structural attributes only — never print raw secret or environment variable values from plan JSON.

## Execution Workflow
1. **Generate a saved plan and export JSON:**
   ```bash
   terraform -chdir=infra/envs/<env> plan -input=false -no-color -out=/tmp/tfplan.binary
   terraform -chdir=infra/envs/<env> show -json /tmp/tfplan.binary > /tmp/tfplan.json
   ```
2. **Run the deterministic auditor:**
   ```bash
   python3 skills/terraform-plan-auditor/scripts/audit_plan.py \
     --plan-json /tmp/tfplan.json \
     --format markdown \
     --fail-on high
   ```
   - Exit code `0`: no findings at or above the `--fail-on` severity threshold.
   - Exit code `2`: one or more findings met or exceeded `--fail-on` (`critical`, `high`, or `medium`).
   - Use `--format json --output <path>` for machine-readable CI consumption.
3. **Clean up ephemeral plan files:**
   ```bash
   rm -f /tmp/tfplan.binary /tmp/tfplan.json
   ```

## Rule Catalog (`TPA-001`–`TPA-010`)

| Rule ID | Severity | What It Flags | Standard Remediation |
| :--- | :--- | :--- | :--- |
| `TPA-001` | `CRITICAL` | Destroy or forced replacement of stateful/foundational resources (`aws_s3_bucket`, `aws_kms_key`, `aws_vpc`, `aws_cloudtrail`, `aws_ecr_repository`, `aws_iam_openid_connect_provider`, `aws_db_instance`, `aws_rds_cluster`, `aws_organizations_*`) | Confirm whether replacement is intentional; use `moved {}` blocks, `lifecycle { prevent_destroy = true }`, or blue/green migration rather than in-place recreation. |
| `TPA-002` | `HIGH` | Destroy or forced replacement of any other resource | Verify whether replacement causes downtime or transient disruption (e.g., security group or ECS task replacement). |
| `TPA-003` | `CRITICAL` | Public CIDR (`0.0.0.0/0` or `::/0`) ingress on sensitive management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`) or all protocols (`-1`) | Restrict ingress to a private VPC CIDR, source security group ID, or AWS prefix list. |
| `TPA-004` | `HIGH` / `MEDIUM` | Public CIDR ingress on non-web ports (outside `80`/`443`), or unrestricted all-protocol (`-1`) public egress | Scope ingress to internal CIDRs/SGs (or explicit `80`/`443` via `allow_public_web_ingress = true` on public load balancers) and narrow egress to required ports/destinations. |
| `TPA-005` | `CRITICAL` | `Allow` IAM policy statement with `Action: "*"`, `iam:*`, or `sts:*`, or wildcard `Principal: "*"` in an IAM `AssumeRole` trust policy | Replace wildcards with explicit least-privilege actions and pin OIDC/IAM trust policies to exact repository/account ARNs and conditions. |
| `TPA-006` | `HIGH` | `Allow` IAM policy statement with `<service>:*` wildcard action (explicit `Deny` guardrails are ignored) | Enumerate the minimal required `Get*`/`List*`/`Describe*` or scoped write actions explicitly. |
| `TPA-007` | `CRITICAL` | Planned creation or update of static `aws_iam_access_key` | Remove static IAM keys and authenticate exclusively via GitHub Actions OIDC (`github-oidc-role`). |
| `TPA-008` | `CRITICAL` | Disabled S3 Public Access Block flags or public S3 bucket ACL (`public-read`, `public-read-write`, `authenticated-read`) | Enforce all four S3 Public Access Block flags as `true` and use `BucketOwnerEnforced` (`guarded-s3-bucket`). |
| `TPA-009` | `HIGH` | Disabled KMS key rotation, disabled CloudTrail logging/log-file validation, or disabled default EBS encryption | Enable automatic rotation (`guarded-kms-key`), keep CloudTrail logging & validation enabled, and keep default EBS encryption enabled. |
| `TPA-010` | `MEDIUM` | Planned creation or enablement of recurring paid AWS resources (`aws_nat_gateway`, Interface `aws_vpc_endpoint`, GuardDuty, Security Hub, AWS Config, RDS, EKS, ALB, Fargate `desired_count > 0`, or new KMS CMK) | Confirm cost impact in Infracost and keep paid toggles disabled in idle dev/staging/preview stacks. |

## Reporting Format for Reviews
When reporting audit results to the user:
1. Lead with severity counts (`CRITICAL`, `HIGH`, `MEDIUM`).
2. List every `CRITICAL` and `HIGH` finding with its `rule_id`, exact Terraform `address`, and concrete fix.
3. Highlight `TPA-010` cost-shock resources alongside the Infracost monthly delta estimate.
