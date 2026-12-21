variable "name_prefix" {
  description = "Lowercase prefix for CloudTrail, IAM Access Analyzer, and optional KMS/CloudWatch/Config resource names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,35}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 3-37 lowercase alphanumeric characters or hyphens."
  }
}

variable "enable_cloudtrail" {
  description = "Whether to provision a multi-region management-events CloudTrail to an encrypted guarded S3 bucket ($0.00/mo for first trail)."
  type        = bool
  default     = true
  nullable    = false
}

variable "cloudtrail_bucket_name" {
  description = "Globally unique S3 bucket name for CloudTrail logs (required when enable_cloudtrail is true)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = (!var.enable_cloudtrail && var.cloudtrail_bucket_name == "") || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.cloudtrail_bucket_name))
    error_message = "cloudtrail_bucket_name must be a valid S3 bucket name when enable_cloudtrail is true."
  }
}

variable "is_organization_trail" {
  description = "Whether the CloudTrail trail captures organization-wide events across AWS Organizations."
  type        = bool
  default     = false
  nullable    = false
}

variable "logging_target_bucket" {
  description = "Optional target S3 bucket name for server access logs on the CloudTrail bucket."
  type        = string
  default     = ""
  nullable    = false
}

variable "logging_target_prefix" {
  description = "Optional key prefix for server access logs on the CloudTrail bucket."
  type        = string
  default     = "cloudtrail-bucket-access-logs/"
  nullable    = false
}

variable "access_analyzer_type" {
  description = "IAM Access Analyzer external-access scope ('ACCOUNT' or 'ORGANIZATION')."
  type        = string
  default     = "ACCOUNT"
  nullable    = false

  validation {
    condition     = contains(["ACCOUNT", "ORGANIZATION"], var.access_analyzer_type)
    error_message = "access_analyzer_type must be either ACCOUNT or ORGANIZATION."
  }
}

variable "enable_kms_cmk" {
  description = "Paid toggle ($1/mo): create a customer-managed KMS key via guarded-kms-key and wire it into CloudTrail, S3, and EBS defaults."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_guardduty" {
  description = "Paid toggle: enable Amazon GuardDuty detector in this account."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_security_hub" {
  description = "Paid toggle: enable AWS Security Hub with CIS AWS Foundations Benchmark v3.0 and AWS FSBP standards."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_aws_config" {
  description = "Paid toggle: enable AWS Config configuration recorder and S3 delivery channel (requires enable_cloudtrail = true)."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.enable_aws_config || var.enable_cloudtrail
    error_message = "enable_aws_config requires enable_cloudtrail = true so a guarded S3 delivery bucket exists."
  }
}

variable "enable_cloudtrail_cloudwatch_logs" {
  description = "Paid toggle: stream CloudTrail events to a CloudWatch Log Group (365-day retention)."
  type        = bool
  default     = false
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to security baseline resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
