data "aws_caller_identity" "current" {}

locals {
  name_prefix      = "preview-pr-${var.pr_number}"
  cidr_third_octet = (var.pr_number % 64) * 4
  vpc_cidr         = "10.40.${local.cidr_third_octet}.0/22"

  public_subnet_cidrs       = [cidrsubnet(local.vpc_cidr, 3, 0), cidrsubnet(local.vpc_cidr, 3, 1)]
  private_app_subnet_cidrs  = [cidrsubnet(local.vpc_cidr, 3, 2), cidrsubnet(local.vpc_cidr, 3, 3)]
  private_data_subnet_cidrs = [cidrsubnet(local.vpc_cidr, 3, 4), cidrsubnet(local.vpc_cidr, 3, 5)]

  effective_tags = merge(var.tags, {
    PreviewPR = "pr-${var.pr_number}"
    Ephemeral = "true"
  })
}

module "vpc" {
  source = "../../modules/guarded-vpc"

  name_prefix                      = local.name_prefix
  vpc_cidr                         = local.vpc_cidr
  availability_zones               = var.availability_zones
  public_subnet_cidrs              = local.public_subnet_cidrs
  private_app_subnet_cidrs         = local.private_app_subnet_cidrs
  private_data_subnet_cidrs        = local.private_data_subnet_cidrs
  create_db_subnet_group           = false
  enable_s3_gateway_endpoint       = true
  enable_dynamodb_gateway_endpoint = true
  enable_nat_gateway               = false
  interface_endpoints              = []
  enable_flow_logs                 = false
  tags                             = local.effective_tags
}

module "app_security_group" {
  source = "../../modules/guarded-security-group"

  name                     = "${local.name_prefix}-app-sg"
  description              = "Private application security group for ephemeral PR #${var.pr_number} preview workloads."
  vpc_id                   = module.vpc.vpc_id
  allow_public_web_ingress = false

  ingress_rules = {
    internal_app_http = {
      description = "Allow application traffic from the isolated preview VPC CIDR only."
      ip_protocol = "tcp"
      from_port   = var.container_port
      to_port     = var.container_port
      cidr_ipv4   = local.vpc_cidr
    }
  }

  egress_rules = {
    vpc_https = {
      description = "Allow HTTPS egress within the isolated preview VPC CIDR only."
      ip_protocol = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = local.vpc_cidr
    }
  }

  tags = local.effective_tags
}

module "ecr_repo" {
  source = "../../modules/guarded-ecr-repo"

  name         = "${local.name_prefix}-app"
  force_delete = true
  tags         = local.effective_tags
}

module "ecs_fargate" {
  source = "../../modules/guarded-ecs-fargate"

  name_prefix               = local.name_prefix
  private_subnet_ids        = module.vpc.private_app_subnet_ids
  security_group_ids        = [module.app_security_group.security_group_id]
  container_image           = var.container_image
  container_port            = var.container_port
  desired_count             = var.desired_count
  enable_container_insights = false
  enable_execute_command    = false
  ecr_repository_arns       = [module.ecr_repo.repository_arn]
  permissions_boundary_arn  = var.preview_role_permissions_boundary_arn
  tags                      = local.effective_tags
}
