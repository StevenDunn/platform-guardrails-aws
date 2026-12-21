output "key_id" {
  description = "ID of the guarded KMS key."
  value       = aws_kms_key.this.key_id
}

output "key_arn" {
  description = "ARN of the guarded KMS key."
  value       = aws_kms_key.this.arn
}

output "alias_name" {
  description = "Full alias name (alias/...) of the guarded KMS key."
  value       = aws_kms_alias.this.name
}

output "alias_arn" {
  description = "ARN of the guarded KMS key alias."
  value       = aws_kms_alias.this.arn
}
