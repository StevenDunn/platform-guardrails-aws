"""Contract and guardrail tests for ADR-0004 remote Terraform state backend."""

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
BOOTSTRAP_DIR = REPO_ROOT / "infra" / "envs" / "bootstrap"
DEV_DIR = REPO_ROOT / "infra" / "envs" / "dev"
GITIGNORE = REPO_ROOT / ".gitignore"


def _extract_backend_s3_block(versions_tf: str) -> str:
    match = re.search(r'backend\s+"s3"\s*\{(.*?)\n\s*\}', versions_tf, flags=re.DOTALL)
    assert match is not None, 'expected a backend "s3" block in versions.tf'
    return match.group(1)


def test_bootstrap_and_dev_backend_files_exist() -> None:
    for filename in (
        "versions.tf",
        "variables.tf",
        "main.tf",
        "outputs.tf",
        "terraform.tfvars.example",
        "backend.tfbackend.example",
    ):
        assert (BOOTSTRAP_DIR / filename).is_file(), f"missing bootstrap file: {filename}"

    for filename in ("versions.tf", "backend.tfbackend.example"):
        assert (DEV_DIR / filename).is_file(), f"missing dev backend file: {filename}"


def test_gitignore_excludes_tfbackend_and_state_files() -> None:
    lines = {line.strip() for line in GITIGNORE.read_text(encoding="utf-8").splitlines()}
    for pattern in ("*.tfbackend", "*.tfstate", "*.tfstate.*", "*.tfvars"):
        assert pattern in lines, f".gitignore must exclude {pattern!r}"


def test_bootstrap_module_wiring_and_guardrails() -> None:
    main_tf = (BOOTSTRAP_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (BOOTSTRAP_DIR / "variables.tf").read_text(encoding="utf-8")
    outputs_tf = (BOOTSTRAP_DIR / "outputs.tf").read_text(encoding="utf-8")

    # Dogfoods guarded-s3-bucket with non-negotiable state durability settings
    assert 'source = "../../modules/guarded-s3-bucket"' in main_tf
    assert re.search(r"\benable_versioning\s*=\s*true\b", main_tf)
    assert re.search(r"\bforce_destroy\s*=\s*false\b", main_tf)

    # Null-safety on all optional inputs with defaults
    for var_name in (
        "kms_key_arn",
        "noncurrent_version_expiration_days",
        "owner",
        "tags",
    ):
        pattern = rf'variable "{var_name}" \{{.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"bootstrap variable {var_name!r} should declare nullable = false"
        )

    # Expected outputs for Phase 4 least-privilege IAM policy wiring
    for output_name in (
        "state_bucket_id",
        "state_bucket_arn",
        "state_bucket_regional_domain_name",
    ):
        assert f'output "{output_name}"' in outputs_tf


def test_root_envs_pin_terraform_1_10_and_native_s3_lockfile() -> None:
    expected_envs = {
        "bootstrap": (BOOTSTRAP_DIR / "versions.tf", "bootstrap/terraform.tfstate"),
        "dev": (DEV_DIR / "versions.tf", "dev/terraform.tfstate"),
    }

    seen_keys: set[str] = set()
    for env_name, (versions_path, expected_key) in expected_envs.items():
        text = versions_path.read_text(encoding="utf-8")

        assert 'required_version = "~> 1.10"' in text, (
            f"{env_name} versions.tf must pin Terraform ~> 1.10 for use_lockfile = true"
        )
        assert 'version = "~> 5.0"' in text, (
            f"{env_name} versions.tf must pin AWS provider ~> 5.0"
        )
        assert "default_tags" in text
        assert f'Environment = "{env_name}"' in text
        for required_tag in ("Project", "Environment", "ManagedBy", "Owner"):
            assert required_tag in text, f"{env_name} default_tags missing {required_tag}"

        backend_body = _extract_backend_s3_block(text)
        assert re.search(rf'\bkey\s*=\s*"{re.escape(expected_key)}"', backend_body), (
            f"{env_name} backend key must be {expected_key!r}"
        )
        assert re.search(r"\bencrypt\s*=\s*true\b", backend_body), (
            f"{env_name} backend must enforce encrypt = true"
        )
        assert re.search(r"\buse_lockfile\s*=\s*true\b", backend_body), (
            f"{env_name} backend must enforce native S3 lockfile (use_lockfile = true)"
        )
        assert "dynamodb_table" not in backend_body, (
            f"{env_name} backend must not use deprecated dynamodb_table (ADR-0004)"
        )
        assert not re.search(r"\bbucket\s*=", backend_body), (
            f"{env_name} backend must not hardcode bucket name in versions.tf"
        )
        assert not re.search(r"\bregion\s*=", backend_body), (
            f"{env_name} backend must supply region via partial *.tfbackend config"
        )

        seen_keys.add(expected_key)

    assert len(seen_keys) == len(expected_envs), "each root environment must use a unique state key"


def test_example_templates_have_no_hardcoded_account_ids_or_real_buckets() -> None:
    example_files = [
        BOOTSTRAP_DIR / "terraform.tfvars.example",
        BOOTSTRAP_DIR / "backend.tfbackend.example",
        DEV_DIR / "backend.tfbackend.example",
    ]
    for path in example_files:
        text = path.read_text(encoding="utf-8")
        assert not re.search(r"\b\d{12}\b", text), f"hardcoded 12-digit AWS account ID in {path}"
        assert "<globally-unique-tfstate-bucket-name>" in text, (
            f"{path} should use a sanitized placeholder for the state bucket name"
        )


def test_adr_0004_exists_and_is_indexed() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0004-remote-terraform-state.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"
