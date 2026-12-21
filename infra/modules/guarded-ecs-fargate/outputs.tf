output "cluster_id" {
  description = "ID of the guarded ECS Fargate cluster."
  value       = aws_ecs_cluster.this.id
}

output "cluster_arn" {
  description = "ARN of the guarded ECS Fargate cluster."
  value       = aws_ecs_cluster.this.arn
}

output "cluster_name" {
  description = "Name of the guarded ECS Fargate cluster."
  value       = aws_ecs_cluster.this.name
}

output "service_id" {
  description = "ID of the guarded ECS Fargate service."
  value       = aws_ecs_service.this.id
}

output "service_name" {
  description = "Name of the guarded ECS Fargate service."
  value       = aws_ecs_service.this.name
}

output "task_definition_arn" {
  description = "ARN of the hardened ECS Fargate task definition."
  value       = aws_ecs_task_definition.this.arn
}

output "task_execution_role_arn" {
  description = "ARN of the least-privilege ECS task execution IAM role."
  value       = aws_iam_role.execution.arn
}

output "task_role_arn" {
  description = "ARN of the separate least-privilege ECS runtime task IAM role."
  value       = aws_iam_role.task.arn
}

output "log_group_name" {
  description = "Name of the dedicated CloudWatch Log Group for ECS task logs."
  value       = aws_cloudwatch_log_group.this.name
}

output "log_group_arn" {
  description = "ARN of the dedicated CloudWatch Log Group for ECS task logs."
  value       = aws_cloudwatch_log_group.this.arn
}
