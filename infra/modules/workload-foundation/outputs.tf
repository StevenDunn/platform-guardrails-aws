output "account_id" {
  description = "AWS account ID where this workload foundation is deployed."
  value       = local.account_id
}

output "environment" {
  description = "Workload environment name."
  value       = var.environment
}

output "vpc_id" {
  description = "ID of the guarded VPC."
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "Primary IPv4 CIDR block of the guarded VPC."
  value       = module.vpc.vpc_cidr_block
}

output "public_subnet_ids" {
  description = "Public subnet IDs."
  value       = module.vpc.public_subnet_ids
}

output "private_app_subnet_ids" {
  description = "Private application subnet IDs."
  value       = module.vpc.private_app_subnet_ids
}

output "private_data_subnet_ids" {
  description = "Isolated private data subnet IDs."
  value       = module.vpc.private_data_subnet_ids
}

output "db_subnet_group_name" {
  description = "Name of the private data DB subnet group."
  value       = module.vpc.db_subnet_group_name
}

output "app_security_group_id" {
  description = "ID of the private application security group."
  value       = module.app_security_group.security_group_id
}

output "ecr_repository_url" {
  description = "URL of the guarded Amazon ECR repository."
  value       = module.ecr_repo.repository_url
}

output "ecr_repository_arn" {
  description = "ARN of the guarded Amazon ECR repository."
  value       = module.ecr_repo.repository_arn
}

output "ecs_cluster_name" {
  description = "Name of the guarded ECS Fargate cluster."
  value       = module.ecs_fargate.cluster_name
}

output "ecs_cluster_arn" {
  description = "ARN of the guarded ECS Fargate cluster."
  value       = module.ecs_fargate.cluster_arn
}

output "ecs_service_name" {
  description = "Name of the guarded ECS Fargate service."
  value       = module.ecs_fargate.service_name
}

output "ecs_task_execution_role_arn" {
  description = "ARN of the ECS task execution IAM role."
  value       = module.ecs_fargate.task_execution_role_arn
}

output "ecs_task_role_arn" {
  description = "ARN of the separate ECS task IAM role."
  value       = module.ecs_fargate.task_role_arn
}

output "github_oidc_role_arn" {
  description = "ARN of this environment's GitHub Actions OIDC plan role."
  value       = module.github_oidc_role.role_arn
}

output "github_oidc_effective_subs" {
  description = "Resolved OIDC subject claims permitted to assume this environment's GitHub Actions role."
  value       = module.github_oidc_role.effective_subs
}

output "oidc_provider_arn" {
  description = "ARN of this account's GitHub Actions OIDC identity provider."
  value       = module.github_oidc_role.oidc_provider_arn
}

output "cloudtrail_arn" {
  description = "ARN of this account's CloudTrail trail (empty if disabled)."
  value       = module.security_baseline.cloudtrail_arn
}

output "cloudtrail_bucket_id" {
  description = "ID of this account's CloudTrail S3 bucket (empty if disabled)."
  value       = module.security_baseline.cloudtrail_bucket_id
}
