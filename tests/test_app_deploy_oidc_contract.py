"""Contract tests for ADR-0015 app-scoped GitHub Actions deploy OIDC role."""

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_DIR = REPO_ROOT / "infra" / "modules" / "app-deploy-oidc-role"


def test_app_deploy_oidc_role_module_guardrails() -> None:
    for filename in ("versions.tf", "variables.tf", "main.tf", "outputs.tf"):
        assert (MODULE_DIR / filename).is_file(), f"missing app-deploy-oidc-role/{filename}"

    main_tf = (MODULE_DIR / "main.tf").read_text(encoding="utf-8")
    assert "create_oidc_provider       = false" in main_tf
    assert "allow_pull_requests        = false" in main_tf
    assert 'variable = "iam:PassedToService"' in main_tf
    assert '"ecs-tasks.amazonaws.com"' in main_tf
    assert '"codedeploy.amazonaws.com"' in main_tf
    assert "organizations:" not in main_tf
    assert "cloudtrail:" not in main_tf
    assert "iam:CreateAccessKey" not in main_tf


def test_workload_envs_wire_app_deploy_oidc_role_generically_with_prod_env_only() -> None:
    for env in ("dev", "staging", "prod"):
        env_dir = REPO_ROOT / "infra" / "envs" / env
        main_tf = (env_dir / "main.tf").read_text(encoding="utf-8")
        vars_tf = (env_dir / "variables.tf").read_text(encoding="utf-8")
        outputs_tf = (env_dir / "outputs.tf").read_text(encoding="utf-8")

        assert 'module "app_deploy_oidc_role"' in main_tf
        assert 'output "app_deploy_oidc_role_arn"' in outputs_tf

        # Portability: no personal GitHub org/repo IDs hardcoded as variable defaults
        for var_name in (
            "app_github_org",
            "app_github_org_id",
            "app_github_repo",
            "app_github_repo_id",
        ):
            block = vars_tf.split(f'variable "{var_name}"')[1].split("}")[0]
            assert 'default     = ""' in block, f"{var_name} must default to empty string for portability"

    prod_main = (REPO_ROOT / "infra" / "envs" / "prod" / "main.tf").read_text(encoding="utf-8")
    assert 'allowed_environments       = ["prod"]' in prod_main
    assert "allowed_branches           = []" in prod_main
