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
