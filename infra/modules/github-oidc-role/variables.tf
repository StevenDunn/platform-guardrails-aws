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

variable "github_org" {
  description = "GitHub organization or username owning the repository."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name allowed to assume this role."
  type        = string
}

variable "allowed_subs" {
  description = "Explicit list of OIDC 'sub' claims permitted to assume the role. Defaults to main branch and pull_request events for the target repo."
  type        = list(string)
  default     = []
}

locals {
  default_subs = [
    "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/main",
    "repo:${var.github_org}/${var.github_repo}:pull_request"
  ]

  effective_subs = length(var.allowed_subs) > 0 ? var.allowed_subs : local.default_subs

  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : var.existing_oidc_provider_arn
}

variable "role_name" {
  description = "Name of the IAM role assumed by GitHub Actions workflows."
  type        = string

  validation {
    condition     = length(var.role_name) > 0 && length(var.role_name) <= 64
    error_message = "role_name must be between 1 and 64 characters."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds for the IAM role (3600 to 43200)."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration > 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "policy_arns" {
  description = "List of IAM managed policy ARNs to attach to the role."
  type        = list(string)
  default     = []
}

variable "inline_policy_json" {
  description = "Optional least-privelege inline IAM policy JSON document to attach to the role."
  type        = string
  default     = ""
}