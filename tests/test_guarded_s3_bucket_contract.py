"""Contract, security guardrail, and Terraform unit tests for guarded-s3-bucket."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-s3-bucket"


def test_guarded_s3_module_files_exist() -> None:
    for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
        assert (MODULE_DIR / filename).is_file(), f"missing module file: {filename}"


def test_guarded_s3_pessimistic_version_constraints() -> None:
    versions_tf = (MODULE_DIR / "versions.tf").read_text(encoding="utf-8")

    assert 'required_version = "~>' in versions_tf
    assert 'version = "~>' in versions_tf


def test_guarded_s3_security_invariants() -> None:
    main_tf = (MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    # Non-negotiable public access block (all four flags hardcoded true)
    for flag in (
        "block_public_acls",
        "block_public_policy",
        "ignore_public_acls",
        "restrict_public_buckets",
    ):
        assert re.search(rf"{flag}\s*=\s*true", main_tf), f"{flag} must be hardcoded true"

    # ACLs disabled via BucketOwnerEnforced
    assert 'object_ownership = "BucketOwnerEnforced"' in main_tf

    # Versioning uses Enabled / Suspended (never AWS-rejected Disabled)
    assert '"Enabled" : "Suspended"' in main_tf

    # SSE-KMS with S3 Bucket Keys
    assert 'sse_algorithm     = "aws:kms"' in main_tf
    assert "bucket_key_enabled = true" in main_tf

    # TLS-only bucket policy guardrail
    assert 'sid     = "DenyInsecureTransport"' in main_tf
    assert 'effect  = "Deny"' in main_tf
    assert 'variable = "aws:SecureTransport"' in main_tf
    assert 'values   = ["false"]' in main_tf

    # Fail-safe force_destroy default and nullable = false on all optional inputs
    assert re.search(
        r'variable "force_destroy" \{.*?default\s*=\s*false.*?nullable\s*=\s*false.*?\n\}',
        vars_tf,
        flags=re.DOTALL,
    )
    for var_name in (
        "tags",
        "enable_versioning",
        "force_destroy",
        "kms_key_arn",
        "abort_incomplete_multipart_upload_days",
        "noncurrent_version_expiration_days",
        "logging_target_bucket",
        "logging_target_prefix",
        "additional_policy_json",
    ):
        pattern = rf'variable "{var_name}" \{{.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"variable {var_name!r} should declare nullable = false"
        )


def test_adr_0003_exists_and_is_indexed() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / "ADR-0003-guarded-s3-bucket.md").is_file()
    assert "ADR-0003-guarded-s3-bucket.md" in index_text


def test_guarded_s3_terraform_native_module_tests() -> None:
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
