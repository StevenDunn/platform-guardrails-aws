variable "aws_region" {
  description = "AWS region where the Terraform state S3 bucket is provisioned."
  type        = string
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for remote Terraform state (validated by guarded-s3-bucket)."
  type        = string
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN for state bucket SSE-KMS encryption. Uses AWS-managed aws/s3 when empty."
  type        = string
  default     = ""
  nullable    = false
}

variable "noncurrent_version_expiration_days" {
  description = "Number of days to retain noncurrent Terraform state object versions (0 disables expiration)."
  type        = number
  default     = 90
  nullable    = false
}

variable "owner" {
  description = "Owner tag applied via provider default_tags in the bootstrap environment."
  type        = string
  default     = "platform-engineering"
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to bootstrap environment resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
