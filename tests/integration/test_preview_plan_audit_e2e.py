"""Higher-scope E2E tests for the preview workflow plan-audit gate (ADR-0012, ADR-0013)."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
PREVIEW_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "preview-environment.yml"
AUDIT_SCRIPT = REPO_ROOT / "skills" / "terraform-plan-auditor" / "scripts" / "audit_plan.py"


def test_preview_workflow_enforces_plan_audit_before_apply_and_always_cleans_up() -> None:
    text = PREVIEW_WORKFLOW.read_text(encoding="utf-8")

    plan_idx = text.index('-out="${PLAN_FILE}"')
    show_idx = text.index('show -json "${PLAN_FILE}" > "${PLAN_JSON}"')
    audit_idx = text.index("skills/terraform-plan-auditor/scripts/audit_plan.py")
    fail_on_idx = text.index("--fail-on critical", audit_idx)
    apply_idx = text.index('terraform -chdir=infra/envs/preview apply', fail_on_idx)
    cleanup_idx = text.index('rm -f "${RUNNER_TEMP}/preview.tfplan" "${RUNNER_TEMP}/preview.tfplan.json"')

    assert plan_idx < show_idx < audit_idx < fail_on_idx < apply_idx < cleanup_idx
    assert "upload-artifact" not in text


def test_audit_plan_cli_blocks_critical_preview_plan_and_allows_clean_plan(tmp_path: Path) -> None:
    critical_plan = {
        "resource_changes": [
            {
                "address": "module.ecs_fargate.aws_iam_role_policy.bad_preview",
                "type": "aws_iam_role_policy",
                "change": {
                    "actions": ["create"],
                    "before": None,
                    "after": {
                        "name": "preview-pr-99-admin",
                        "policy": json.dumps(
                            {
                                "Version": "2012-10-17",
                                "Statement": [
                                    {
                                        "Effect": "Allow",
                                        "Action": "*",
                                        "Resource": "*",
                                    }
                                ],
                            }
                        ),
                    },
                },
            }
        ]
    }
    bad_plan_path = tmp_path / "preview-bad.tfplan.json"
    bad_plan_path.write_text(json.dumps(critical_plan), encoding="utf-8")

    blocked = subprocess.run(
        [
            sys.executable,
            str(AUDIT_SCRIPT),
            "--plan-json",
            str(bad_plan_path),
            "--format",
            "text",
            "--fail-on",
            "critical",
        ],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
    )
    assert blocked.returncode != 0, f"Expected CRITICAL preview plan to fail closed:\n{blocked.stdout}\n{blocked.stderr}"
    assert "CRITICAL" in (blocked.stdout + blocked.stderr)

    clean_plan = {
        "resource_changes": [
            {
                "address": "module.ecs_fargate.aws_cloudwatch_log_group.this",
                "type": "aws_cloudwatch_log_group",
                "change": {
                    "actions": ["create"],
                    "before": None,
                    "after": {
                        "name": "/ecs/preview-pr-99",
                        "retention_in_days": 7,
                    },
                },
            }
        ]
    }
    clean_plan_path = tmp_path / "preview-clean.tfplan.json"
    clean_plan_path.write_text(json.dumps(clean_plan), encoding="utf-8")

    allowed = subprocess.run(
        [
            sys.executable,
            str(AUDIT_SCRIPT),
            "--plan-json",
            str(clean_plan_path),
            "--format",
            "text",
            "--fail-on",
            "critical",
        ],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
    )
    assert allowed.returncode == 0, f"Expected clean preview plan to pass:\n{allowed.stdout}\n{allowed.stderr}"
