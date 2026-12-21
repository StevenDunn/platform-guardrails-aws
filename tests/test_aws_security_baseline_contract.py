"""Contract, security guardrail, and Terraform unit tests for ADR-0007."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
KMS_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-kms-key"
BASELINE_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "aws-security-baseline"
SECURITY_ENV_DIR = REPO_ROOT / "infra" / "envs" / "security"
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


def test_phase_5b_files_exist() -> None:
    for directory in (KMS_MODULE_DIR, BASELINE_MODULE_DIR, SECURITY_ENV_DIR):
        for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
            assert (directory / filename).is_file(), f"missing {directory.name}/{filename}"

    for filename in ("terraform.tfvars.example", "backend.tfbackend.example"):
        assert (SECURITY_ENV_DIR / filename).is_file(), f"missing security/{filename}"

    assert CONTROLS_DOC.is_file(), "missing docs/SECURITY_CONTROLS.md"


def test_guarded_kms_key_security_invariants() -> None:
    versions_tf = (KMS_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (KMS_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (KMS_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf
    assert re.search(r"\benable_key_rotation\s*=\s*true\b", main_tf)
    assert 'identifiers = ["*"]' not in main_tf, "KMS key policy must never allow wildcard principals"
    assert 'variable = "aws:SourceAccount"' in main_tf
    assert "var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30" in vars_tf


def test_aws_security_baseline_guardrails_and_zero_cost_defaults() -> None:
    versions_tf = (BASELINE_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (BASELINE_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (BASELINE_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf

    # Always-on $0.00/mo account guardrails
    for flag in (
        "block_public_acls",
        "block_public_policy",
        "ignore_public_acls",
        "restrict_public_buckets",
    ):
        assert re.search(rf"{flag}\s*=\s*true", main_tf)
    assert 'resource "aws_ebs_encryption_by_default" "this"' in main_tf
    assert "minimum_password_length        = 14" in main_tf
    assert 'resource "aws_accessanalyzer_analyzer" "this"' in main_tf
    assert "is_multi_region_trail         = true" in main_tf
    assert "enable_log_file_validation    = true" in main_tf
    assert 'source = "../guarded-s3-bucket"' in main_tf
    assert 'source = "../guarded-kms-key"' in main_tf

    # All 5 paid toggles MUST default to false and declare nullable = false
    for toggle in (
        "enable_kms_cmk",
        "enable_guardduty",
        "enable_security_hub",
        "enable_aws_config",
        "enable_cloudtrail_cloudwatch_logs",
    ):
        pattern = rf'variable "{toggle}" \{{.*?default\s*=\s*false.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"paid toggle {toggle!r} must default to false with nullable = false"
        )


def test_security_env_cross_account_backend_and_sanitized_examples() -> None:
    versions_tf = (SECURITY_ENV_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (SECURITY_ENV_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (SECURITY_ENV_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.10"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf
    assert "assume_role" in versions_tf
    assert "OrganizationAccountAccessRole" in versions_tf
    assert 'Environment = "security"' in versions_tf

    backend_match = re.search(r'backend\s+"s3"\s*\{(.*?)\n\s*\}', versions_tf, flags=re.DOTALL)
    assert backend_match is not None
    backend_body = backend_match.group(1)
    assert re.search(r'\bkey\s*=\s*"security/terraform\.tfstate"', backend_body)
    assert re.search(r"\bencrypt\s*=\s*true\b", backend_body)
    assert re.search(r"\buse_lockfile\s*=\s*true\b", backend_body)
    assert "dynamodb_table" not in backend_body
    assert not re.search(r"\bbucket\s*=", backend_body)

    # Central access logs destination bucket must use AES256 (AWS S3 logging requirement) + hard privacy
    assert 'sse_algorithm = "AES256"' in main_tf
    assert 'object_ownership = "BucketOwnerEnforced"' in main_tf
    assert 'identifiers = ["logging.s3.amazonaws.com"]' in main_tf
    assert 'source = "../../modules/aws-security-baseline"' in main_tf

    # All paid toggles default false in security env too
    for toggle in (
        "enable_kms_cmk",
        "enable_guardduty",
        "enable_security_hub",
        "enable_aws_config",
        "enable_cloudtrail_cloudwatch_logs",
    ):
        pattern = rf'variable "{toggle}" \{{.*?default\s*=\s*false.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL)

    # Sanitized examples (zero 12-digit AWS account IDs)
    for filename in ("terraform.tfvars.example", "backend.tfbackend.example"):
        text = (SECURITY_ENV_DIR / filename).read_text(encoding="utf-8")
        assert not re.search(r"\b\d{12}\b", text), f"hardcoded account ID in security/{filename}"


def test_adr_0007_and_security_controls_matrix_exist() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0007-aws-security-baseline.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"

    controls_text = CONTROLS_DOC.read_text(encoding="utf-8")
    for required_section in ("CIS AWS Foundations Benchmark v3.0", "2.1.4", "2.2.1", "3.1 / 3.2", "3.6"):
        assert required_section in controls_text


def test_guarded_kms_key_terraform_native_tests() -> None:
    _run_module_tftest(KMS_MODULE_DIR)


def test_aws_security_baseline_terraform_native_tests() -> None:
    _run_module_tftest(BASELINE_MODULE_DIR)
