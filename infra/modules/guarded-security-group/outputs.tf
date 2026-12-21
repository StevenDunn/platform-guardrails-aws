output "security_group_id" {
  description = "ID of the guarded security group."
  value       = aws_security_group.this.id
}

output "security_group_arn" {
  description = "ARN of the guarded security group."
  value       = aws_security_group.this.arn
}

output "security_group_name" {
  description = "Name of the guarded security group."
  value       = aws_security_group.this.name
}
