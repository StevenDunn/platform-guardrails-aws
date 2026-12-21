"""Contract, security guardrail, and Terraform unit tests for ADR-0009 container & OIDC modules."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
ECR_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-ecr-repo"
ECS_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "guarded-ecs-fargate"
OIDC_MODULE_DIR = REPO_ROOT / "infra" / "modules" / "github-oidc-role"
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


def test_phase_6b_module_files_exist() -> None:
    for module_dir in (ECR_MODULE_DIR, ECS_MODULE_DIR):
        for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
            assert (module_dir / filename).is_file(), f"missing {module_dir.name}/{filename}"


def test_guarded_ecr_repo_guardrails() -> None:
    versions_tf = (ECR_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (ECR_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (ECR_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf

    # Hardcoded immutable tags, scan-on-push, and bounded lifecycle policy
    assert 'image_tag_mutability = "IMMUTABLE"' in main_tf
    assert "scan_on_push = true" in main_tf
    assert 'resource "aws_ecr_lifecycle_policy" "this"' in main_tf
    assert "aws:PrincipalOrgID" in main_tf

    # Safe deletion protection default
    assert re.search(
        r'variable "force_delete" \{.*?default\s*=\s*false.*?nullable\s*=\s*false.*?\n\}',
        vars_tf,
        flags=re.DOTALL,
    )


def test_guarded_ecs_fargate_hardening_and_zero_cost_defaults() -> None:
    versions_tf = (ECS_MODULE_DIR / "versions.tf").read_text(encoding="utf-8")
    main_tf = (ECS_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (ECS_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")

    assert 'required_version = "~> 1.9"' in versions_tf
    assert 'version = "~> 5.0"' in versions_tf

    # Hardcoded container runtime & networking guardrails
    assert "assign_public_ip = false" in main_tf
    assert "assign_public_ip = true" not in main_tf
    assert main_tf.count("readonlyRootFilesystem = true") == 2
    assert main_tf.count("privileged             = false") == 2
    assert main_tf.count('drop = ["ALL"]') == 2
    assert 'platform_version       = "LATEST"' in main_tf

    # Separate execution and task IAM roles with confused-deputy protection
    assert 'resource "aws_iam_role" "execution"' in main_tf
    assert 'resource "aws_iam_role" "task"' in main_tf
    assert 'variable = "aws:SourceAccount"' in main_tf
    assert 'variable = "aws:SourceArn"' in main_tf

    # Zero-cost idle and least-privilege defaults
    for var_name, expected_default in (
        ("desired_count", "0"),
        ("enable_container_insights", "false"),
        ("enable_execute_command", "false"),
        ("container_user", '"65532:65532"'),
    ):
        pattern = rf'variable "{var_name}" \{{.*?default\s*=\s*{re.escape(expected_default)}.*?nullable\s*=\s*false.*?\n\}}'
        assert re.search(pattern, vars_tf, flags=re.DOTALL), (
            f"{var_name!r} must default to {expected_default} with nullable = false"
        )


def test_github_oidc_role_environment_claim_extension() -> None:
    vars_tf = (OIDC_MODULE_DIR / "variables.tf").read_text(encoding="utf-8")
    main_tf = (OIDC_MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    outputs_tf = (OIDC_MODULE_DIR / "outputs.tf").read_text(encoding="utf-8")

    for var_name in ("allowed_branches", "allowed_environments", "allow_pull_requests"):
        assert f'variable "{var_name}"' in vars_tf
    assert ":environment:" not in main_tf or "${local.repo_sub_prefix}environment:${env}" in main_tf
    assert "${local.repo_sub_prefix}environment:${env}" in main_tf
    assert 'output "effective_subs"' in outputs_tf


def test_adr_0009_and_security_controls_entries_exist() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0009-guarded-ecs-ecr-and-oidc-environments.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"

    controls_text = CONTROLS_DOC.read_text(encoding="utf-8")
    assert "Supply Chain (ECR)" in controls_text
    assert "Container Runtime (ECS)" in controls_text


def test_guarded_ecr_repo_terraform_native_tests() -> None:
    _run_module_tftest(ECR_MODULE_DIR)


def test_guarded_ecs_fargate_terraform_native_tests() -> None:
    _run_module_tftest(ECS_MODULE_DIR)
