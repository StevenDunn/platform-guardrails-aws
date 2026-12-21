output "central_access_logs_bucket_id" {
  description = "Name (ID) of the centralized S3 server access logs bucket in the security account."
  value       = aws_s3_bucket.central_access_logs.id
}

output "central_access_logs_bucket_arn" {
  description = "ARN of the centralized S3 server access logs bucket in the security account."
  value       = aws_s3_bucket.central_access_logs.arn
}

output "access_analyzer_arn" {
  description = "ARN of the IAM Access Analyzer in the security account."
  value       = module.security_baseline.access_analyzer_arn
}

output "cloudtrail_arn" {
  description = "ARN of the multi-region CloudTrail trail in the security account."
  value       = module.security_baseline.cloudtrail_arn
}

output "cloudtrail_bucket_id" {
  description = "Name (ID) of the guarded CloudTrail S3 bucket in the security account."
  value       = module.security_baseline.cloudtrail_bucket_id
}

output "cloudtrail_bucket_arn" {
  description = "ARN of the guarded CloudTrail S3 bucket in the security account."
  value       = module.security_baseline.cloudtrail_bucket_arn
}

output "kms_key_arn" {
  description = "ARN of the optional security baseline KMS CMK (empty when enable_kms_cmk is false)."
  value       = module.security_baseline.kms_key_arn
}
