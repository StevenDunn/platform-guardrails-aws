variable "aws_region" {
  description = "Primary AWS region for the preview member account singleton bootstrap."
  type        = string
  default     = "us-east-1"
  nullable    = false
}

variable "target_account_id" {
  description = "Optional 12-digit AWS account ID of the preview member account (enforced via provider allowed_account_ids when set)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.target_account_id == "" || can(regex("^[0-9]{12}$", var.target_account_id))
    error_message = "target_account_id must be empty or a 12-digit AWS account ID."
  }
}

variable "assume_role_arn" {
  description = "Optional IAM role ARN assumed by local admin applies (e.g., OrganizationAccountAccessRole in the preview member account)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.assume_role_arn == "" || can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:role/.+$", var.assume_role_arn))
    error_message = "assume_role_arn must be empty or a valid AWS IAM role ARN."
  }
}

variable "name_prefix" {
  description = "Lowercase prefix for preview account baseline singleton resources."
  type        = string
  default     = "platform-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,28}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 3-30 lowercase alphanumeric characters or hyphens."
  }
}

variable "owner" {
  description = "Owner tag applied via provider default_tags."
  type        = string
  default     = "platform-engineering"
  nullable    = false
}

variable "enable_cloudtrail" {
  description = "Enable multi-region CloudTrail in the preview member account (1st management trail is $0/mo)."
  type        = bool
  default     = true
  nullable    = false
}

variable "cloudtrail_bucket_name" {
  description = "Globally unique S3 bucket name for preview account CloudTrail logs."
  type        = string
  default     = ""
  nullable    = false
}

variable "access_logs_bucket_name" {
  description = "Optional globally unique S3 bucket name (SSE-S3) for preview account S3 server access logs."
  type        = string
  default     = ""
  nullable    = false
}

variable "create_oidc_provider" {
  description = "Create the GitHub Actions OIDC identity provider in the preview member account."
  type        = bool
  default     = true
  nullable    = false
}

variable "existing_oidc_provider_arn" {
  description = "Existing GitHub Actions OIDC provider ARN when create_oidc_provider is false."
  type        = string
  default     = ""
  nullable    = false
}

variable "github_org" {
  description = "GitHub organization or user login trusted by the preview deployer OIDC role."
  type        = string
  default     = "example-org"
  nullable    = false
}

variable "github_org_id" {
  description = "Immutable numeric GitHub owner ID for OIDC subject pinning (ADR-0002)."
  type        = string
  default     = ""
  nullable    = false
}

variable "github_repo" {
  description = "GitHub repository name trusted by the preview deployer OIDC role."
  type        = string
  default     = "example-repo"
  nullable    = false
}

variable "github_repo_id" {
  description = "Immutable numeric GitHub repository ID for OIDC subject pinning (ADR-0002)."
  type        = string
  default     = ""
  nullable    = false
}

variable "role_name" {
  description = "IAM role name for the GitHub Actions ephemeral preview deployer role."
  type        = string
  default     = "github-actions-preview-deployer"
  nullable    = false
}

variable "tfstate_bucket_name" {
  description = "Remote Terraform state S3 bucket name in the Management Account (scoped strictly to previews/*)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_bucket_name == "" || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.tfstate_bucket_name))
    error_message = "tfstate_bucket_name must be empty or a valid S3 bucket name."
  }
}

variable "tfstate_kms_key_arn" {
  description = "ARN of the shared customer-managed KMS key in bootstrap used to encrypt remote Terraform state (ADR-0010)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.tfstate_kms_key_arn))
    error_message = "tfstate_kms_key_arn must be empty or a valid AWS KMS key ARN."
  }
}

variable "create_ecs_service_linked_role" {
  description = "Create the account-level AWSServiceRoleForECS service-linked role once in the fresh preview member account."
  type        = bool
  default     = true
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to preview-bootstrap resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
