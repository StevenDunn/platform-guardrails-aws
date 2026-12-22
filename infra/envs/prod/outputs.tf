output "account_id" {
  description = "AWS account ID where the prod foundation is deployed."
  value       = module.foundation.account_id
}

output "environment" {
  description = "Environment name."
  value       = module.foundation.environment
}

output "vpc_id" {
  description = "ID of the prod guarded VPC."
  value       = module.foundation.vpc_id
}

output "vpc_cidr_block" {
  description = "Primary IPv4 CIDR block of the prod VPC."
  value       = module.foundation.vpc_cidr_block
}

output "public_subnet_ids" {
  description = "Public subnet IDs in prod."
  value       = module.foundation.public_subnet_ids
}

output "private_app_subnet_ids" {
  description = "Private application subnet IDs in prod."
  value       = module.foundation.private_app_subnet_ids
}

output "private_data_subnet_ids" {
  description = "Isolated private data subnet IDs in prod."
  value       = module.foundation.private_data_subnet_ids
}

output "db_subnet_group_name" {
  description = "Name of the prod private data DB subnet group."
  value       = module.foundation.db_subnet_group_name
}

output "app_security_group_id" {
  description = "ID of the prod private application security group."
  value       = module.foundation.app_security_group_id
}

output "ecr_repository_url" {
  description = "URL of the prod guarded Amazon ECR repository."
  value       = module.foundation.ecr_repository_url
}

output "ecr_repository_arn" {
  description = "ARN of the prod guarded Amazon ECR repository."
  value       = module.foundation.ecr_repository_arn
}

output "ecs_cluster_name" {
  description = "Name of the prod ECS Fargate cluster."
  value       = module.foundation.ecs_cluster_name
}

output "ecs_cluster_arn" {
  description = "ARN of the prod ECS Fargate cluster."
  value       = module.foundation.ecs_cluster_arn
}

output "ecs_service_name" {
  description = "Name of the prod ECS Fargate service."
  value       = module.foundation.ecs_service_name
}

output "ecs_task_execution_role_arn" {
  description = "ARN of the prod ECS task execution IAM role."
  value       = module.foundation.ecs_task_execution_role_arn
}

output "ecs_task_role_arn" {
  description = "ARN of the prod ECS task IAM role."
  value       = module.foundation.ecs_task_role_arn
}

output "github_oidc_role_arn" {
  description = "ARN of the prod GitHub Actions OIDC plan IAM role."
  value       = module.foundation.github_oidc_role_arn
}

output "github_oidc_effective_subs" {
  description = "Resolved OIDC subject claims permitted to assume the prod role."
  value       = module.foundation.github_oidc_effective_subs
}

output "cloudtrail_arn" {
  description = "ARN of the prod CloudTrail trail."
  value       = module.foundation.cloudtrail_arn
}

output "cloudtrail_bucket_id" {
  description = "ID of the prod CloudTrail S3 bucket."
  value       = module.foundation.cloudtrail_bucket_id
}

output "app_deploy_oidc_role_arn" {
  description = "ARN of the dedicated app-scoped GitHub Actions deploy OIDC role (empty when disabled)."
  value       = try(module.app_deploy_oidc_role[0].role_arn, "")
}

output "app_deploy_oidc_effective_subs" {
  description = "Resolved immutable OIDC subject claims for the app-scoped deploy role."
  value       = try(module.app_deploy_oidc_role[0].effective_subs, [])
}
