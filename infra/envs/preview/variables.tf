variable "pr_number" {
  description = "Pull request number used to isolate naming, VPC CIDR allocation, tags, and remote state key."
  type        = number
  nullable    = false

  validation {
    condition     = var.pr_number >= 1 && var.pr_number <= 99999 && floor(var.pr_number) == var.pr_number
    error_message = "pr_number must be an integer between 1 and 99999."
  }
}

variable "aws_region" {
  description = "AWS region for the ephemeral PR preview stack."
  type        = string
  default     = "us-east-1"
  nullable    = false
}

variable "availability_zones" {
  description = "Two Availability Zones for the ephemeral preview 3-tier subnets."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
  nullable    = false

  validation {
    condition     = length(var.availability_zones) == 2
    error_message = "availability_zones must contain exactly 2 Availability Zones."
  }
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
  description = "Optional IAM role ARN assumed by local admin applies. Leave empty in CI when authenticating directly via preview OIDC."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.assume_role_arn == "" || can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:role/.+$", var.assume_role_arn))
    error_message = "assume_role_arn must be empty or a valid AWS IAM role ARN."
  }
}

variable "owner" {
  description = "Owner tag applied via provider default_tags."
  type        = string
  default     = "platform-engineering"
  nullable    = false
}

variable "container_image" {
  description = "Container image URI for the ephemeral preview ECS Fargate task definition."
  type        = string
  default     = "public.ecr.aws/docker/library/busybox:stable"
  nullable    = false
}

variable "container_port" {
  description = "Container TCP port exposed privately inside the preview VPC."
  type        = number
  default     = 8080
  nullable    = false

  validation {
    condition     = var.container_port >= 1 && var.container_port <= 65535 && floor(var.container_port) == var.container_port
    error_message = "container_port must be an integer between 1 and 65535."
  }
}

variable "desired_count" {
  description = "Desired Fargate task count for the preview service (defaults to 0 for $0.00/mo idle cost; capped at 2)."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.desired_count >= 0 && var.desired_count <= 2 && floor(var.desired_count) == var.desired_count
    error_message = "desired_count for ephemeral previews must be an integer between 0 and 2."
  }
}

variable "preview_role_permissions_boundary_arn" {
  description = "Optional IAM Permissions Boundary policy ARN from preview-bootstrap attached to preview ECS IAM roles (ADR-0017)."
  type        = string
  default     = null
}

variable "tags" {
  description = "Additional tags applied to ephemeral preview resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
