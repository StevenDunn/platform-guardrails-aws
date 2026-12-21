output "repository_arn" {
  description = "ARN of the guarded Amazon ECR repository."
  value       = aws_ecr_repository.this.arn
}

output "repository_url" {
  description = "Registry URL of the guarded Amazon ECR repository."
  value       = aws_ecr_repository.this.repository_url
}

output "repository_name" {
  description = "Name of the guarded Amazon ECR repository."
  value       = aws_ecr_repository.this.name
}

output "registry_id" {
  description = "AWS account ID (registry ID) hosting the ECR repository."
  value       = aws_ecr_repository.this.registry_id
}
