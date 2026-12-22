# ADR-0014: Guarded Aurora Serverless v2 PostgreSQL, Weighted ALB & CodeDeploy ECS Canary Modules

- **Status:** Accepted
- **Date:** 2026-12-22
- **Deciders:** Steven Dunn

## Context
Downstream application repositories (starting with `hardened-container-supply-chain`) require managed PostgreSQL with scale-to-zero idle cost, an Application Load Balancer with blue/green weighted target groups and SLO alarms, and AWS CodeDeploy for ECS canary progressive delivery. Keeping these security baselines inside `platform-guardrails-aws` ensures every downstream app consumes centrally audited, Checkov- and TFLint-verified modules via SemVer tags (`v1.1.0+`).

## Decision
1. **`infra/modules/guarded-aurora-postgres`:**
   - Provisions an `aurora-postgresql` Serverless v2 cluster (`min_capacity = 0`, `max_capacity = 1`, `seconds_until_auto_pause = 300`) inside isolated private data subnets (`db_subnet_group_name`).
   - Hardcodes `storage_encrypted = true`, `manage_master_user_password = true` (AWS Secrets Manager managed password — zero plaintext credentials in Terraform state), `publicly_accessible = false`, `iam_database_authentication_enabled = true`, `backup_retention_period >= 7`, CloudWatch PostgreSQL log exports, and a cluster parameter group enforcing `rds.force_ssl = 1`.
2. **`infra/modules/guarded-alb`:**
   - Provisions an Application Load Balancer with `drop_invalid_header_fields = true`, dual IP-type `blue` and `green` target groups (default health check `/healthz`), TLS 1.3 (`ELBSecurityPolicy-TLS13-1-2-2021-06`) when an ACM certificate ARN is supplied, and CloudWatch Alarms for ALB target 5xx count and p99 `TargetResponseTime`.
3. **`infra/modules/guarded-codedeploy-ecs`:**
   - Provisions an ECS CodeDeploy application, confused-deputy-protected IAM service role (`aws:SourceAccount` condition), and blue/green deployment group defaulting to `CodeDeployDefault.ECSCanary10Percent5Minutes` with mandatory `auto_rollback_configuration` (`DEPLOYMENT_FAILURE`, `DEPLOYMENT_STOP_ON_ALARM`, `DEPLOYMENT_STOP_ON_REQUEST`) wired to CloudWatch Alarms.

## Consequences
- **Positive:** Downstream application repos compose full canary delivery + serverless PostgreSQL stacks by Git tag with zero copy-pasted IaC and consistent Checkov/TFLint guardrails.
- **Negative:** Adds three modules to maintain in `platform-guardrails-aws` CI.
- **Alternatives Rejected:**
  - *Authoring raw ALB/Aurora/CodeDeploy resources directly in each application repo:* Duplicates security controls and risks drift from platform encryption, TLS, and rollback standards.
