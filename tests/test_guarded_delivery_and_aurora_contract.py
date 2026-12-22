"""Contract and security guardrail tests for ADR-0014 Aurora Serverless v2, ALB & CodeDeploy modules."""

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
AURORA_DIR = REPO_ROOT / "infra" / "modules" / "guarded-aurora-postgres"
ALB_DIR = REPO_ROOT / "infra" / "modules" / "guarded-alb"
CODEDEPLOY_DIR = REPO_ROOT / "infra" / "modules" / "guarded-codedeploy-ecs"


def test_adr_0014_module_files_exist() -> None:
    for module_dir in (AURORA_DIR, ALB_DIR, CODEDEPLOY_DIR):
        for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
            assert (module_dir / filename).is_file(), f"missing {module_dir.name}/{filename}"
        versions_tf = (module_dir / "versions.tf").read_text(encoding="utf-8")
        assert 'required_version = "~> 1.9"' in versions_tf
        assert 'version = "~> 5.0"' in versions_tf


def test_guarded_aurora_postgres_guardrails() -> None:
    main_tf = (AURORA_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (AURORA_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'engine                              = "aurora-postgresql"' in main_tf
    assert "storage_encrypted                   = true" in main_tf
    assert "manage_master_user_password         = true" in main_tf
    assert "iam_database_authentication_enabled = true" in main_tf
    assert "publicly_accessible          = false" in main_tf
    assert 'name         = "rds.force_ssl"' in main_tf
    assert 'value        = "1"' in main_tf
    assert "serverlessv2_scaling_configuration" in main_tf
    assert "master_password" not in vars_tf

    assert re.search(
        r'variable "min_capacity" \{.*?default\s*=\s*0.*?nullable\s*=\s*false.*?\n\}',
        vars_tf,
        flags=re.DOTALL,
    )


def test_guarded_alb_weighted_target_groups_and_alarms() -> None:
    main_tf = (ALB_DIR / "main.tf").read_text(encoding="utf-8")

    assert "drop_invalid_header_fields = true" in main_tf
    assert 'resource "aws_lb_target_group" "blue"' in main_tf
    assert 'resource "aws_lb_target_group" "green"' in main_tf
    assert 'ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"' in main_tf
    assert 'metric_name         = "HTTPCode_Target_5XX_Count"' in main_tf
    assert 'metric_name         = "TargetResponseTime"' in main_tf
    assert 'extended_statistic  = "p99"' in main_tf


def test_guarded_codedeploy_ecs_canary_and_auto_rollback() -> None:
    main_tf = (CODEDEPLOY_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (CODEDEPLOY_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'compute_platform = "ECS"' in main_tf
    assert 'deployment_type   = "BLUE_GREEN"' in main_tf
    assert "enabled = true" in main_tf
    assert '"DEPLOYMENT_STOP_ON_ALARM"' in main_tf
    assert '"DEPLOYMENT_STOP_ON_REQUEST"' in main_tf
    assert 'variable = "aws:SourceAccount"' in main_tf
    assert 'default     = "CodeDeployDefault.ECSCanary10Percent5Minutes"' in vars_tf
