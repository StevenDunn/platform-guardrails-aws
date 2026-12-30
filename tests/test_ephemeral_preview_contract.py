"""Contract and unit tests for ADR-0012 (ephemeral PR preview environments & scheduled janitor)."""

from __future__ import annotations

import importlib.util
import re
import sys
from datetime import datetime, UTC
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
PREVIEW_BOOTSTRAP_DIR = REPO_ROOT / "infra" / "envs" / "preview-bootstrap"
PREVIEW_ENV_DIR = REPO_ROOT / "infra" / "envs" / "preview"
PREVIEW_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "preview-environment.yml"
JANITOR_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "preview-janitor.yml"
COMMENT_RENDERER_PATH = REPO_ROOT / "scripts" / "ci" / "render_preview_comment.py"
JANITOR_SCRIPT_PATH = REPO_ROOT / "scripts" / "ci" / "preview_janitor.py"


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def test_preview_bootstrap_oidc_and_iam_boundaries() -> None:
    versions = (PREVIEW_BOOTSTRAP_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (PREVIEW_BOOTSTRAP_DIR / "main.tf").read_text(encoding="utf-8")

    assert 'key          = "preview-bootstrap/terraform.tfstate"' in versions
    assert "use_lockfile = true" in versions
    assert "allowed_account_ids" in versions
    assert 'Environment = "preview"' in versions

    # Account singletons: ECS service-linked role & $0/mo security baseline
    assert 'resource "aws_iam_service_linked_role" "ecs"' in main_tf
    assert 'aws_service_name = "ecs.amazonaws.com"' in main_tf
    assert 'source = "../../modules/aws-security-baseline"' in main_tf
    assert "enable_guardduty                  = false" in main_tf
    assert "enable_security_hub               = false" in main_tf
    assert "enable_aws_config                 = false" in main_tf

    # Environment-only OIDC trust claim
    assert 'allowed_environments       = ["preview"]' in main_tf
    assert "allowed_branches           = []" in main_tf
    assert "allow_pull_requests        = false" in main_tf

    # Prefix-scoped IAM & state isolation (no privilege escalation, no access to prod/dev/bootstrap state)
    assert 'values   = ["previews/*", "previews/*.tflock"]' in main_tf
    assert 'resources = ["arn:${local.partition}:s3:::${var.tfstate_bucket_name}/previews/*"]' in main_tf
    assert 'variable = "kms:ViaService"' in main_tf
    assert 'variable = "kms:EncryptionContext:aws:s3:arn"' in main_tf
    assert 'resources = ["arn:${local.partition}:iam::${local.account_id}:role/preview-pr-*"]' in main_tf
    assert 'variable = "iam:PassedToService"' in main_tf
    assert 'values   = ["ecs-tasks.amazonaws.com"]' in main_tf
    assert '"iam:AttachRolePolicy"' not in main_tf, "preview deployer must never attach arbitrary IAM policies"
    assert 'repository/preview-pr-*' in main_tf
    assert 'log-group:/ecs/preview-pr-*' in main_tf
    assert 'cluster/preview-pr-*' in main_tf
    assert not re.search(r"\b\d{12}\b", main_tf)


def test_preview_ephemeral_stack_isolation_and_zero_cost_defaults() -> None:
    versions = (PREVIEW_ENV_DIR / "versions.tf").read_text(encoding="utf-8")
    variables = (PREVIEW_ENV_DIR / "variables.tf").read_text(encoding="utf-8")
    main_tf = (PREVIEW_ENV_DIR / "main.tf").read_text(encoding="utf-8")

    # Dynamic backend key, native lockfile, ephemeral default tags
    assert "use_lockfile = true" in versions
    assert 'key' not in versions.split('backend "s3"')[1].split("}")[0], (
        "preview backend key must be injected dynamically per PR via -backend-config"
    )
    assert 'PreviewPR   = "pr-${var.pr_number}"' in versions
    assert 'Ephemeral   = "true"' in versions

    # Strict pr_number & desired_count validations
    assert 'variable "pr_number"' in variables
    assert "var.pr_number >= 1 && var.pr_number <= 99999" in variables
    assert "var.desired_count >= 0 && var.desired_count <= 2" in variables

    # Deterministic 10.40/16 /22 CIDR, zero paid toggles, force_delete = true on ECR
    assert 'vpc_cidr         = "10.40.${local.cidr_third_octet}.0/22"' in main_tf
    assert "create_db_subnet_group           = false" in main_tf
    assert "enable_nat_gateway               = false" in main_tf
    assert "interface_endpoints              = []" in main_tf
    assert "enable_flow_logs                 = false" in main_tf
    assert "allow_public_web_ingress = false" in main_tf
    assert "force_delete = true" in main_tf
    assert "enable_container_insights = false" in main_tf
    assert "enable_execute_command    = false" in main_tf
    assert not re.search(r"\b\d{12}\b", main_tf)


def test_preview_lifecycle_and_janitor_workflow_security_controls() -> None:
    preview_wf = PREVIEW_WORKFLOW.read_text(encoding="utf-8")
    janitor_wf = JANITOR_WORKFLOW.read_text(encoding="utf-8")

    for name, wf in (("preview-environment.yml", preview_wf), ("preview-janitor.yml", janitor_wf)):
        assert "pull_request_target" not in wf, f"{name} must never use pull_request_target"
        assert "-auto-approve" not in wf, f"{name} must apply saved plans without -auto-approve"
        assert "upload-artifact" not in wf, f"{name} must never upload Terraform plan artifacts"
        assert "environment: preview" in wf, f"{name} must bind environment: preview for OIDC scoping"
        assert "cancel-in-progress: false" in wf, f"{name} must disable concurrency cancellation"
        assert "id-token: write" in wf
        assert "contents: read" in wf
        assert "contents: write" not in wf
        assert "aws-actions/configure-aws-credentials@789683517d297d8e6dae7a179e3ab5483a61a739" in wf
        assert "hashicorp/setup-terraform@dfe3c3f87815947d99a8997f908cb6525fc44e9e" in wf
        assert "s3api" in wf and "delete-object" in wf
        assert not re.search(r"arn:aws", wf)
        assert not re.search(r"\b\d{12}\b", wf)

    # Preview lifecycle specifics
    assert "github.event.pull_request.head.repo.full_name == github.repository" in preview_wf
    assert "types: [labeled, unlabeled, synchronize, reopened, closed]" in preview_wf
    assert "scripts/ci/render_preview_comment.py" in preview_wf
    assert "aws s3api head-object" in preview_wf

    # Janitor specifics
    assert "schedule:" in janitor_wf
    assert "cron:" in janitor_wf
    assert "scripts/ci/preview_janitor.py" in janitor_wf
    assert "preview-janitor" in janitor_wf


def test_adr_0012_exists_and_is_indexed() -> None:
    adr_file = "ADR-0012-ephemeral-pr-preview-environments.md"
    assert (REPO_ROOT / "docs" / "adr" / adr_file).is_file()
    index = (REPO_ROOT / "docs" / "adr" / "INDEX.md").read_text(encoding="utf-8")
    assert adr_file in index


def test_render_preview_comment_lifecycle_states() -> None:
    mod = _load_module("render_preview_comment", COMMENT_RENDERER_PATH)

    deployed = mod.render_preview_comment(
        pr_number=42,
        status="deployed",
        outputs={
            "vpc_id": {"value": "vpc-0abc123"},
            "vpc_cidr_block": {"value": "10.40.168.0/22"},
            "app_security_group_id": {"value": "sg-0def456"},
            "ecr_repository_url": {"value": "example.dkr.ecr.us-east-1.amazonaws.com/preview-pr-42-app"},
            "ecs_cluster_name": {"value": "preview-pr-42-cluster"},
            "ecs_service_name": {"value": "preview-pr-42-service"},
        },
        run_url="https://github.com/example/repo/actions/runs/100",
        timestamp="2026-12-22T13:00:00Z",
    )
    assert deployed.startswith("<!-- platform-guardrails-preview:pr-42 -->")
    assert "`vpc-0abc123` (`10.40.168.0/22`)" in deployed
    assert "`preview-pr-42-cluster` / `preview-pr-42-service`" in deployed
    assert "`previews/pr-42/terraform.tfstate`" in deployed
    assert "$0.00/mo" in deployed

    destroyed = mod.render_preview_comment(
        pr_number=42,
        status="destroyed",
        run_url="https://github.com/example/repo/actions/runs/101",
        timestamp="2026-12-22T14:00:00Z",
    )
    assert "Destroyed (`2026-12-22T14:00:00Z`)" in destroyed

    janitor = mod.render_preview_comment(
        pr_number=42,
        status="janitor_destroyed",
        reason="ttl_expired",
        timestamp="2026-12-25T14:00:00Z",
    )
    assert "Destroyed by scheduled janitor" in janitor
    assert "`ttl_expired`" in janitor

    failed = mod.render_preview_comment(pr_number=42, status="failed", timestamp="2026-12-22T15:00:00Z")
    assert "Failed (`2026-12-22T15:00:00Z`)" in failed


def test_preview_janitor_classifies_active_and_stale_states() -> None:
    mod = _load_module("preview_janitor", JANITOR_SCRIPT_PATH)

    now = datetime(2026, 12, 22, 13, 30, 0, tzinfo=UTC)
    s3_objects = [
        {"Key": "previews/pr-10/terraform.tfstate", "LastModified": "2026-12-22T01:00:00Z"},
        {"Key": "previews/pr-10/terraform.tfstate.tflock", "LastModified": "2026-12-22T01:00:00Z"},
        {"Key": "previews/pr-11/terraform.tfstate", "LastModified": "2026-12-22T01:00:00Z"},
        {"Key": "previews/pr-12/terraform.tfstate", "LastModified": "2026-12-22T01:00:00Z"},
        {"Key": "previews/pr-13/terraform.tfstate", "LastModified": "2026-12-18T00:00:00Z"},
        {"Key": "previews/pr-14/terraform.tfstate", "LastModified": "2026-12-22T01:00:00Z"},
        {"Key": "dev/terraform.tfstate", "LastModified": "2026-12-10T00:00:00Z"},
    ]
    pr_metadata = {
        "10": {"state": "open", "labels": ["preview", "infra"]},
        "11": {"state": "closed", "labels": ["preview"]},
        "12": {"state": "open", "labels": ["infra"]},
        "13": {"state": "open", "labels": ["preview"]},
        "14": None,
    }

    plan = mod.classify_previews(
        s3_objects=s3_objects,
        pr_metadata=pr_metadata,
        now=now,
        max_age_hours=72.0,
    )

    assert [item["pr_number"] for item in plan["active"]] == [10]
    stale_reasons = {item["pr_number"]: item["reason"] for item in plan["stale"]}
    assert stale_reasons == {
        11: "pr_closed",
        12: "label_removed",
        13: "ttl_expired",
        14: "pr_not_found",
    }

    summary = mod.render_janitor_summary(plan, dry_run=True)
    assert "(DRY RUN)" in summary
    assert "**Active previews kept:** `1`" in summary
    assert "**Stale previews identified:** `4`" in summary
    assert "`#13`" in summary
    assert "`ttl_expired`" in summary


def test_preview_bootstrap_enforces_iam_permissions_boundary() -> None:
    bootstrap_main = (PREVIEW_BOOTSTRAP_DIR / "main.tf").read_text(encoding="utf-8")
    bootstrap_outputs = (PREVIEW_BOOTSTRAP_DIR / "outputs.tf").read_text(encoding="utf-8")
    ecs_main = (REPO_ROOT / "infra" / "modules" / "guarded-ecs-fargate" / "main.tf").read_text(encoding="utf-8")
    preview_main = (PREVIEW_ENV_DIR / "main.tf").read_text(encoding="utf-8")

    assert 'resource "aws_iam_policy" "preview_role_boundary"' in bootstrap_main
    assert 'sid    = "CreatePreviewIamRolesWithBoundary"' in bootstrap_main
    assert 'variable = "iam:PermissionsBoundary"' in bootstrap_main
    assert "values   = [aws_iam_policy.preview_role_boundary.arn]" in bootstrap_main
    assert 'sid    = "DenyPreviewBoundaryTampering"' in bootstrap_main
    assert '"iam:DeleteRolePermissionsBoundary"' in bootstrap_main
    assert '"iam:PutRolePermissionsBoundary"' in bootstrap_main
    assert 'output "preview_role_permissions_boundary_arn"' in bootstrap_outputs
    assert ecs_main.count("permissions_boundary = var.permissions_boundary_arn") == 2
    assert "permissions_boundary_arn  = var.preview_role_permissions_boundary_arn" in preview_main

