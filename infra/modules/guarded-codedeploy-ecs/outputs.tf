output "app_name" {
  description = "Name of the AWS CodeDeploy ECS application."
  value       = aws_codedeploy_app.this.name
}

output "deployment_group_name" {
  description = "Name of the AWS CodeDeploy deployment group."
  value       = aws_codedeploy_deployment_group.this.deployment_group_name
}

output "deployment_group_arn" {
  description = "ARN of the AWS CodeDeploy deployment group."
  value       = aws_codedeploy_deployment_group.this.arn
}

output "service_role_arn" {
  description = "ARN of the least-privilege CodeDeploy ECS IAM service role."
  value       = aws_iam_role.codedeploy.arn
}
