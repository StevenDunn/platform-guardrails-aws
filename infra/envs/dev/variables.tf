variable "aws_region" {
  description = "AWS region for the dev environment"
  type        = string
}

variable "create_oidc_provider" {
  description = "Whether to create the GitHub Actions OIDC provider in dev"
  type        = bool
}

variable "existing_oidc_provider_arn" {
  description = "ARN of an existing GitHub Actions OIDC provider when create_oidc_provider is false"
  type        = string
  default     = null
}

variable "github_org" {
  description = "GitHub organization or user owner"
  type        = string
}

variable "github_org_id" {
  description = "Optional numeric GitHub organization or user ID for immutable OIDC subject claims"
  type        = string
  default     = null
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
}

variable "github_repo_id" {
  description = "Optional numeric GitHub repository ID for immutable OIDC subject claims"
  type        = string
  default     = null
}

variable "allowed_subs" {
  description = "Optional explicit list of allowed OIDC sub claims overriding module defaults"
  type        = list(string)
  default     = null
}

variable "role_name" {
  description = "IAM role name for GitHub Actions OIDC in dev (1-64 chars)"
  type        = string
}

variable "max_session_duration" {
  description = "Maximum STS session duration in seconds (3600-43200)"
  type        = number
  default     = 3600
}

variable "policy_arns" {
  description = "Optional managed IAM policy ARNs attached to the role"
  type        = list(string)
  default     = []
}

variable "inline_policy_json" {
  description = "Optional inline IAM policy JSON document"
  type        = string
  default     = null
}

variable "owner" {
  description = "Owner tag applied via provider default_tags in the dev environment"
  type        = string
  default     = "platform-engineering"
}

variable "tags" {
  description = "Tags applied to dev environment resources"
  type        = map(string)
  default     = {}
}

variable "tfstate_bucket_name" {
  description = "Name of the S3 bucket hosting remote Terraform state for dev. When set, attaches a least-privilege read-only CI plan IAM policy to the dev OIDC role."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_bucket_name == "" || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.tfstate_bucket_name))
    error_message = "tfstate_bucket_name must be empty or a valid S3 bucket name."
  }
}
