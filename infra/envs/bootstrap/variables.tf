variable "aws_region" {
  description = "AWS region where the Terraform state S3 bucket and shared state CMK are provisioned."
  type        = string
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for remote Terraform state (validated by guarded-s3-bucket)."
  type        = string
}

variable "enable_state_cmk" {
  description = "Provision a shared customer-managed KMS key ($1.00/mo) in bootstrap for single-hop cross-account remote state access (ADR-0010)."
  type        = bool
  default     = true
  nullable    = false
}

variable "kms_key_arn" {
  description = "Optional externally managed KMS key ARN for state bucket SSE-KMS encryption. Overrides enable_state_cmk when non-empty."
  type        = string
  default     = ""
  nullable    = false
}

variable "workload_state_principals" {
  description = "Optional map of workload environments granted single-hop cross-account S3 state & KMS access via account root + aws:PrincipalArn."
  type = map(object({
    account_id        = string
    oidc_role_name    = string
    state_key         = string
    allow_state_write = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for k, v in var.workload_state_principals :
      can(regex("^[a-z0-9-]+$", k)) &&
      can(regex("^[0-9]{12}$", v.account_id)) &&
      length(trimspace(v.oidc_role_name)) > 0 &&
      length(trimspace(v.state_key)) > 0 &&
      !startswith(v.state_key, "bootstrap/") &&
      !startswith(v.state_key, "org/") &&
      !startswith(v.state_key, "security/")
    ])
    error_message = "Each workload_state_principals entry must have a 12-digit account_id, non-empty oidc_role_name, and a workload state_key outside bootstrap/, org/, and security/."
  }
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
