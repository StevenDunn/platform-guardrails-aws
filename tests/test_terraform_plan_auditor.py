"""Fixture-driven unit and contract tests for ADR-0013 (`terraform-plan-auditor`)."""

from __future__ import annotations

import importlib.util
import json
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SKILL_MD = REPO_ROOT / "skills" / "terraform-plan-auditor" / "SKILL.md"
AUDITOR_SCRIPT = REPO_ROOT / "skills" / "terraform-plan-auditor" / "scripts" / "audit_plan.py"
PR_RENDERER_PATH = REPO_ROOT / "scripts" / "ci" / "render_pr_summary.py"
PR_PLAN_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "terraform-plan-dev.yml"


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def test_skill_md_frontmatter_adr_and_workflow_contract() -> None:
    assert SKILL_MD.is_file(), "missing skills/terraform-plan-auditor/SKILL.md"
    assert AUDITOR_SCRIPT.is_file(), "missing skills/terraform-plan-auditor/scripts/audit_plan.py"

    skill_text = SKILL_MD.read_text(encoding="utf-8")
    assert skill_text.startswith("---\n")
    assert "name: terraform-plan-auditor" in skill_text
    assert "description:" in skill_text
    for rule_id in (f"TPA-{i:03d}" for i in range(1, 11)):
        assert rule_id in skill_text, f"{rule_id} missing from SKILL.md rule catalog"

    adr_file = "ADR-0013-terraform-plan-auditor-skill.md"
    assert (REPO_ROOT / "docs" / "adr" / adr_file).is_file()
    assert adr_file in (REPO_ROOT / "docs" / "adr" / "INDEX.md").read_text(encoding="utf-8")

    wf = PR_PLAN_WORKFLOW.read_text(encoding="utf-8")
    assert "skills/terraform-plan-auditor/**" in wf
    assert "skills/terraform-plan-auditor/scripts/audit_plan.py" in wf
    assert "--plan-audit-json" in wf
    assert "PLAN_AUDIT_CRITICAL" in wf
    assert "plan-audit.json" in wf


def test_clean_and_guardrail_compliant_plan_produces_zero_findings() -> None:
    mod = _load_module("audit_plan", AUDITOR_SCRIPT)

    plan = {
        "resource_changes": [
            {
                "address": "module.s3.aws_s3_bucket_policy.tls_only",
                "type": "aws_s3_bucket_policy",
                "change": {
                    "actions": ["create"],
                    "after": {
                        "policy": json.dumps(
                            {
                                "Version": "2012-10-17",
                                "Statement": [
                                    {
                                        "Sid": "DenyInsecureTransport",
                                        "Effect": "Deny",
                                        "Principal": "*",
                                        "Action": "s3:*",
                                        "Resource": ["arn:aws:s3:::demo", "arn:aws:s3:::demo/*"],
                                    }
                                ],
                            }
                        )
                    },
                },
            },
            {
                "address": "module.sg.aws_vpc_security_group_ingress_rule.internal",
                "type": "aws_vpc_security_group_ingress_rule",
                "change": {
                    "actions": ["create"],
                    "after": {"cidr_ipv4": "10.10.0.0/16", "ip_protocol": "tcp", "from_port": 8080, "to_port": 8080},
                },
            },
            {
                "address": "module.sg.aws_vpc_security_group_ingress_rule.https_alb",
                "type": "aws_vpc_security_group_ingress_rule",
                "change": {
                    "actions": ["create"],
                    "after": {"cidr_ipv4": "0.0.0.0/0", "ip_protocol": "tcp", "from_port": 443, "to_port": 443},
                },
            },
            {
                "address": "module.ecs.aws_ecs_service.idle",
                "type": "aws_ecs_service",
                "change": {"actions": ["create"], "after": {"desired_count": 0}},
            },
            {
                "address": "module.vpc.aws_vpc_endpoint.s3",
                "type": "aws_vpc_endpoint",
                "change": {"actions": ["create"], "after": {"vpc_endpoint_type": "Gateway"}},
            },
            {
                "address": "module.noop.aws_s3_bucket.unchanged",
                "type": "aws_s3_bucket",
                "change": {"actions": ["no-op"], "after": {}},
            },
        ]
    }

    report = mod.audit_plan_dict(plan)
    assert report["summary"]["total"] == 0
    assert report["summary"]["resources_audited"] == 5
    assert report["findings"] == []


