variable "bucket_name" {
  description = "Globally unique name for the guarded S3 bucket."
  type        = string
}

variable "tags" {
  description = "Tags applied to the S3 bucket and supporting resources."
  type        = map(string)
  default     = {}
}

variable "enable_versioning" {
  description = "Bool to enable/disable bucket versioning"
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "ARN for the KMS key"
  type        = string
  default     = ""
}

variable "abort_incomplete_multipart_upload_days" {
  description = "Number of days until incomplete multipart upload aborts"
  type        = number
  default     = 3
}

variable "noncurrent_version_expiration_days" {
  description = "Number of permissable non-current expiration days"
  type        = number
  default     = 3
}

variable "logging_target_bucket" {
  description = "Target bucket for logging"
  type        = string
  default     = ""
}

variable "logging_target_prefix" {
  description = "Logging target prefix"
  type        = string
  default     = ""
}

variable "additional_policy_json" {
  description = "Additional policy JSON"
  type        = string
  default     = ""
}