"""Contract and unit tests for ADR-0011 (TFLint, sticky PR summary, Infracost, and drift detection)."""

from __future__ import annotations

import importlib.util
import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
TFLINT_FILE = REPO_ROOT / ".tflint.hcl"
PR_PLAN_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "terraform-plan-dev.yml"
DRIFT_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "drift-detection.yml"
PR_RENDERER_PATH = REPO_ROOT / "scripts" / "ci" / "render_pr_summary.py"
DRIFT_RENDERER_PATH = REPO_ROOT / "scripts" / "ci" / "render_drift_report.py"


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def test_tflint_config_enforces_recommended_and_pinned_aws_rulesets() -> None:
    assert TFLINT_FILE.is_file(), "missing root .tflint.hcl"
    cfg = TFLINT_FILE.read_text(encoding="utf-8")

    assert 'call_module_type    = "none"' in cfg or 'call_module_type = "none"' in cfg
    assert 'plugin "terraform"' in cfg
    assert 'preset  = "recommended"' in cfg or 'preset = "recommended"' in cfg
    for rule in (
        "terraform_comment_syntax",
        "terraform_documented_outputs",
        "terraform_documented_variables",
    ):
        assert f'rule "{rule}"' in cfg

    assert 'plugin "aws"' in cfg
    assert 'source     = "github.com/terraform-linters/tflint-ruleset-aws"' in cfg
    assert re.search(r'version\s*=\s*"\d+\.\d+\.\d+"', cfg), "AWS TFLint plugin version must be pinned"
    assert "deep_check = false" in cfg


def test_pr_plan_workflow_adr_0011_controls_and_optional_infracost() -> None:
    wf = PR_PLAN_WORKFLOW.read_text(encoding="utf-8")

    assert "pull_request_target" not in wf
    assert "upload-artifact" not in wf, "never upload tfplan binary/json as workflow artifacts"
    assert "RUNNER_TEMP" in wf
    assert 'rm -f "${RUNNER_TEMP}/tfplan.binary" "${RUNNER_TEMP}/tfplan.json"' in wf
    assert "checkov -d infra --framework terraform --output json --soft-fail" in wf
    assert "secrets.INFRACOST_API_KEY" in wf
    assert "infracost/actions/setup@57439dfedd082925ec2ea437469312b772518f17" in wf
    assert "infracost diff" in wf
    assert "actions/github-script@3a2844b7e9c422d3c10d287c895573f7108da1b3" in wf
    assert "<!-- platform-guardrails-pr-summary:dev -->" in wf
    assert "scripts/ci/render_pr_summary.py" in wf
    assert "Enforce fail-closed gates" in wf


def test_drift_detection_workflow_security_and_deduplication_contract() -> None:
    assert DRIFT_WORKFLOW.is_file(), "missing .github/workflows/drift-detection.yml"
    wf = DRIFT_WORKFLOW.read_text(encoding="utf-8")

    # Triggers
    assert "schedule:" in wf
    assert "cron:" in wf
    assert "workflow_dispatch:" in wf
    assert "pull_request_target" not in wf

    # Minimal permissions
    assert "id-token: write" in wf
    assert "contents: read" in wf
    assert "issues: write" in wf
    assert "contents: write" not in wf
    assert "pull-requests: write" not in wf

    # Dynamic discovery & environment-scoped OIDC claim binding
    assert "discover:" in wf
    assert "environment: ${{ matrix.environment }}" in wf
    assert "cancel-in-progress: false" in wf
    assert "aws-actions/configure-aws-credentials@789683517d297d8e6dae7a179e3ab5483a61a739" in wf
    assert "hashicorp/setup-terraform@dfe3c3f87815947d99a8997f908cb6525fc44e9e" in wf
    assert "-detailed-exitcode" in wf

    # Deduplicated issue management & auto-close on recovery
    assert "<!-- platform-guardrails-drift:${envName} -->" in wf
    assert 'state: "closed"' in wf
    assert "scripts/ci/render_drift_report.py" in wf

    # Strictly read-only, zero plan artifacts, zero hardcoded AWS identifiers
    assert not re.search(r"\bterraform\b[^\n]*\b(apply|destroy)\b", wf)
    assert "upload-artifact" not in wf
    assert 'rm -f "${RUNNER_TEMP}/tfplan.binary" "${RUNNER_TEMP}/tfplan.json"' in wf
    assert not re.search(r"arn:aws", wf)
    assert not re.search(r"\b\d{12}\b", wf)


def test_adr_0011_exists_and_is_indexed() -> None:
    adr_file = "ADR-0011-ci-compliance-finops-and-drift.md"
    assert (REPO_ROOT / "docs" / "adr" / adr_file).is_file()
    index = (REPO_ROOT / "docs" / "adr" / "INDEX.md").read_text(encoding="utf-8")
    assert adr_file in index


