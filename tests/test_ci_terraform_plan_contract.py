"""Contract and security guardrail tests for ADR-0005 CI terraform plan workflow."""

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
WORKFLOW_FILE = REPO_ROOT / ".github" / "workflows" / "terraform-plan-dev.yml"
DEV_DIR = REPO_ROOT / "infra" / "envs" / "dev"


def _extract_hcl_block(text: str, header_pattern: str) -> str:
    match = re.search(header_pattern, text)
    assert match is not None, f"missing HCL block matching {header_pattern!r}"
    brace_start = text.index("{", match.start())
    depth = 0
    for idx in range(brace_start, len(text)):
        ch = text[idx]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[brace_start + 1 : idx]
    raise AssertionError(f"unclosed HCL block matching {header_pattern!r}")


def test_ci_terraform_plan_workflow_triggers_and_security_controls() -> None:
    assert WORKFLOW_FILE.is_file(), "missing .github/workflows/terraform-plan-dev.yml"
    workflow = WORKFLOW_FILE.read_text(encoding="utf-8")

    # Safe triggers & fork-PR protection
    assert "pull_request:" in workflow
    assert "workflow_dispatch:" in workflow
    assert "pull_request_target" not in workflow, "never use pull_request_target on public repo"
    assert "github.event.pull_request.head.repo.full_name == github.repository" in workflow

    # Minimal permissions (no pull-requests: write or contents: write)
    assert "id-token: write" in workflow
    assert "contents: read" in workflow
    assert "contents: write" not in workflow
    assert "pull-requests: write" not in workflow

    # Lock-safe concurrency prevents orphaned .tflock objects
    assert "cancel-in-progress: false" in workflow

    # OIDC auth + Terraform 1.10 + partial S3 backend init + read-only plan + step summary
    assert "aws-actions/configure-aws-credentials@v6.3.2" in workflow
    assert "hashicorp/setup-terraform@v3" in workflow
    assert 'terraform_version: "~1.10"' in workflow
    assert "terraform_wrapper: false" in workflow
    assert "${{ vars.AWS_OIDC_ROLE_ARN }}" in workflow
    assert "${{ vars.AWS_REGION }}" in workflow
    assert "${{ vars.TF_STATE_BUCKET }}" in workflow
    assert "-backend-config=" in workflow
    assert "terraform -chdir=infra/envs/dev init" in workflow
    assert "terraform -chdir=infra/envs/dev plan" in workflow
    assert "$GITHUB_STEP_SUMMARY" in workflow

    # Strictly read-only: never apply or destroy in CI
    assert not re.search(r"\bterraform\b[^\n]*\b(apply|destroy)\b", workflow), (
        "CI plan workflow must never run terraform apply or destroy"
    )

    # Zero hardcoded AWS account IDs or ARNs
    assert not re.search(r"arn:aws", workflow), "hardcoded AWS ARN in workflow"
    assert not re.search(r"\b\d{12}\b", workflow), "hardcoded 12-digit AWS account ID in workflow"


def test_dev_ci_plan_iam_policy_is_least_privilege_and_zero_wildcard() -> None:
    main_tf = (DEV_DIR / "main.tf").read_text(encoding="utf-8")
    vars_tf = (DEV_DIR / "variables.tf").read_text(encoding="utf-8")

    # Validated, null-safe tfstate_bucket_name input
    var_block = _extract_hcl_block(vars_tf, r'variable\s+"tfstate_bucket_name"\s*\{')
    assert re.search(r'default\s*=\s*""', var_block)
    assert re.search(r"nullable\s*=\s*false", var_block)
    assert "validation" in var_block

    # Caller identity & partition data sources avoid circular module references
    assert 'data "aws_caller_identity" "current"' in main_tf
    assert 'data "aws_partition" "current"' in main_tf

    policy_block = _extract_hcl_block(
        main_tf, r'data\s+"aws_iam_policy_document"\s+"ci_plan_readonly"\s*\{'
    )

    # Zero wildcard actions or resources anywhere in policy document
    assert '"*"' not in policy_block, "ci_plan_readonly must not contain any wildcard '*'"
    assert "bootstrap/" not in policy_block, "dev CI policy must never reference bootstrap state"
    assert "prod/" not in policy_block, "dev CI policy must never reference prod state"

    # Verify required statements
    for sid in (
        "ListDevStateBucket",
        "ReadDevStateAndLock",
        "ManageDevLockfileOnly",
        "ReadDevGitHubOidcProvider",
        "ReadDevGitHubOidcRole",
    ):
        assert f'"{sid}"' in policy_block, f"missing IAM statement SID {sid!r}"

    # ListBucket must be conditioned on s3:prefix
    assert 'variable = "s3:prefix"' in policy_block

    # S3 PutObject / DeleteObject must be scoped EXCLUSIVELY to dev/terraform.tfstate.tflock
    lock_stmt = _extract_hcl_block(
        policy_block, r'statement\s*\{\s*sid\s*=\s*"ManageDevLockfileOnly"'
    )
    assert '"s3:PutObject"' in lock_stmt
    assert '"s3:DeleteObject"' in lock_stmt
    assert 'dev/terraform.tfstate.tflock"' in lock_stmt
    assert 'dev/terraform.tfstate"' not in lock_stmt, (
        "ManageDevLockfileOnly must NEVER grant write/delete on dev/terraform.tfstate"
    )

    # All IAM actions must be strictly read-only (Get* or List*)
    iam_actions = re.findall(r'"(iam:[^"]+)"', policy_block)
    assert iam_actions, "expected read-only IAM refresh actions in ci_plan_readonly"
    for action in iam_actions:
        assert action.startswith(("iam:Get", "iam:List")), (
            f"non-read-only IAM action {action!r} found in ci_plan_readonly"
        )

    # Policy must be wired into github_oidc_role inline_policy_json
    assert "data.aws_iam_policy_document.ci_plan_readonly[0].json" in main_tf


def test_dev_tfvars_example_documents_tfstate_bucket_name_sanitized() -> None:
    tfvars_example = (DEV_DIR / "terraform.tfvars.example").read_text(encoding="utf-8")
    assert 'tfstate_bucket_name = "<globally-unique-tfstate-bucket-name>"' in tfvars_example
    assert not re.search(r"\b\d{12}\b", tfvars_example)


def test_adr_0005_exists_and_is_indexed() -> None:
    adr_dir = REPO_ROOT / "docs" / "adr"
    adr_file = "ADR-0005-ci-terraform-plan-workflow.md"
    index_text = (adr_dir / "INDEX.md").read_text(encoding="utf-8")

    assert (adr_dir / adr_file).is_file(), f"missing {adr_file}"
    assert adr_file in index_text, f"{adr_file} not linked in docs/adr/INDEX.md"
