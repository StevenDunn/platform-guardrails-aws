"""Contract, security guardrail, and Terraform unit tests for github-oidc-role."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_DIR = REPO_ROOT / "infra" / "modules" / "github-oidc-role"
DEV_DIR = REPO_ROOT / "infra" / "envs" / "dev"
WORKFLOW_FILE = REPO_ROOT / ".github" / "workflows" / "oidc-e2e-test.yml"


def test_module_and_dev_files_exist() -> None:
    for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
        assert (MODULE_DIR / filename).is_file(), f"missing module file: {filename}"
        assert (DEV_DIR / filename).is_file(), f"missing dev env file: {filename}"


def test_pessimistic_version_constraints_and_default_tags() -> None:
    module_versions = (MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    dev_versions = (DEV_DIR / "versions.tf").read_text(encoding="utf-8")

    for label, text in (("module", module_versions), ("dev", dev_versions)):
        assert 'required_version = "~>' in text, f"{label} versions.tf must use ~> for Terraform"
        assert 'version = "~>' in text, f"{label} versions.tf must use ~> for AWS provider"

    assert "default_tags" in dev_versions
    for required_tag in ("Project", "Environment", "ManagedBy", "Owner"):
        assert required_tag in dev_versions, f"dev provider default_tags missing {required_tag}"


def test_oidc_module_security_invariants() -> None:
    main_tf = (MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    # Never mint static IAM access keys or wildcard actions/resources
    assert "aws_iam_access_key" not in main_tf
    assert 'actions = ["*"]' not in main_tf
    assert 'resources = ["*"]' not in main_tf

    # Required OIDC trust policy controls
    assert "https://token.actions.githubusercontent.com" in main_tf
    assert 'actions = ["sts:AssumeRoleWithWebIdentity"]' in main_tf
    assert 'variable = "token.actions.githubusercontent.com:aud"' in main_tf
    assert 'values   = ["sts.amazonaws.com"]' in main_tf
    assert 'variable = "token.actions.githubusercontent.com:sub"' in main_tf

    # Immutable subject claim support (ADR-0002)
    assert "repo:${var.github_org}@${var.github_org_id}/${var.github_repo}@${var.github_repo_id}:" in main_tf
    assert 'variable "github_org_id"' in vars_tf
    assert 'variable "github_repo_id"' in vars_tf

    # Session cap & null-safety invariants
    assert "var.max_session_duration >= 3600 && var.max_session_duration <= 43200" in vars_tf
    for var_name in (
        "existing_oidc_provider_arn",
        "tags",
        "github_org_id",
        "github_repo_id",
        "allowed_subs",
        "inline_policy_json",
    ):
        pattern = rf'variable "{var_name}" \{{.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"variable {var_name!r} should declare nullable = false"
        )


def test_oidc_e2e_workflow_least_privilege_and_no_hardcoded_ids() -> None:
    workflow = WORKFLOW_FILE.read_text(encoding="utf-8")

    assert "workflow_dispatch:" in workflow
    assert "id-token: write" in workflow
    assert "contents: read" in workflow
    assert "${{ vars.AWS_OIDC_ROLE_ARN }}" in workflow
    assert "${{ vars.AWS_REGION }}" in workflow
    assert not re.search(r"arn:aws:iam::\d{12}:", workflow), "hardcoded AWS ARN in workflow"


def test_adr_index_and_records_exist() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    for adr_file in ("ADR-0001-harness.md", "ADR-0002-immutable-oidc-subjects.md"):
        assert (adr_dir / adr_file).is_file(), f"missing ADR file: {adr_file}"
        assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"


def test_terraform_native_module_tests() -> None:
    if shutil.which("terraform") is None:
        pytest.skip("terraform binary not installed in this environment")

    init = subprocess.run(
        ["terraform", f"-chdir={MODULE_DIR}", "init", "-backend=false", "-input=false"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert init.returncode == 0, f"terraform init failed:\n{init.stdout}\n{init.stderr}"

    result = subprocess.run(
        ["terraform", f"-chdir={MODULE_DIR}", "test"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, f"terraform test failed:\n{result.stdout}\n{result.stderr}"
