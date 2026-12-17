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