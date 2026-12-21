"""Contract, security guardrail, and Terraform unit tests for ADR-0006 AWS Organizations."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
SCP_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "org-scp-guardrails"
ORG_ENV_DIR = REPO_ROOT / "infra" / "envs" / "org"


def test_org_module_and_env_files_exist() -> None:
    for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
        assert (SCP_MODULE_DIR / filename).is_file(), f"missing SCP module file: {filename}"
        assert (ORG_ENV_DIR / filename).is_file(), f"missing org env file: {filename}"

    for filename in ("terraform.tfvars.example", "backend.tfbackend.example"):
        assert (ORG_ENV_DIR / filename).is_file(), f"missing org template file: {filename}"


def test_org_versions_pessimistic_pins_and_native_s3_lockfile() -> None:
    mod_versions = (SCP_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    org_versions = (ORG_ENV_DIR / "versions.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in mod_versions
    assert 'version = "~> 5.0"' in mod_versions

    assert 'required_version = "~> 1.10"' in org_versions
    assert 'version = "~> 5.0"' in org_versions
    assert "default_tags" in org_versions
    assert 'Environment = "org"' in org_versions
    for required_tag in ("Project", "Environment", "ManagedBy", "Owner"):
        assert required_tag in org_versions, f"org default_tags missing {required_tag}"

    backend_match = re.search(r'backend\s+"s3"\s*\{(.*?)\n\s*\}', org_versions, flags=re.DOTALL)
    assert backend_match is not None, 'org versions.tf must declare backend "s3"'
    backend_body = backend_match.group(1)
    assert re.search(r'\bkey\s*=\s*"org/terraform\.tfstate"', backend_body)
    assert re.search(r"\bencrypt\s*=\s*true\b", backend_body)
    assert re.search(r"\buse_lockfile\s*=\s*true\b", backend_body)
    assert "dynamodb_table" not in backend_body
    assert not re.search(r"\bbucket\s*=", backend_body)
    assert not re.search(r"\bregion\s*=", backend_body)


def test_scp_module_is_deny_only_and_preserves_baseline_bootstrap() -> None:
    main_tf = (SCP_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (SCP_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    # SCPs must be strictly Deny-only
    assert not re.search(r'effect\s*=\s*"Allow"', main_tf), "SCPs must be Deny-only"
    assert "principals" not in main_tf, "AWS Organizations SCPs do not support Principal blocks"

    # Required 4 SCPs and core guardrails
    for policy_name in (
        "DenyLeaveOrgAndRootUsage",
        "ProtectSecurityBaselineControls",
        "RestrictAllowedRegions",
        "SandboxCostAndScopeGuardrail",
    ):
        assert f'name        = "{policy_name}"' in main_tf

    assert '"organizations:LeaveOrganization"' in main_tf
    assert '"arn:aws:iam::*:root"' in main_tf
    assert '"ec2:DisableEbsEncryptionByDefault"' in main_tf
    assert '"cloudtrail:StopLogging"' in main_tf
    assert '"s3:PutAccountPublicAccessBlock"' in main_tf
    assert '"arn:aws:iam::*:role/OrganizationAccountAccessRole"' in main_tf
    assert 'variable = "aws:RequestedRegion"' in main_tf
    assert '"ec2:CreateNatGateway"' in main_tf
    assert '"rds:CreateDBInstance"' in main_tf

    # Null-safety on all optional inputs with defaults
    for var_name in (
        "region_restricted_ou_ids",
        "sandbox_ou_id",
        "allowed_regions",
        "enable_region_restriction",
        "enable_sandbox_cost_guardrail",
        "tags",
    ):
        pattern = rf'variable "{var_name}" \{{.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"variable {var_name!r} should declare nullable = false"
        )


def test_org_env_safe_account_lifecycle_and_budget_guardrail() -> None:
    main_tf = (ORG_ENV_DIR / "main.tf").read_text(encoding="utf-8")

    assert 'feature_set = "ALL"' in main_tf
    assert '"SERVICE_CONTROL_POLICY"' in main_tf
    assert 'source = "../../modules/org-scp-guardrails"' in main_tf

    # Safe member account defaults
    assert re.search(r"\bclose_on_deletion\s*=\s*false\b", main_tf)
    assert re.search(r'\biam_user_access_to_billing\s*=\s*"DENY"', main_tf)
    assert re.search(r'\brole_name\s*=\s*"OrganizationAccountAccessRole"', main_tf)
    assert "ignore_changes" in main_tf

    # All 5 planned member accounts defined
    for acct_role in ("security", "dev", "staging", "prod", "preview"):
        assert re.search(rf"\b{acct_role}\s*=\s*\{{", main_tf), f"missing account role {acct_role}"

    # Free consolidated monthly budget guardrail
    assert 'resource "aws_budgets_budget" "monthly_consolidated"' in main_tf
    assert 'notification_type          = "FORECASTED"' in main_tf
    assert 'notification_type          = "ACTUAL"' in main_tf


def test_org_example_templates_have_no_real_emails_or_account_ids() -> None:
    tfvars_example = (ORG_ENV_DIR / "terraform.tfvars.example").read_text(encoding="utf-8")
    backend_example = (ORG_ENV_DIR / "backend.tfbackend.example").read_text(encoding="utf-8")

    assert 'account_email_prefix = "<your-email-local-part>"' in tfvars_example
    assert "<globally-unique-tfstate-bucket-name>" in backend_example
    for text in (tfvars_example, backend_example):
        assert not re.search(r"\b\d{12}\b", text), "hardcoded 12-digit AWS account ID in example"


def test_adr_0006_exists_and_is_indexed() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0006-aws-organizations-landing-zone.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"


def test_org_scp_terraform_native_module_tests() -> None:
    if shutil.which("terraform") is None:
        pytest.skip("terraform binary not installed in this environment")

    init = subprocess.run(
        ["terraform", f"-chdir={SCP_MODULE_DIR}", "init", "-backend=false", "-input=false"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert init.returncode == 0, f"terraform init failed:\n{init.stdout}\n{init.stderr}"

    result = subprocess.run(
        ["terraform", f"-chdir={SCP_MODULE_DIR}", "test"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, f"terraform test failed:\n{result.stdout}\n{result.stderr}"
