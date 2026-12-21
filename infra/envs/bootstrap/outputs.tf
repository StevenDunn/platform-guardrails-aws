output "state_bucket_id" {
  description = "Name (ID) of the Terraform state S3 bucket."
  value       = module.tfstate_bucket.bucket_id
}

output "state_bucket_arn" {
  description = "ARN of the Terraform state S3 bucket."
  value       = module.tfstate_bucket.bucket_arn
}

output "state_bucket_regional_domain_name" {
  description = "Regional domain name of the Terraform state S3 bucket."
  value       = module.tfstate_bucket.bucket_regional_domain_name
}

output "state_kms_key_arn" {
  description = "ARN of the shared customer-managed KMS key encrypting Terraform state (empty when disabled)."
  value       = local.effective_kms_key_arn
}

output "state_kms_key_alias_arn" {
  description = "ARN of the shared Terraform state KMS key alias (empty when not created by bootstrap)."
  value       = local.create_state_cmk ? module.tfstate_kms_key[0].alias_arn : ""
}
