module "foundation" {
  source = "../../modules/workload-foundation"

  environment                       = "staging"
  name_prefix                       = var.name_prefix
  vpc_cidr                          = var.vpc_cidr
  availability_zones                = var.availability_zones
  public_subnet_cidrs               = var.public_subnet_cidrs
  private_app_subnet_cidrs          = var.private_app_subnet_cidrs
  private_data_subnet_cidrs         = var.private_data_subnet_cidrs
  enable_cloudtrail                 = var.enable_cloudtrail
  cloudtrail_bucket_name            = var.cloudtrail_bucket_name
  access_logs_bucket_name           = var.access_logs_bucket_name
  enable_kms_cmk                    = var.enable_kms_cmk
  enable_guardduty                  = var.enable_guardduty
  enable_security_hub               = var.enable_security_hub
  enable_aws_config                 = var.enable_aws_config
  enable_cloudtrail_cloudwatch_logs = var.enable_cloudtrail_cloudwatch_logs
  enable_nat_gateway                = var.enable_nat_gateway
  interface_endpoints               = var.interface_endpoints
  enable_flow_logs                  = var.enable_flow_logs
  desired_count                     = var.desired_count
  enable_container_insights         = var.enable_container_insights
  create_oidc_provider              = var.create_oidc_provider
  existing_oidc_provider_arn        = var.existing_oidc_provider_arn
  github_org                        = var.github_org
  github_org_id                     = var.github_org_id
  github_repo                       = var.github_repo
  github_repo_id                    = var.github_repo_id
  oidc_role_name                    = var.role_name
  oidc_allowed_environments         = ["staging"]
  oidc_allowed_branches             = ["main"]
  oidc_allow_pull_requests          = false
  tfstate_bucket_name               = var.tfstate_bucket_name
  tfstate_key                       = "staging/terraform.tfstate"
  tfstate_kms_key_arn               = var.tfstate_kms_key_arn
  tags                              = var.tags
}

module "app_deploy_oidc_role" {
  count  = var.enable_app_deploy_role ? 1 : 0
  source = "../../modules/app-deploy-oidc-role"

  role_name                  = var.app_deploy_role_name
  existing_oidc_provider_arn = module.foundation.oidc_provider_arn
  github_org                 = var.app_github_org
  github_org_id              = var.app_github_org_id
  github_repo                = var.app_github_repo
  github_repo_id             = var.app_github_repo_id
  allowed_environments       = ["staging"]
  allowed_branches           = ["main"]
  app_name_prefix            = var.app_name_prefix
  ecr_repository_arn         = module.foundation.ecr_repository_arn
  tfstate_bucket_name        = var.tfstate_bucket_name
  tfstate_kms_key_arn        = var.tfstate_kms_key_arn
  tags                       = var.tags
}
