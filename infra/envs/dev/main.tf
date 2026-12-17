module "github_oidc_role" {
  source = "../../modules/github-oidc-role"

  create_oidc_provider       = var.create_oidc_provider
  existing_oidc_provider_arn = var.existing_oidc_provider_arn
  github_org                 = var.github_org
  github_org_id              = var.github_org_id
  github_repo                = var.github_repo
  github_repo_id             = var.github_repo_id
  allowed_subs               = var.allowed_subs
  role_name                  = var.role_name
  max_session_duration       = var.max_session_duration
  policy_arns                = var.policy_arns
  inline_policy_json         = var.inline_policy_json
  tags                       = var.tags
}