def test_destructive_changes_flag_tpa_001_and_tpa_002() -> None:
    mod = _load_module("audit_plan", AUDITOR_SCRIPT)

    plan = {
        "resource_changes": [
            {
                "address": "module.state.aws_s3_bucket.this",
                "type": "aws_s3_bucket",
                "change": {"actions": ["delete", "create"], "after": {}},
            },
            {
                "address": "module.sg.aws_vpc_security_group_ingress_rule.old",
                "type": "aws_vpc_security_group_ingress_rule",
                "change": {
                    "actions": ["delete"],
                    # Pure deletion of a bad rule must only flag TPA-002, never TPA-003
                    "after": {"cidr_ipv4": "0.0.0.0/0", "ip_protocol": "tcp", "from_port": 22, "to_port": 22},
                },
            },
        ]
    }

    report = mod.audit_plan_dict(plan)
    by_rule = {f["rule_id"]: f for f in report["findings"]}
    assert set(by_rule) == {"TPA-001", "TPA-002"}
    assert by_rule["TPA-001"]["severity"] == "CRITICAL"
    assert by_rule["TPA-001"]["action"] == "replace"
    assert by_rule["TPA-002"]["severity"] == "HIGH"
    assert by_rule["TPA-002"]["action"] == "delete"


def test_security_group_rules_flag_tpa_003_and_tpa_004() -> None:
    mod = _load_module("audit_plan", AUDITOR_SCRIPT)

    plan = {
        "resource_changes": [
            {
                "address": "module.sg.aws_vpc_security_group_ingress_rule.ssh",
                "type": "aws_vpc_security_group_ingress_rule",
                "change": {
                    "actions": ["create"],
                    "after": {"cidr_ipv4": "0.0.0.0/0", "ip_protocol": "tcp", "from_port": 22, "to_port": 22},
                },
            },
            {
                "address": "module.sg.aws_vpc_security_group_ingress_rule.all_v6",
                "type": "aws_vpc_security_group_ingress_rule",
                "change": {
                    "actions": ["create"],
                    "after": {"cidr_ipv6": "::/0", "ip_protocol": "-1", "from_port": None, "to_port": None},
                },
            },
            {
                "address": "module.sg.aws_security_group.legacy",
                "type": "aws_security_group",
                "change": {
                    "actions": ["update"],
                    "after": {
                        "ingress": [{"cidr_blocks": ["0.0.0.0/0"], "protocol": "tcp", "from_port": 8080, "to_port": 8080}],
                        "egress": [{"cidr_blocks": ["0.0.0.0/0"], "protocol": "-1", "from_port": 0, "to_port": 0}],
                    },
                },
            },
        ]
    }

    report = mod.audit_plan_dict(plan)
    rule_sevs = [(f["rule_id"], f["severity"], f["address"]) for f in report["findings"]]
    assert ("TPA-003", "CRITICAL", "module.sg.aws_vpc_security_group_ingress_rule.all_v6") in rule_sevs
    assert ("TPA-003", "CRITICAL", "module.sg.aws_vpc_security_group_ingress_rule.ssh") in rule_sevs
    assert ("TPA-004", "HIGH", "module.sg.aws_security_group.legacy") in rule_sevs
    assert ("TPA-004", "MEDIUM", "module.sg.aws_security_group.legacy") in rule_sevs


def test_iam_wildcards_broad_trust_and_static_keys_flag_tpa_005_006_007() -> None:
    mod = _load_module("audit_plan", AUDITOR_SCRIPT)

    plan = {
        "resource_changes": [
            {
                "address": "aws_iam_role.bad_trust",
                "type": "aws_iam_role",
                "change": {
                    "actions": ["create"],
                    "after": {
                        "assume_role_policy": json.dumps(
                            {
                                "Version": "2012-10-17",
                                "Statement": [{"Sid": "OpenTrust", "Effect": "Allow", "Principal": {"AWS": "*"}, "Action": "sts:AssumeRole"}],
                            }
                        )
                    },
                },
            },
            {
                "address": "aws_iam_role_policy.admin",
                "type": "aws_iam_role_policy",
                "change": {
                    "actions": ["create"],
                    "after": {
                        "policy": json.dumps(
                            {
                                "Version": "2012-10-17",
                                "Statement": [
                                    {"Sid": "FullAdmin", "Effect": "Allow", "Action": "*", "Resource": "*"},
                                    {"Sid": "WildcardS3", "Effect": "Allow", "Action": "s3:*", "Resource": "arn:aws:s3:::demo/*"},
                                ],
                            }
                        )
                    },
                },
            },
            {
                "address": "aws_iam_access_key.static_key",
                "type": "aws_iam_access_key",
                "change": {"actions": ["create"], "after": {}},
            },
        ]
    }

    report = mod.audit_plan_dict(plan)
    rules = [f["rule_id"] for f in report["findings"]]
    assert rules.count("TPA-005") == 2
    assert "TPA-006" in rules
    assert "TPA-007" in rules


