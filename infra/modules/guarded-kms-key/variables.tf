variable "alias_name" {
  description = "KMS alias suffix (without the leading alias/ prefix)."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9/_-]+$", var.alias_name)) && !startswith(var.alias_name, "aws/")
    error_message = "alias_name must contain only alphanumeric characters, '/', '_', or '-' and must not start with 'aws/'."
  }
}

variable "description" {
  description = "Human-readable description of the KMS Customer-Managed Key purpose."
  type        = string

  validation {
    condition     = length(trimspace(var.description)) > 0
    error_message = "description must be non-empty."
  }
}

variable "deletion_window_in_days" {
  description = "Waiting period in days before scheduled KMS key deletion completes (7-30)."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days must be between 7 and 30."
  }
}

variable "key_admin_arns" {
  description = "Optional list of IAM principal ARNs granted KMS key administration permissions."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for arn in var.key_admin_arns :
      can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:", arn))
    ])
    error_message = "Every entry in key_admin_arns must be a valid AWS IAM principal ARN."
  }
}

variable "key_user_arns" {
  description = "Optional list of IAM principal ARNs granted cryptographic usage permissions on the KMS key."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for arn in var.key_user_arns :
      can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:", arn))
    ])
    error_message = "Every entry in key_user_arns must be a valid AWS IAM principal ARN."
  }
}

variable "service_principals" {
  description = "Optional list of scoped AWS service principals granted KMS actions conditioned on aws:SourceAccount and optional aws:SourceArn."
  type = list(object({
    service     = string
    actions     = list(string)
    source_arns = optional(list(string), [])
  }))
  default  = []
  nullable = false

  validation {
    condition = alltrue([
      for sp in var.service_principals :
      can(regex("^[a-z0-9.-]+\\.amazonaws\\.com$", sp.service)) && length(sp.actions) > 0
    ])
    error_message = "Each service_principals entry must specify a valid *.amazonaws.com service principal and at least one KMS action."
  }
}

variable "additional_policy_json" {
  description = "Optional additional IAM policy JSON merged into the KMS key policy via source_policy_documents."
  type        = string
  default     = ""
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to the KMS key."
  type        = map(string)
  default     = {}
  nullable    = false
}