def test_render_pr_summary_clean_plan_and_skipped_infracost(tmp_path: Path) -> None:
    mod = _load_module("render_pr_summary", PR_RENDERER_PATH)

    plan_json = tmp_path / "plan.json"
    plan_json.write_text(
        json.dumps({"resource_changes": [{"address": "aws_s3_bucket.x", "change": {"actions": ["no-op"]}}]}),
        encoding="utf-8",
    )
    checkov_json = tmp_path / "checkov.json"
    checkov_json.write_text(
        json.dumps({"summary": {"passed": 453, "failed": 0, "skipped": 61, "parsing_errors": 0}, "results": {"failed_checks": []}}),
        encoding="utf-8",
    )

    body = mod.render_pr_summary(
        environment="dev",
        plan_exit_code=0,
        plan_text="No changes. Your infrastructure matches the configuration.",
        plan_counts=mod.parse_plan_json(plan_json),
        checkov=mod.parse_checkov_json(checkov_json),
        infracost_status="skipped",
        infracost=None,
        run_url="https://github.com/example/repo/actions/runs/1",
    )

    assert body.startswith("<!-- platform-guardrails-pr-summary:dev -->")
    assert "Pass (no changes)" in body
    assert "Pass (`453` passed, `0` failed, `61` skipped)" in body
    assert "Skipped (`INFRACOST_API_KEY` secret not configured)" in body
    assert "gh secret set INFRACOST_API_KEY" in body
    assert "Destructive Changes Detected" not in body


def test_render_pr_summary_destructive_checkov_violations_and_infracost_delta(tmp_path: Path) -> None:
    mod = _load_module("render_pr_summary", PR_RENDERER_PATH)

    plan_json = tmp_path / "plan.json"
    plan_json.write_text(
        json.dumps(
            {
                "resource_changes": [
                    {"address": "module.vpc.aws_nat_gateway.this[0]", "change": {"actions": ["create"]}},
                    {"address": "module.sg.aws_security_group.this", "change": {"actions": ["update"]}},
                    {"address": "module.kms.aws_kms_key.old", "change": {"actions": ["delete"]}},
                    {"address": "module.ecs.aws_ecs_task_definition.this", "change": {"actions": ["delete", "create"]}},
                ]
            }
        ),
        encoding="utf-8",
    )
    checkov_json = tmp_path / "checkov.json"
    checkov_json.write_text(
        json.dumps(
            [
                {
                    "summary": {"passed": 100, "failed": 1, "skipped": 2, "parsing_errors": 0},
                    "results": {
                        "failed_checks": [
                            {
                                "check_id": "CKV_AWS_356",
                                "resource": "aws_iam_policy_document.bad",
                                "file_path": "/modules/demo/main.tf",
                                "check_name": "Avoid wildcard resources",
                            }
                        ]
                    },
                }
            ]
        ),
        encoding="utf-8",
    )
    infracost_json = tmp_path / "infracost.json"
    infracost_json.write_text(
        json.dumps(
            {
                "currency": "USD",
                "pastTotalMonthlyCost": "1.00",
                "totalMonthlyCost": "33.85",
                "diffTotalMonthlyCost": "32.85",
                "projects": [
                    {
                        "diff": {
                            "resources": [
                                {"name": "module.vpc.aws_nat_gateway.this[0]", "monthlyCost": "32.85"},
                                {"name": "module.vpc.aws_vpc.this", "monthlyCost": "0"},
                            ]
                        }
                    }
                ],
            }
        ),
        encoding="utf-8",
    )

    body = mod.render_pr_summary(
        environment="dev",
        plan_exit_code=0,
        plan_text="Plan: 2 to add, 1 to change, 2 to destroy.",
        plan_counts=mod.parse_plan_json(plan_json),
        checkov=mod.parse_checkov_json(checkov_json),
        infracost_status="ok",
        infracost=mod.parse_infracost_json(infracost_json),
    )

    assert "`+1` add, `~1` change, `-1` destroy, `±1` replace" in body
    assert "### Destructive Changes Detected" in body
    assert "`module.kms.aws_kms_key.old` (destroy)" in body
    assert "`module.ecs.aws_ecs_task_definition.this` (replace)" in body
    assert "### Checkov Policy Violations" in body
    assert "`CKV_AWS_356`" in body
    assert "$33.85/mo total (+$32.85/mo delta)" in body
    assert "`module.vpc.aws_nat_gateway.this[0]`" in body
    assert "module.vpc.aws_vpc.this" not in body


def test_render_pr_summary_handles_failed_plan_and_truncates_oversized_output() -> None:
    mod = _load_module("render_pr_summary", PR_RENDERER_PATH)

    huge_plan = "X" * 120_000
    body = mod.render_pr_summary(
        environment="dev",
        plan_exit_code=1,
        plan_text=huge_plan,
        plan_counts=None,
        checkov=None,
        infracost_status="error",
        infracost=None,
    )

    assert "Failed (exit code `1`)" in body
    assert "output truncated" in body
    assert len(body) <= 60_000


