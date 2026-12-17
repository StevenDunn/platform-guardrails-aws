variable "bucket_name" {
  description = "Globally unique name for the guarded S3 bucket (3-63 lowercase letters, numbers, dots, or hyphens)."
  type        = string

  validation {
    condition = alltrue([
      can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name)),
      !strcontains(var.bucket_name, ".."),
      !can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.bucket_name)),
    ])
    error_message = "bucket_name must be 3-63 lowercase alphanumeric characters (or dots/hyphens), contain no consecutive dots, and not be formatted as an IP address."
  }
}

variable "tags" {
  description = "Additional tags applied to the S3 bucket and supporting resources."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "enable_versioning" {
  description = "Whether to enable S3 bucket versioning (sets status to Suspended when false)."
  type        = bool
  default     = true
  nullable    = false
}

variable "force_destroy" {
  description = "Whether all objects should be deleted from the bucket when destroying it. Defaults to false to prevent accidental data loss."
  type        = bool
  default     = false
  nullable    = false
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN for SSE-KMS encryption. Uses the AWS-managed aws/s3 key when empty."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:", var.kms_key_arn))
    error_message = "kms_key_arn must be empty or a valid AWS KMS key/alias ARN."
  }
}

variable "abort_incomplete_multipart_upload_days" {
  description = "Number of days after which incomplete multipart uploads are automatically aborted."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = var.abort_incomplete_multipart_upload_days >= 1 && var.abort_incomplete_multipart_upload_days <= 365
    error_message = "abort_incomplete_multipart_upload_days must be between 1 and 365."
  }
}

variable "noncurrent_version_expiration_days" {
  description = "Number of days after which noncurrent object versions expire (set to 0 to disable expiration)."
  type        = number
  default     = 90
  nullable    = false

  validation {
    condition     = var.noncurrent_version_expiration_days >= 0
    error_message = "noncurrent_version_expiration_days must be 0 (disabled) or a positive number of days."
  }
}

variable "logging_target_bucket" {
  description = "Optional target S3 bucket name for server access logs. Logging is disabled when empty."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.logging_target_bucket == "" || var.logging_target_bucket != var.bucket_name
    error_message = "logging_target_bucket must not equal bucket_name to prevent circular S3 access logging."
  }
}

variable "logging_target_prefix" {
  description = "Optional key prefix for S3 server access logs when logging_target_bucket is set."
  type        = string
  default     = ""
  nullable    = false
}

variable "additional_policy_json" {
  description = "Optional caller-supplied IAM bucket policy JSON merged with the mandatory TLS-only deny policy."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.additional_policy_json == "" || can(jsondecode(var.additional_policy_json))
    error_message = "additional_policy_json must be empty or a valid JSON policy document."
  }
}
