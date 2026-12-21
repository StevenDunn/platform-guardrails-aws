variable "aws_region" {
  description = "Primary AWS region for the security member account baseline."
  type        = string
}

variable "security_account_id" {
  description = "12-digit AWS account ID of the security member account (from infra/envs/org output; supplied via gitignored terraform.tfvars)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.security_account_id))
    error_message = "security_account_id must be a 12-digit AWS account ID."
  }
}

variable "name_prefix" {
  description = "Lowercase prefix for security account baseline resources."
  type        = string
  default     = "platform-guardrails-security"
  nullable    = false
}

variable "access_logs_bucket_name" {
  description = "Globally unique S3 bucket name for centralized S3 server access logs in the security account."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.access_logs_bucket_name))
    error_message = "access_logs_bucket_name must be a valid S3 bucket name."
  }
}

variable "cloudtrail_bucket_name" {
  description = "Globally unique S3 bucket name for multi-region CloudTrail logs in the security account."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.cloudtrail_bucket_name))
    error_message = "cloudtrail_bucket_name must be a valid S3 bucket name."
  }
}

variable "enable_kms_cmk" {
  description = "Paid toggle ($1/mo): create a customer-managed KMS key in the security account."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_guardduty" {
  description = "Paid toggle: enable Amazon GuardDuty in the security account."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_security_hub" {
  description = "Paid toggle: enable AWS Security Hub in the security account."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_aws_config" {
  description = "Paid toggle: enable AWS Config in the security account."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_cloudtrail_cloudwatch_logs" {
  description = "Paid toggle: stream CloudTrail logs to CloudWatch Logs in the security account."
  type        = bool
  default     = false
  nullable    = false
}

variable "owner" {
  description = "Owner tag applied via provider default_tags in the security environment."
  type        = string
  default     = "platform-engineering"
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to security account resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
