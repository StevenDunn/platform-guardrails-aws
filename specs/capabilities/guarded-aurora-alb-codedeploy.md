# Capability Baseline: Guarded Aurora Serverless v2, Weighted ALB & CodeDeploy ECS

## Summary
Three reusable guarded Terraform modules (`ADR-0014`) extending `platform-guardrails-aws` to cover serverless PostgreSQL, blue/green weighted ALB traffic shifting with SLO alarms, and AWS CodeDeploy ECS canary delivery.

## Active Guarantees
- **`infra/modules/guarded-aurora-postgres`:**
  - `aurora-postgresql` Serverless v2 defaulting to `min_capacity = 0`, `max_capacity = 1`, `seconds_until_auto_pause = 300`.
  - Hardcoded `storage_encrypted = true`, `manage_master_user_password = true`, `publicly_accessible = false`, `iam_database_authentication_enabled = true`, `backup_retention_period >= 7`, `rds.force_ssl = 1`, and PostgreSQL CloudWatch log exports.
- **`infra/modules/guarded-alb`:**
  - `drop_invalid_header_fields = true`, IP-type `blue` and `green` target groups (`/healthz`), `ELBSecurityPolicy-TLS13-1-2-2021-06` HTTPS listener with port-80 redirect when `certificate_arn` is set, and CloudWatch Alarms for target 5xx errors and p99 response time.
- **`infra/modules/guarded-codedeploy-ecs`:**
  - Confused-deputy-protected IAM role (`aws:SourceAccount`), `CodeDeployDefault.ECSCanary10Percent5Minutes` default, mandatory `auto_rollback_configuration` (`DEPLOYMENT_FAILURE`, `DEPLOYMENT_STOP_ON_ALARM`, `DEPLOYMENT_STOP_ON_REQUEST`), CloudWatch Alarm rollback wiring, and 5-minute old-task termination.
