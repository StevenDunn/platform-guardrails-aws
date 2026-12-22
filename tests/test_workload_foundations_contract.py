"""Contract, security guardrail, and Terraform unit tests for ADR-0010 multi-account workload foundations."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
BOOTSTRAP_DIR = REPO_ROOT / "infra" / "envs" / "bootstrap"
FOUNDATION_DIR = REPO_ROOT / "infra" / "modules" / "workload-foundation"
KMS_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-kms-key"
ENVS_DIR = REPO_ROOT / "infra" / "envs"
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


def test_bootstrap_shared_cmk_and_cross_account_grants() -> None:
    kms_vars = (KMS_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")
    kms_main = (KMS_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    boot_vars = (BOOTSTRAP_DIR / "variables.tf").read_text(encoding="utf-8")
    boot_main = (BOOTSTRAP_DIR / "main.tf").read_text(encoding="utf-8")
    boot_outputs = (BOOTSTRAP_DIR / "outputs.tf").read_text(encoding="utf-8")

    assert 'variable "additional_policy_json"' in kms_vars
    assert "source_policy_documents = var.additional_policy_json" in kms_main

    # Shared state CMK via guarded-kms-key with resilient account-root + aws:PrincipalArn policies
    assert 'source = "../../modules/guarded-kms-key"' in boot_main
    assert 'variable = "aws:PrincipalArn"' in boot_main
    assert 'variable = "kms:ViaService"' in boot_main
    assert 'variable = "kms:EncryptionContext:aws:s3:arn"' in boot_main
    assert '!startswith(v.state_key, "bootstrap/")' in boot_vars
    assert '!startswith(v.state_key, "org/")' in boot_vars
    assert '!startswith(v.state_key, "security/")' in boot_vars
    assert 'output "state_kms_key_arn"' in boot_outputs


def test_dev_staging_prod_isolated_stacks_and_non_overlapping_cidrs() -> None:
    expected = {
        "dev": ("dev/terraform.tfstate", "10.10.0.0/16", '["dev"]', '["main"]', "true"),
        "staging": ("staging/terraform.tfstate", "10.20.0.0/16", '["staging"]', '["main"]', "false"),
        "prod": ("prod/terraform.tfstate", "10.30.0.0/16", '["prod"]', "[]", "false"),
    }

    for env_name, (state_key, cidr, allowed_envs, allowed_branches, allow_prs) in expected.items():
        env_dir = ENVS_DIR / env_name
        for filename in (
            "versions.tf",
            "variables.tf",
            "main.tf",
            "outputs.tf",
            "backend.tfbackend.example",
            "terraform.tfvars.example",
        ):
            assert (env_dir / filename).is_file(), f"missing {env_name}/{filename}"

        versions_tf = (env_dir / "versions.tf").read_text(encoding="utf-8")
        vars_tf = (env_dir / "variables.tf").read_text(encoding="utf-8")
        main_tf = (env_dir / "main.tf").read_text(encoding="utf-8")
        tfvars_ex = (env_dir / "terraform.tfvars.example").read_text(encoding="utf-8")
        backend_ex = (env_dir / "backend.tfbackend.example").read_text(encoding="utf-8")

        # Terraform 1.10 native S3 lockfile, dual-mode assume_role, and account safety lock
        assert 'required_version = "~> 1.10"' in versions_tf
        assert f'key          = "{state_key}"' in versions_tf
        assert "use_lockfile = true" in versions_tf
        assert "allowed_account_ids" in versions_tf
        assert "assume_role {" in versions_tf
        assert f'Environment = "{env_name}"' in versions_tf

        # Non-overlapping CIDR and $0 workload idle defaults
        assert f'default     = "{cidr}"' in vars_tf
        for paid_toggle, expected_default in (
            ("enable_kms_cmk", "false"),
            ("enable_guardduty", "false"),
            ("enable_security_hub", "false"),
            ("enable_aws_config", "false"),
            ("enable_nat_gateway", "false"),
            ("enable_flow_logs", "false"),
            ("desired_count", "0"),
            ("enable_container_insights", "false"),
        ):
            pattern = rf'variable "{paid_toggle}" \{{.*?default\s*=\s*{expected_default}.*?nullable\s*=\s*false.*?\n\}}'
            assert re.search(pattern, vars_tf, flags=re.DOTALL), (
                f"{env_name} variable {paid_toggle!r} must default to {expected_default}"
            )

        # Strict OIDC trust boundaries per environment
        assert 'source = "../../modules/workload-foundation"' in main_tf
        assert f"oidc_allowed_environments         = {allowed_envs}" in main_tf
        assert f"oidc_allowed_branches             = {allowed_branches}" in main_tf
        assert f"oidc_allow_pull_requests          = {allow_prs}" in main_tf
        assert f'tfstate_key                       = "{state_key}"' in main_tf

        # Sanitized example files (zero 12-digit AWS account IDs)
        assert not re.search(r"\b\d{12}\b", tfvars_ex), f"hardcoded account ID in {env_name}/terraform.tfvars.example"
        assert not re.search(r"\b\d{12}\b", backend_ex), f"hardcoded account ID in {env_name}/backend.tfbackend.example"


def test_adr_0010_and_security_controls_entries_exist() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0010-multi-account-workload-foundations.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"

    controls_text = CONTROLS_DOC.read_text(encoding="utf-8")
    assert "Multi-Account Foundations" in controls_text
    assert "ADR-0010" in controls_text


def test_workload_foundation_terraform_native_tests() -> None:
    _run_module_tftest(FOUNDATION_DIR)
