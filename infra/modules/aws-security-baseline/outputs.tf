output "access_analyzer_arn" {
  description = "ARN of the IAM Access Analyzer external-access analyzer."
  value       = aws_accessanalyzer_analyzer.this.arn
}

output "cloudtrail_arn" {
  description = "ARN of the multi-region CloudTrail trail (empty string when enable_cloudtrail is false)."
  value       = var.enable_cloudtrail ? aws_cloudtrail.this[0].arn : ""
}

output "cloudtrail_bucket_id" {
  description = "Name (ID) of the guarded CloudTrail S3 bucket (empty string when enable_cloudtrail is false)."
  value       = var.enable_cloudtrail ? module.cloudtrail_bucket[0].bucket_id : ""
}

output "cloudtrail_bucket_arn" {
  description = "ARN of the guarded CloudTrail S3 bucket (empty string when enable_cloudtrail is false)."
  value       = var.enable_cloudtrail ? module.cloudtrail_bucket[0].bucket_arn : ""
}

output "kms_key_arn" {
  description = "ARN of the optional baseline KMS CMK (empty string when enable_kms_cmk is false)."
  value       = var.enable_kms_cmk ? module.baseline_kms_key[0].key_arn : ""
}

output "guardduty_detector_id" {
  description = "ID of the optional GuardDuty detector (empty string when enable_guardduty is false)."
  value       = var.enable_guardduty ? aws_guardduty_detector.this[0].id : ""
}

output "security_hub_arn" {
  description = "ARN of the optional Security Hub account resource (empty string when enable_security_hub is false)."
  value       = var.enable_security_hub ? aws_securityhub_account.this[0].arn : ""
}