def test_storage_baselines_and_cost_shock_flag_tpa_008_009_010() -> None:
    mod = _load_module("audit_plan", AUDITOR_SCRIPT)

    plan = {
        "resource_changes": [
            {
                "address": "aws_s3_bucket_public_access_block.bad",
                "type": "aws_s3_bucket_public_access_block",
                "change": {
                    "actions": ["update"],
                    "after": {
                        "block_public_acls": False,
                        "block_public_policy": True,
                        "ignore_public_acls": True,
                        "restrict_public_buckets": True,
                    },
                },
            },
            {
                "address": "aws_kms_key.unrotated",
                "type": "aws_kms_key",
                "change": {"actions": ["create"], "after": {"enable_key_rotation": False}},
            },
            {
                "address": "aws_cloudtrail.disabled",
                "type": "aws_cloudtrail",
                "change": {"actions": ["update"], "after": {"enable_logging": False, "enable_log_file_validation": True}},
            },
            {
                "address": "aws_ebs_encryption_by_default.disabled",
                "type": "aws_ebs_encryption_by_default",
                "change": {"actions": ["update"], "after": {"enabled": False}},
            },
            {
                "address": "module.vpc.aws_nat_gateway.this[0]",
                "type": "aws_nat_gateway",
                "change": {"actions": ["create"], "after": {}},
            },
            {
                "address": "module.vpc.aws_vpc_endpoint.ecr",
                "type": "aws_vpc_endpoint",
                "change": {"actions": ["create"], "after": {"vpc_endpoint_type": "Interface"}},
            },
            {
                "address": "module.ecs.aws_ecs_service.app",
                "type": "aws_ecs_service",
                "change": {"actions": ["update"], "after": {"desired_count": 2}},
            },
        ]
    }

    report = mod.audit_plan_dict(plan)
    counts = {}
    for f in report["findings"]:
        counts[f["rule_id"]] = counts.get(f["rule_id"], 0) + 1

    assert counts["TPA-008"] == 1
    assert counts["TPA-009"] == 3
    assert counts["TPA-010"] == 4  # kms_key + nat_gateway + interface endpoint + ecs desired_count=2


def test_cli_exit_codes_formats_and_pr_summary_integration(tmp_path: Path) -> None:
    plan_file = tmp_path / "tfplan.json"
    plan_file.write_text(
        json.dumps(
            {
                "resource_changes": [
                    {
                        "address": "module.vpc.aws_nat_gateway.this[0]",
                        "type": "aws_nat_gateway",
                        "change": {"actions": ["create"], "after": {}},
                    }
                ]
            }
        ),
        encoding="utf-8",
    )

    audit_json = tmp_path / "audit.json"
    # MEDIUM finding: --fail-on high exits 0, --fail-on medium exits 2
    ok_proc = subprocess.run(
        [
            sys.executable,
            str(AUDITOR_SCRIPT),
            "--plan-json",
            str(plan_file),
            "--format",
            "json",
            "--output",
            str(audit_json),
            "--fail-on",
            "high",
        ],
        capture_output=True,
        text=True,
    )
    assert ok_proc.returncode == 0

    fail_proc = subprocess.run(
        [
            sys.executable,
            str(AUDITOR_SCRIPT),
            "--plan-json",
            str(plan_file),
            "--format",
            "markdown",
            "--fail-on",
            "medium",
        ],
        capture_output=True,
        text=True,
    )
    assert fail_proc.returncode == 2
    assert "TPA-010" in fail_proc.stdout

    # Missing file exits 1
    missing_proc = subprocess.run(
        [sys.executable, str(AUDITOR_SCRIPT), "--plan-json", str(tmp_path / "nope.json")],
        capture_output=True,
        text=True,
    )
    assert missing_proc.returncode == 1

    # Verify 4-gate sticky PR summary renders Plan Risk Audit section cleanly
    pr_mod = _load_module("render_pr_summary", PR_RENDERER_PATH)
    summary = pr_mod.render_pr_summary(
        environment="dev",
        plan_exit_code=0,
        plan_text="Plan: 1 to add, 0 to change, 0 to destroy.",
        plan_counts=pr_mod.parse_plan_json(plan_file),
        checkov=None,
        infracost_status="skipped",
        infracost=None,
        plan_audit=pr_mod.parse_plan_audit_json(audit_json),
    )
    assert "| **Plan Risk Audit** | Review (`0` critical, `0` high, `1` medium) |" in summary
    assert "### Plan Risk Audit Findings" in summary
    assert "`TPA-010`" in summary


def test_preview_environment_workflow_enforces_plan_audit_before_apply() -> None:
    preview_wf = (REPO_ROOT / ".github" / "workflows" / "preview-environment.yml").read_text(encoding="utf-8")
    show_idx = preview_wf.index('show -json "${PLAN_FILE}" > "${PLAN_JSON}"')
    audit_idx = preview_wf.index("skills/terraform-plan-auditor/scripts/audit_plan.py")
    apply_idx = preview_wf.index("terraform -chdir=infra/envs/preview apply")
    assert show_idx < audit_idx < apply_idx
    assert "--fail-on critical" in preview_wf
    assert '"${RUNNER_TEMP}/preview.tfplan.json"' in preview_wf

