# Delta Plan: Guarded Aurora Serverless v2, ALB Weighted Target Groups & CodeDeploy ECS Modules

## Goal
Extend `platform-guardrails-aws` with three reusable, opinionated, Checkov-compliant Terraform modules for progressive canary delivery and serverless PostgreSQL workloads so downstream application repositories (such as `hardened-container-supply-chain`) consume them by Git tag without copy-pasting IaC.

## Target Files
- `specs/changes/guarded-aurora-alb-codedeploy.md` (this delta plan)
- `specs/capabilities/guarded-aurora-alb-codedeploy.md` (living capability baseline)
- `docs/adr/ADR-0014-guarded-aurora-alb-codedeploy.md`
- `docs/adr/INDEX.md` (append ADR-0014)
- `infra/modules/guarded-aurora-postgres/{versions,variables,main,outputs}.tf`
- `infra/modules/guarded-alb/{versions,variables,main,outputs}.tf`
- `infra/modules/guarded-codedeploy-ecs/{versions,variables,main,outputs}.tf`
- `tests/test_guarded_delivery_and_aurora_contract.py`
- `README.md`

## Invariants
1. `guarded-aurora-postgres` enforces `storage_encrypted = true`, `manage_master_user_password = true` (zero plaintext passwords in state), `publicly_accessible = false`, `rds.force_ssl = 1`, `iam_database_authentication_enabled = true`, `backup_retention_period >= 7`, and `serverlessv2_scaling_configuration` defaulting to `min_capacity = 0` (`seconds_until_auto_pause = 300`).
2. `guarded-alb` enforces `drop_invalid_header_fields = true`, creates IP-type `blue` and `green` target groups with `/healthz` health checks, enforces `ELBSecurityPolicy-TLS13-1-2-2021-06` when HTTPS is enabled, and provisions CloudWatch Alarms for target 5xx errors and p99 latency.
3. `guarded-codedeploy-ecs` enforces `auto_rollback_configuration.enabled = true` on `DEPLOYMENT_FAILURE`, `DEPLOYMENT_STOP_ON_ALARM`, and `DEPLOYMENT_STOP_ON_REQUEST`, defaults to `CodeDeployDefault.ECSCanary10Percent5Minutes`, and uses confused-deputy `aws:SourceAccount` IAM trust conditions.
4. All modules pin `required_version = "~> 1.9"` and `hashicorp/aws ~> 5.0`, pass `terraform fmt`, `terraform validate`, `tflint --recursive`, `checkov`, and `pytest`.

## Rollback Steps
1. Close the draft PR or revert the commit on `main`.
2. Remove the three new module directories, ADR-0014, specs, and contract test file, and restore `docs/adr/INDEX.md` and `README.md`.
