"""Higher-scope E2E tests for mandatory preview IAM permissions boundaries (ADR-0017)."""

from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
PREVIEW_BOOTSTRAP_MAIN = REPO_ROOT / "infra" / "envs" / "preview-bootstrap" / "main.tf"
PREVIEW_BOOTSTRAP_OUTPUTS = REPO_ROOT / "infra" / "envs" / "preview-bootstrap" / "outputs.tf"
PREVIEW_MAIN = REPO_ROOT / "infra" / "envs" / "preview" / "main.tf"
PREVIEW_VARS = REPO_ROOT / "infra" / "envs" / "preview" / "variables.tf"
ECS_MODULE_MAIN = REPO_ROOT / "infra" / "modules" / "guarded-ecs-fargate" / "main.tf"
ECS_MODULE_VARS = REPO_ROOT / "infra" / "modules" / "guarded-ecs-fargate" / "variables.tf"


def test_preview_permissions_boundary_stays_in_lockstep_across_bootstrap_module_and_env() -> None:
    bootstrap_main = PREVIEW_BOOTSTRAP_MAIN.read_text(encoding="utf-8")
    bootstrap_outputs = PREVIEW_BOOTSTRAP_OUTPUTS.read_text(encoding="utf-8")
    preview_main = PREVIEW_MAIN.read_text(encoding="utf-8")
    preview_vars = PREVIEW_VARS.read_text(encoding="utf-8")
    ecs_main = ECS_MODULE_MAIN.read_text(encoding="utf-8")
    ecs_vars = ECS_MODULE_VARS.read_text(encoding="utf-8")

    # 1. Bootstrap defines the boundary policy and exports its ARN
    assert 'resource "aws_iam_policy" "preview_role_boundary"' in bootstrap_main
    assert 'output "preview_role_permissions_boundary_arn"' in bootstrap_outputs
    assert "aws_iam_policy.preview_role_boundary.arn" in bootstrap_outputs

    # 2. Bootstrap requires iam:PermissionsBoundary on iam:CreateRole and blocks boundary tampering
    assert 'sid    = "CreatePreviewIamRolesWithBoundary"' in bootstrap_main
    assert 'variable = "iam:PermissionsBoundary"' in bootstrap_main
    assert "values   = [aws_iam_policy.preview_role_boundary.arn]" in bootstrap_main
    assert 'sid    = "DenyPreviewBoundaryTampering"' in bootstrap_main
    assert '"iam:DeleteRolePermissionsBoundary"' in bootstrap_main
    assert '"iam:PutRolePermissionsBoundary"' in bootstrap_main
    assert '"iam:DeletePolicy"' in bootstrap_main
    assert '"iam:CreatePolicyVersion"' in bootstrap_main
    assert '"iam:SetDefaultPolicyVersion"' in bootstrap_main

    # 3. Ensure iam:CreateRole is not granted in any unconstrained statement
    create_role_matches = re.findall(r'"iam:CreateRole"', bootstrap_main)
    assert len(create_role_matches) == 1, "iam:CreateRole must appear only in CreatePreviewIamRolesWithBoundary"

    # 4. Preview environment wires preview_role_permissions_boundary_arn into guarded-ecs-fargate
    assert 'variable "preview_role_permissions_boundary_arn"' in preview_vars
    assert "permissions_boundary_arn  = var.preview_role_permissions_boundary_arn" in preview_main

    # 5. guarded-ecs-fargate attaches permissions_boundary to both execution and task IAM roles
    assert 'variable "permissions_boundary_arn"' in ecs_vars
    boundary_attachments = re.findall(r"permissions_boundary\s*=\s*var\.permissions_boundary_arn", ecs_main)
    assert len(boundary_attachments) == 2, (
        "guarded-ecs-fargate must attach permissions_boundary to both execution and task IAM roles"
    )


def test_verify_script_hook_scope_passes_with_preview_boundary_changes() -> None:
    env = os.environ.copy()
    env.pop("VERIFY_STRICT_TOOLS", None)
    proc = subprocess.run(
        [sys.executable, str(REPO_ROOT / "scripts" / "verify.py"), "--scope", "hook"],
        cwd=REPO_ROOT,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert proc.returncode == 0, f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
