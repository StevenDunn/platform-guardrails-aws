"""Contract, security guardrail, and Terraform unit tests for ADR-0008 networking modules."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
VPC_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-vpc"
SG_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-security-group"
CONTROLS_DOC = REPO_ROOT / "docs" / "SECURITY_CONTROLS.md"


def _run_module_tftest(module_dir: Path) -> None:
    if shutil.which("terraform") is None:
        pytest.skip("terraform binary not installed in this environment")

    init = subprocess.run(
        ["terraform", f"-chdir={module_dir}", "init", "-backend=false", "-input=false"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert init.returncode == 0, f"terraform init failed:\n{init.stdout}\n{init.stderr}"

    result = subprocess.run(
        ["terraform", f"-chdir={module_dir}", "test"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, f"terraform test failed:\n{result.stdout}\n{result.stderr}"


def test_networking_module_files_exist() -> None:
    for module_dir in (VPC_MODULE_DIR, SG_MODULE_DIR):
        for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
            assert (module_dir / filename).is_file(), f"missing {module_dir.name}/{filename}"


def test_guarded_vpc_guardrails_and_zero_cost_defaults() -> None:
    versions_tf = (VPC_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (VPC_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (VPC_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf

    # All 3 subnet tiers forbid auto-assign public IP (CKV_AWS_130)
    assert main_tf.count("map_public_ip_on_launch = false") == 3
    assert "map_public_ip_on_launch = true" not in main_tf

    # CIS 5.4 locked-down default SG and free S3/DynamoDB Gateway Endpoints
    assert 'resource "aws_default_security_group" "default"' in main_tf
    assert 'vpc_endpoint_type = "Gateway"' in main_tf
    assert 'resource "aws_db_subnet_group" "this"' in main_tf

    # Paid networking toggles MUST default off for $0.00/mo idle cost
    for var_name, expected_default in (
        ("enable_nat_gateway", "false"),
        ("interface_endpoints", r"\[\]"),
        ("enable_flow_logs", "false"),
    ):
        pattern = rf'variable "{var_name}" \{{.*?default\s*=\s*{expected_default}.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"paid networking toggle {var_name!r} must default to {expected_default} with nullable = false"
        )


def test_guarded_security_group_fail_closed_invariants() -> None:
    versions_tf = (SG_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (SG_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (SG_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf

    # Modern standalone rule resources with revoke_rules_on_delete
    assert 'resource "aws_vpc_security_group_ingress_rule" "this"' in main_tf
    assert 'resource "aws_vpc_security_group_egress_rule" "this"' in main_tf
    assert "revoke_rules_on_delete = true" in main_tf

    # Fail-closed public ingress default and restricted management/data port list
    assert re.search(
        r'variable "allow_public_web_ingress" \{.*?default\s*=\s*false.*?nullable\s*=\s*false.*?\n\}',
        vars_tf,
        flags=re.DOTALL,
    )
    assert "[22, 3389, 5432, 6379, 3306, 27017]" in vars_tf
    assert "0.0.0.0/0" in vars_tf
    assert "::/0" in vars_tf


def test_adr_0008_and_cis_5_controls_exist() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0008-guarded-vpc-and-security-group.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"

    controls_text = CONTROLS_DOC.read_text(encoding="utf-8")
    assert "5.1 / 5.2 / 5.3" in controls_text
    assert "**5.4**" in controls_text


def test_guarded_vpc_terraform_native_tests() -> None:
    _run_module_tftest(VPC_MODULE_DIR)


def test_guarded_security_group_terraform_native_tests() -> None:
    _run_module_tftest(SG_MODULE_DIR)