def test_render_pr_summary_zero_change_infracost_breakdown(tmp_path: Path) -> None:
    mod = _load_module("render_pr_summary", PR_RENDERER_PATH)

    breakdown_json = tmp_path / "infracost.json"
    breakdown_json.write_text(
        json.dumps({"currency": "USD", "totalMonthlyCost": "0", "projects": []}),
        encoding="utf-8",
    )

    body = mod.render_pr_summary(
        environment="dev",
        plan_exit_code=0,
        plan_text="No changes. Your infrastructure matches the configuration.",
        plan_counts=None,
        checkov=None,
        infracost_status="ok",
        infracost=mod.parse_infracost_json(breakdown_json),
    )

    assert "Pass (no changes)" in body
    assert "$0.00/mo total ($0.00/mo delta)" in body
    assert "- **Baseline:** $0.00/mo (USD)" in body
    assert "- **Planned:** $0.00/mo (USD)" in body


def test_render_drift_report_handles_drift_error_and_resolution(tmp_path: Path) -> None:
    mod = _load_module("render_drift_report", DRIFT_RENDERER_PATH)

    plan_json = tmp_path / "drift.json"
    plan_json.write_text(
        json.dumps(
            {
                "resource_changes": [
                    {"address": "module.foundation.aws_s3_bucket.logs", "change": {"actions": ["update"]}},
                ]
            }
        ),
        encoding="utf-8",
    )

    drift_body = mod.render_drift_issue_body(
        environment="dev",
        exit_code=2,
        plan_text="Plan: 0 to add, 1 to change, 0 to destroy.",
        plan_json_path=plan_json,
        run_url="https://github.com/example/repo/actions/runs/42",
        timestamp="2026-12-22T13:00:00Z",
    )
    assert drift_body.startswith("<!-- platform-guardrails-drift:dev -->")
    assert "Out-of-Band Drift Detected" in drift_body
    assert "`module.foundation.aws_s3_bucket.logs` (`change`)" in drift_body
    assert "https://github.com/example/repo/actions/runs/42" in drift_body

    err_body = mod.render_drift_issue_body(
        environment="staging",
        exit_code=1,
        plan_text="Error: AccessDenied\n" + ("E" * 90_000),
        run_url="https://github.com/example/repo/actions/runs/43",
        timestamp="2026-12-22T13:00:00Z",
    )
    assert err_body.startswith("<!-- platform-guardrails-drift:staging -->")
    assert "Drift Check Plan Error" in err_body
    assert "output truncated" in err_body
    assert len(err_body) <= 60_000

    resolved_body = mod.render_drift_issue_body(
        environment="dev",
        exit_code=0,
        plan_text="No changes.",
        run_url="https://github.com/example/repo/actions/runs/44",
        timestamp="2026-12-22T14:00:00Z",
    )
    assert resolved_body.startswith("<!-- platform-guardrails-drift:dev -->")
    assert "Drift resolved for `infra/envs/dev`" in resolved_body


def test_render_drift_report_treats_output_only_exit2_as_clean_and_fails_closed(tmp_path: Path) -> None:
    mod = _load_module("render_drift_report", DRIFT_RENDERER_PATH)

    output_only_json = tmp_path / "output-only.json"
    output_only_json.write_text(
        json.dumps(
            {
                "resource_changes": [
                    {"address": "module.vpc.aws_vpc.this", "change": {"actions": ["no-op"]}},
                ],
                "output_changes": {
                    "app_deploy_oidc_role_arn": {"actions": ["create"]},
                },
            }
        ),
        encoding="utf-8",
    )
    assert mod.resolve_effective_exit_code(2, output_only_json) == 0
    clean_body = mod.render_drift_issue_body(
        environment="dev",
        exit_code=2,
        plan_text="Changes to Outputs:\n  + app_deploy_oidc_role_arn = \"\"",
        plan_json_path=output_only_json,
        timestamp="2026-12-28T13:00:00Z",
    )
    assert "Drift resolved for `infra/envs/dev`" in clean_body
    assert "output-only Terraform changes pending apply" in clean_body

    # Missing or corrupt plan JSON must fail closed as exit code 2
    assert mod.resolve_effective_exit_code(2, None) == 2
    assert mod.resolve_effective_exit_code(2, tmp_path / "missing.json") == 2
    bad_json = tmp_path / "bad.json"
    bad_json.write_text("{not json", encoding="utf-8")
    assert mod.resolve_effective_exit_code(2, bad_json) == 2

    # Plan error (1) and clean exit (0) remain unchanged
    assert mod.resolve_effective_exit_code(1, output_only_json) == 1
    assert mod.resolve_effective_exit_code(0, output_only_json) == 0

    wf_text = (REPO_ROOT / ".github" / "workflows" / "drift-detection.yml").read_text(encoding="utf-8")
    assert "--effective-exit-code-output" in wf_text
    assert "steps.report.outputs.effective_exit_code" in wf_text
