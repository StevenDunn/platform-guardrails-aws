variable "environment" {
  description = "Target workload environment name (e.g., dev, staging, prod, or preview-<pr>)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,23}[a-z0-9]$", var.environment))
    error_message = "environment must be 3-25 lowercase alphanumeric characters or hyphens."
  }
}

variable "name_prefix" {
  description = "Lowercase prefix for workload foundation resources (3-24 chars)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 3-24 lowercase alphanumeric characters or hyphens."
  }
}

variable "vpc_cidr" {
  description = "Primary IPv4 CIDR block for the environment VPC (e.g., 10.10.0.0/16 for dev)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "availability_zones" {
  description = "List of at least two distinct AWS Availability Zones."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(distinct(var.availability_zones)) == length(var.availability_zones)
    error_message = "availability_zones must contain at least 2 distinct Availability Zones."
  }
}

variable "public_subnet_cidrs" {
  description = "IPv4 CIDR blocks for public subnets (one per Availability Zone)."
  type        = list(string)
}

variable "private_app_subnet_cidrs" {
  description = "IPv4 CIDR blocks for private application subnets (one per Availability Zone)."
  type        = list(string)
}

variable "private_data_subnet_cidrs" {
  description = "IPv4 CIDR blocks for isolated private data subnets (one per Availability Zone)."
  type        = list(string)
}

variable "enable_cloudtrail" {
  description = "Enable multi-region CloudTrail in this workload account (1st management trail per account is $0/mo)."
  type        = bool
  default     = true
  nullable    = false
}

variable "cloudtrail_bucket_name" {
  description = "Globally unique S3 bucket name for this account's CloudTrail logs (required when enable_cloudtrail is true)."
  type        = string
  default     = ""
  nullable    = false
}

variable "access_logs_bucket_name" {
  description = "Optional globally unique S3 bucket name (SSE-S3) for S3 server access logs targeting the CloudTrail bucket."
  type        = string
  default     = ""
  nullable    = false
}

variable "enable_kms_cmk" {
  description = "Paid toggle ($1/mo): create a dedicated KMS CMK inside aws-security-baseline."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_guardduty" {
  description = "Paid toggle: enable Amazon GuardDuty in this workload account (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_security_hub" {
  description = "Paid toggle: enable AWS Security Hub (CIS v3.0 + FSBP) in this workload account (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_aws_config" {
  description = "Paid toggle: enable AWS Config recorder in this workload account (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_cloudtrail_cloudwatch_logs" {
  description = "Paid toggle: stream CloudTrail events to CloudWatch Logs (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "create_db_subnet_group" {
  description = "Create a free aws_db_subnet_group spanning private_data subnets."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_nat_gateway" {
  description = "Paid toggle (~$32.85/mo each): provision NAT Gateway(s) for private_app outbound internet access."
  type        = bool
  default     = false
  nullable    = false
}

variable "single_nat_gateway" {
  description = "When enable_nat_gateway is true, provision a single cost-capped NAT Gateway instead of one per AZ."
  type        = bool
  default     = true
  nullable    = false
}

variable "interface_endpoints" {
  description = "Paid toggle (~$7.30/endpoint/AZ/mo): set of AWS service short names for Interface VPC Endpoints."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "enable_flow_logs" {
  description = "Optional toggle: enable VPC Flow Logs (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "container_image" {
  description = "Container image URI for the hardened ECS Fargate task definition (idle at desired_count = 0 by default)."
  type        = string
  default     = "public.ecr.aws/docker/library/busybox:stable"
  nullable    = false
}

variable "container_port" {
  description = "Primary application container TCP port."
  type        = number
  default     = 8080
  nullable    = false
}

variable "desired_count" {
  description = "Running Fargate task count (defaults to 0 for $0.00/month idle cost)."
  type        = number
  default     = 0
  nullable    = false
}

variable "enable_container_insights" {
  description = "Paid toggle: enable CloudWatch Container Insights on the ECS cluster (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_execute_command" {
  description = "Optional toggle: enable ECS Exec interactive shell access (off by default)."
  type        = bool
  default     = false
  nullable    = false
}

variable "deployment_controller_type" {
  description = "ECS deployment controller type ('ECS' or 'CODE_DEPLOY')."
  type        = string
  default     = "ECS"
  nullable    = false
}

variable "ecr_force_delete" {
  description = "Allow deleting non-empty ECR repositories (false by default; opt-in true only for ephemeral previews)."
  type        = bool
  default     = false
  nullable    = false
}

variable "create_oidc_provider" {
  description = "Whether to create the GitHub Actions OIDC provider in this AWS account."
  type        = bool
  default     = true
  nullable    = false
}

variable "existing_oidc_provider_arn" {
  description = "Existing GitHub OIDC provider ARN when create_oidc_provider is false."
  type        = string
  default     = ""
  nullable    = false
}

variable "github_org" {
  description = "GitHub organization or user owning the repository."
  type        = string
}

variable "github_org_id" {
  description = "Optional numeric GitHub owner ID for immutable OIDC subject claims (ADR-0002)."
  type        = string
  default     = ""
  nullable    = false
}

variable "github_repo" {
  description = "GitHub repository name."
  type        = string
}

variable "github_repo_id" {
  description = "Optional numeric GitHub repository ID for immutable OIDC subject claims (ADR-0002)."
  type        = string
  default     = ""
  nullable    = false
}

variable "oidc_role_name" {
  description = "Name of the per-environment GitHub Actions OIDC IAM role."
  type        = string
}

variable "oidc_allowed_branches" {
  description = "Optional GitHub branch names permitted to assume the OIDC role."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "oidc_allowed_environments" {
  description = "GitHub Actions Deployment Environment names permitted to assume the OIDC role."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "oidc_allow_pull_requests" {
  description = "Whether pull_request events are permitted to assume the OIDC role."
  type        = bool
  default     = false
  nullable    = false
}

variable "tfstate_bucket_name" {
  description = "Central Terraform state S3 bucket name for least-privilege CI plan locking."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_bucket_name == "" || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.tfstate_bucket_name))
    error_message = "tfstate_bucket_name must be empty or a valid S3 bucket name."
  }
}

variable "tfstate_key" {
  description = "Exact S3 object key for this environment's Terraform state (e.g., dev/terraform.tfstate)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_key == "" || (!startswith(var.tfstate_key, "bootstrap/") && !startswith(var.tfstate_key, "org/") && !startswith(var.tfstate_key, "security/"))
    error_message = "tfstate_key must never target bootstrap/, org/, or security/ state keys."
  }
}

variable "tfstate_kms_key_arn" {
  description = "Optional ARN of the shared bootstrap KMS CMK encrypting central Terraform state (ADR-0010)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.tfstate_kms_key_arn))
    error_message = "tfstate_kms_key_arn must be empty or a valid AWS KMS key ARN."
  }
}

variable "tags" {
  description = "Additional tags applied to all resources in this workload foundation."
  type        = map(string)
  default     = {}
  nullable    = false
}
