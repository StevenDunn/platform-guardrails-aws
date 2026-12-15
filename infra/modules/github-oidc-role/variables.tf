variable "create_oidc_provider" {
  description = "Whether to create the AWS IAM OIDC provider for GitHub Actions. Set false if one already exists in the AWS account."
  type        = bool
  default     = true
}

variable "existing_oidc_provider_arn" {
  description = "ARN of an existing GitHub OIDC provider in the AWS account when create_oidc_provider is false."
  type        = string
  default     = ""

  validation {
    condition     = var.create_oidc_provider || length(var.existing_oidc_provider_arn) > 0
    error_message = "existing_oidc_provider_arn must be provided when create_oidc_provider is false."
  }
}

variable "tags" {}
