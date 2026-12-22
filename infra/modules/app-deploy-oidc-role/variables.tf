variable "role_name" {
  description = "IAM role name for the app-scoped GitHub Actions deployment role."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.role_name) > 0 && length(var.role_name) <= 64
    error_message = "role_name must be 1-64 characters."
  }
}

variable "existing_oidc_provider_arn" {
  description = "ARN of the existing GitHub Actions OIDC identity provider in this workload account."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.existing_oidc_provider_arn))
    error_message = "existing_oidc_provider_arn must be a valid GitHub OIDC provider ARN."
  }
}

variable "github_org" {
  description = "GitHub owner or organization name of the application repository."
  type        = string
  nullable    = false
}

variable "github_org_id" {
  description = "Immutable numeric GitHub owner/org ID."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]+$", var.github_org_id))
    error_message = "github_org_id must be a numeric GitHub owner ID."
  }
}

variable "github_repo" {
  description = "GitHub repository name of the application delivery repository."
  type        = string
  nullable    = false
}

variable "github_repo_id" {
  description = "Immutable numeric GitHub repository ID."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]+$", var.github_repo_id))
    error_message = "github_repo_id must be a numeric GitHub repository ID."
  }
}

variable "allowed_environments" {
  description = "GitHub Deployment Environments permitted to assume this deploy role (e.g., ['dev'])."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.allowed_environments) >= 1
    error_message = "allowed_environments must specify at least one GitHub Environment."
  }
}

variable "allowed_branches" {
  description = "Optional GitHub branches permitted to assume this role (empty in prod for environment-only enforcement)."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "app_name_prefix" {
  description = "Lowercase resource prefix (e.g., 'hcsc-dev') scoping ECS, ALB, CodeDeploy, Aurora, and IAM PassRole permissions."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,19}$", var.app_name_prefix))
    error_message = "app_name_prefix must be 3-20 lowercase alphanumeric characters or hyphens."
  }
}

variable "ecr_repository_arn" {
  description = "ARN of this environment's guarded Amazon ECR repository."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws(-[a-z]+)?:ecr:[a-z0-9-]+:[0-9]{12}:repository/.+$", var.ecr_repository_arn))
    error_message = "ecr_repository_arn must be a valid Amazon ECR repository ARN."
  }
}

variable "tfstate_bucket_name" {
  description = "S3 bucket name storing Terraform remote state."
  type        = string
  default     = ""
  nullable    = false
}

variable "tfstate_kms_key_arn" {
  description = "Optional KMS CMK ARN encrypting the Terraform remote state bucket."
  type        = string
  default     = ""
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to the app deploy IAM role."
  type        = map(string)
  default     = {}
  nullable    = false
}
