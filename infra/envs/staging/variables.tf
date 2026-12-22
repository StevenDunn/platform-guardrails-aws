variable "aws_region" {
  description = "Primary AWS region for the staging workload foundation."
  type        = string
  default     = "us-east-1"
  nullable    = false
}

variable "target_account_id" {
  description = "Optional 12-digit AWS account ID of the staging member account (enforced via provider allowed_account_ids when set)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.target_account_id == "" || can(regex("^[0-9]{12}$", var.target_account_id))
    error_message = "target_account_id must be empty or a 12-digit AWS account ID."
  }
}

variable "assume_role_arn" {
  description = "Optional IAM role ARN assumed by local admin applies (e.g., OrganizationAccountAccessRole in the staging member account). Leave empty in CI when authenticating directly via staging OIDC."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.assume_role_arn == "" || can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:role/.+$", var.assume_role_arn))
    error_message = "assume_role_arn must be empty or a valid AWS IAM role ARN."
  }
}

variable "name_prefix" {
  description = "Lowercase prefix for staging workload resources."
  type        = string
  default     = "platform-staging"
  nullable    = false
}

variable "owner" {
  description = "Owner tag applied via provider default_tags."
  type        = string
  default     = "platform-engineering"
  nullable    = false
}

variable "vpc_cidr" {
  description = "Primary IPv4 CIDR block for the staging VPC (non-overlapping 10.20.0.0/16 per ADR-0008)."
  type        = string
  default     = "10.20.0.0/16"
  nullable    = false
}

variable "availability_zones" {
  description = "Availability Zones for the staging 3-tier subnets."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
  nullable    = false
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs for staging."
  type        = list(string)
  default     = ["10.20.0.0/24", "10.20.1.0/24"]
  nullable    = false
}

variable "private_app_subnet_cidrs" {
  description = "Private application subnet CIDRs for staging."
  type        = list(string)
  default     = ["10.20.10.0/24", "10.20.11.0/24"]
  nullable    = false
}

variable "private_data_subnet_cidrs" {
  description = "Isolated private data subnet CIDRs for staging."
  type        = list(string)
  default     = ["10.20.20.0/24", "10.20.21.0/24"]
  nullable    = false
}

variable "enable_cloudtrail" {
  description = "Enable multi-region CloudTrail in the staging member account (1st management trail is $0/mo)."
  type        = bool
  default     = true
  nullable    = false
}

variable "cloudtrail_bucket_name" {
  description = "Globally unique S3 bucket name for staging CloudTrail logs."
  type        = string
  default     = ""
  nullable    = false
}

variable "access_logs_bucket_name" {
  description = "Optional globally unique S3 bucket name (SSE-S3) for staging S3 server access logs."
  type        = string
  default     = ""
  nullable    = false
}

variable "enable_kms_cmk" {
  description = "Paid toggle ($1/mo): create a dedicated KMS CMK inside staging aws-security-baseline."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_guardduty" {
  description = "Paid toggle: enable Amazon GuardDuty in staging (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_security_hub" {
  description = "Paid toggle: enable AWS Security Hub in staging (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_aws_config" {
  description = "Paid toggle: enable AWS Config in staging (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_cloudtrail_cloudwatch_logs" {
  description = "Paid toggle: stream staging CloudTrail logs to CloudWatch Logs (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_nat_gateway" {
  description = "Paid toggle: enable NAT Gateway in staging (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "interface_endpoints" {
  description = "Paid toggle: set of AWS Interface VPC Endpoint service short names (empty by default for $0/mo idle)."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "enable_flow_logs" {
  description = "Optional toggle: enable VPC Flow Logs in staging (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "desired_count" {
  description = "Running Fargate task count in staging (defaults to 0 for $0.00/mo idle cost)."
  type        = number
  default     = 0
  nullable    = false
}

variable "enable_container_insights" {
  description = "Paid toggle: enable ECS Container Insights in staging (off by default for $0/mo idle)."
  type        = bool
  default     = false
  nullable    = false
}

variable "create_oidc_provider" {
  description = "Whether to create the GitHub Actions OIDC provider in the staging member account."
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
  description = "GitHub organization or username owning the repository."
  type        = string
}

variable "github_org_id" {
  description = "Optional numeric GitHub owner ID for immutable OIDC subject claims."
  type        = string
  default     = ""
  nullable    = false
}

variable "github_repo" {
  description = "GitHub repository name."
  type        = string
}

variable "github_repo_id" {
  description = "Optional numeric GitHub repository ID for immutable OIDC subject claims."
  type        = string
  default     = ""
  nullable    = false
}

variable "role_name" {
  description = "Name of the staging GitHub Actions OIDC plan IAM role."
  type        = string
  default     = "github-actions-staging-plan"
  nullable    = false
}

variable "tfstate_bucket_name" {
  description = "Central Terraform state S3 bucket name in the Management Account."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_bucket_name == "" || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.tfstate_bucket_name))
    error_message = "tfstate_bucket_name must be empty or a valid S3 bucket name."
  }
}

variable "tfstate_kms_key_arn" {
  description = "ARN of the shared bootstrap KMS CMK encrypting central Terraform state (ADR-0010)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.tfstate_kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.tfstate_kms_key_arn))
    error_message = "tfstate_kms_key_arn must be empty or a valid AWS KMS key ARN."
  }
}

variable "tags" {
  description = "Additional tags applied to staging foundation resources."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "enable_app_deploy_role" {
  description = "Opt-in toggle: provision the dedicated app-scoped GitHub Actions OIDC deploy role for staging."
  type        = bool
  default     = false
  nullable    = false
}

variable "app_deploy_role_name" {
  description = "IAM role name for the app-scoped GitHub Actions deploy role in staging."
  type        = string
  default     = "github-actions-hcsc-staging-deploy"
  nullable    = false
}

variable "app_name_prefix" {
  description = "Lowercase resource prefix scoping the app deploy role's ECS, ALB, CodeDeploy, and Aurora permissions."
  type        = string
  default     = "hcsc-staging"
  nullable    = false
}

variable "app_github_org" {
  description = "GitHub owner/org of the downstream application repository."
  type        = string
  default     = "StevenDunn"
  nullable    = false
}

variable "app_github_org_id" {
  description = "Immutable numeric GitHub owner/org ID of the downstream application repository."
  type        = string
  default     = "959959"
  nullable    = false
}

variable "app_github_repo" {
  description = "Repository name of the downstream application repository."
  type        = string
  default     = "hardened-container-supply-chain"
  nullable    = false
}

variable "app_github_repo_id" {
  description = "Immutable numeric GitHub repository ID of the downstream application repository."
  type        = string
  default     = "1507538151"
  nullable    = false
}
