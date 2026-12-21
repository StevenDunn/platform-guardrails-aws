variable "name" {
  description = "Lowercase Amazon ECR repository name (2-256 characters)."
  type        = string

  validation {
    condition     = length(var.name) >= 2 && length(var.name) <= 256 && can(regex("^[a-z0-9]+([._/-][a-z0-9]+)*$", var.name))
    error_message = "name must be 2-256 lowercase alphanumeric characters separated by '.', '_', '/', or '-'."
  }
}

variable "kms_key_arn" {
  description = "Optional KMS key ARN for ECR encryption at rest. Empty string uses AES256 ($0/mo); non-empty switches to KMS."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be empty or a valid AWS KMS key ARN."
  }
}

variable "untagged_image_expiry_days" {
  description = "Number of days after which untagged images are automatically expired (1-90)."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = var.untagged_image_expiry_days >= 1 && var.untagged_image_expiry_days <= 90 && floor(var.untagged_image_expiry_days) == var.untagged_image_expiry_days
    error_message = "untagged_image_expiry_days must be an integer between 1 and 90."
  }
}

variable "max_image_count" {
  description = "Maximum number of images retained by the lifecycle policy to bound storage cost (1-500)."
  type        = number
  default     = 20
  nullable    = false

  validation {
    condition     = var.max_image_count >= 1 && var.max_image_count <= 500 && floor(var.max_image_count) == var.max_image_count
    error_message = "max_image_count must be an integer between 1 and 500."
  }
}

variable "pull_principal_arns" {
  description = "Optional list of AWS IAM principal ARNs granted least-privilege read-only ECR pull access."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for arn in var.pull_principal_arns :
      can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))
    ])
    error_message = "Each pull_principal_arns entry must be a valid AWS IAM root, role, or user ARN."
  }
}

variable "push_principal_arns" {
  description = "Optional list of AWS IAM principal ARNs granted scoped ECR push/pull access (no repository deletion)."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for arn in var.push_principal_arns :
      can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))
    ])
    error_message = "Each push_principal_arns entry must be a valid AWS IAM root, role, or user ARN."
  }
}

variable "pull_organization_id" {
  description = "Optional AWS Organizations ID (e.g., o-xxxxxxxxxx) granted read-only ECR pull access via aws:PrincipalOrgID."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.pull_organization_id == "" || can(regex("^o-[a-z0-9]{10,32}$", var.pull_organization_id))
    error_message = "pull_organization_id must be empty or a valid AWS Organizations ID (o-xxxxxxxxxx)."
  }
}

variable "force_delete" {
  description = "Whether to allow deleting a non-empty repository. Defaults to false for deletion protection."
  type        = bool
  default     = false
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to the ECR repository."
  type        = map(string)
  default     = {}
  nullable    = false
}
