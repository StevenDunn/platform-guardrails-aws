output "account_id" {
  description = "AWS account ID where the ephemeral PR preview is deployed."
  value       = data.aws_caller_identity.current.account_id
}

output "pr_number" {
  description = "Pull request number associated with this ephemeral preview stack."
  value       = var.pr_number
}

output "name_prefix" {
  description = "Resource naming prefix for this ephemeral preview stack."
  value       = local.name_prefix
}

output "vpc_id" {
  description = "ID of the isolated preview VPC."
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "Deterministic /22 VPC CIDR block allocated to this PR preview."
  value       = module.vpc.vpc_cidr_block
}

output "app_security_group_id" {
  description = "ID of the preview private application security group."
  value       = module.app_security_group.security_group_id
}

output "ecr_repository_url" {
  description = "URL of the ephemeral preview ECR repository."
  value       = module.ecr_repo.repository_url
}

output "ecs_cluster_name" {
  description = "Name of the ephemeral preview ECS Fargate cluster."
  value       = module.ecs_fargate.cluster_name
}

output "ecs_service_name" {
  description = "Name of the ephemeral preview ECS Fargate service."
  value       = module.ecs_fargate.service_name
}
