variable "name_prefix" {
  description = "Lowercase prefix (3-32 chars) for ECS cluster, service, IAM roles, and /ecs/<prefix> CloudWatch log group."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 3-32 lowercase alphanumeric characters or hyphens."
  }
}

variable "private_subnet_ids" {
  description = "List of at least two private subnet IDs for Fargate tasks (assign_public_ip is hardcoded false)."
  type        = list(string)

  validation {
    condition = length(var.private_subnet_ids) >= 2 && alltrue([
      for id in var.private_subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))
    ])
    error_message = "private_subnet_ids must contain at least 2 valid AWS subnet IDs."
  }
}

variable "security_group_ids" {
  description = "List of at least one guarded security group ID attached to the Fargate service ENIs."
  type        = list(string)

  validation {
    condition = length(var.security_group_ids) >= 1 && alltrue([
      for id in var.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))
    ])
    error_message = "security_group_ids must contain at least 1 valid AWS security group ID."
  }
}

variable "container_name" {
  description = "Name of the primary application container."
  type        = string
  default     = "app"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,62}$", var.container_name))
    error_message = "container_name must be 1-63 lowercase alphanumeric characters or hyphens."
  }
}

variable "container_image" {
  description = "Container image URI for the primary application container (digest-pinned or immutable tag recommended)."
  type        = string

  validation {
    condition     = length(trimspace(var.container_image)) > 0
    error_message = "container_image must be non-empty."
  }
}

variable "container_port" {
  description = "TCP port exposed by the primary application container (1-65535)."
  type        = number
  default     = 8080
  nullable    = false

  validation {
    condition     = var.container_port >= 1 && var.container_port <= 65535 && floor(var.container_port) == var.container_port
    error_message = "container_port must be an integer between 1 and 65535."
  }
}

variable "container_user" {
  description = "Non-root Linux UID or UID:GID for the primary container (defaults to distroless nonroot 65532:65532)."
  type        = string
  default     = "65532:65532"
  nullable    = false

  validation {
    condition     = length(trimspace(var.container_user)) > 0 && !can(regex("^(root|0(:.*)?)$", lower(trimspace(var.container_user))))
    error_message = "container_user must be a non-root user (never 'root', '0', or '0:*')."
  }
}

variable "cpu" {
  description = "Fargate task CPU units (256, 512, 1024, 2048, or 4096)."
  type        = number
  default     = 256
  nullable    = false

  validation {
    condition     = contains([256, 512, 1024, 2048, 4096], var.cpu)
    error_message = "cpu must be a valid Fargate CPU value (256, 512, 1024, 2048, or 4096)."
  }
}

variable "memory" {
  description = "Fargate task memory in MiB (512-30720)."
  type        = number
  default     = 512
  nullable    = false

  validation {
    condition     = var.memory >= 512 && var.memory <= 30720 && floor(var.memory) == var.memory
    error_message = "memory must be an integer between 512 and 30720 MiB."
  }
}

variable "cpu_architecture" {
  description = "Fargate Linux CPU architecture ('X86_64' or 'ARM64')."
  type        = string
  default     = "X86_64"
  nullable    = false

  validation {
    condition     = contains(["X86_64", "ARM64"], var.cpu_architecture)
    error_message = "cpu_architecture must be either 'X86_64' or 'ARM64'."
  }
}

variable "desired_count" {
  description = "Number of running Fargate tasks. Defaults to 0 for $0.00/month idle cost."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.desired_count >= 0 && floor(var.desired_count) == var.desired_count
    error_message = "desired_count must be an integer >= 0."
  }
}

variable "enable_container_insights" {
  description = "Paid toggle: enable CloudWatch Container Insights on the ECS cluster (disabled by default for $0/mo idle cost)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_execute_command" {
  description = "Optional toggle: enable ECS Exec interactive shell access (disabled by default for least privilege)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_tmp_volume" {
  description = "Mount an ephemeral writable /tmp volume so containers with readonlyRootFilesystem = true have scratch space."
  type        = bool
  default     = true
  nullable    = false
}

variable "log_retention_days" {
  description = "CloudWatch Log Group retention in days (>= 7; defaults to 365 to satisfy CKV_AWS_338 at $0/mo idle)."
  type        = number
  default     = 365
  nullable    = false

  validation {
    condition     = var.log_retention_days >= 7 && floor(var.log_retention_days) == var.log_retention_days
    error_message = "log_retention_days must be an integer >= 7."
  }
}

variable "log_group_kms_key_arn" {
  description = "Optional KMS CMK ARN for encrypting CloudWatch Logs and ECS Exec logs (empty uses AWS-managed encryption at $0/mo)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.log_group_kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.log_group_kms_key_arn))
    error_message = "log_group_kms_key_arn must be empty or a valid AWS KMS key ARN."
  }
}

variable "ecr_repository_arns" {
  description = "Optional list of Amazon ECR repository ARNs granted least-privilege pull access on the task execution role."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for arn in var.ecr_repository_arns :
      can(regex("^arn:aws(-[a-z]+)?:ecr:[a-z0-9-]+:[0-9]{12}:repository/.+$", arn))
    ])
    error_message = "Each ecr_repository_arns entry must be a valid Amazon ECR repository ARN."
  }
}

variable "secret_arns" {
  description = "Optional list of Secrets Manager secret ARNs or SSM Parameter Store ARNs granted read access on the task execution role."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for arn in var.secret_arns :
      can(regex("^arn:aws(-[a-z]+)?:(secretsmanager|ssm):[a-z0-9-]+:[0-9]{12}:(secret:|parameter/).+$", arn))
    ])
    error_message = "Each secret_arns entry must be a valid AWS Secrets Manager secret ARN or SSM Parameter Store ARN."
  }
}

variable "container_environment" {
  description = "Non-sensitive environment variables passed to the primary container. Secret-like keys are rejected (use container_secrets instead)."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for k in keys(var.container_environment) :
      !can(regex("(?i)(password|secret|token|private_key|api_key)", k))
    ])
    error_message = "container_environment must not contain secret-like keys (PASSWORD, SECRET, TOKEN, PRIVATE_KEY, API_KEY); use container_secrets with Secrets Manager or SSM ARNs."
  }
}

variable "container_secrets" {
  description = "Map of environment variable names to Secrets Manager or SSM Parameter ARNs injected securely via ECS valueFrom."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for arn in values(var.container_secrets) :
      can(regex("^arn:aws(-[a-z]+)?:(secretsmanager|ssm):[a-z0-9-]+:[0-9]{12}:(secret:|parameter/).+$", arn))
    ])
    error_message = "Each container_secrets value must be a valid Secrets Manager secret ARN or SSM Parameter Store ARN."
  }
}

variable "sidecar_containers" {
  description = "Optional hardened sidecar container definitions (e.g., telemetry collectors or proxies) inheriting read-only root FS, non-root execution, and dropped ALL capabilities."
  type = list(object({
    name        = string
    image       = string
    user        = optional(string, "65532:65532")
    essential   = optional(bool, false)
    port        = optional(number)
    environment = optional(map(string), {})
    command     = optional(list(string), [])
  }))
  default  = []
  nullable = false

  validation {
    condition = alltrue([
      for s in var.sidecar_containers :
      can(regex("^[a-z0-9][a-z0-9-]{0,62}$", s.name)) &&
      length(trimspace(s.image)) > 0 &&
      !can(regex("^(root|0(:.*)?)$", lower(trimspace(s.user)))) &&
      (s.port == null ? true : (s.port >= 1 && s.port <= 65535 && floor(s.port) == s.port)) &&
      alltrue([
        for k in keys(s.environment) :
        !can(regex("(?i)(password|secret|token|private_key|api_key)", k))
      ])
    ])
    error_message = "Each sidecar container must have a valid name, non-empty image, non-root user, valid optional port, and no secret-like plaintext environment keys."
  }
}

variable "deployment_controller_type" {
  description = "ECS deployment controller type: 'ECS' (rolling) or 'CODE_DEPLOY' (blue/green and canary progressive delivery)."
  type        = string
  default     = "ECS"
  nullable    = false

  validation {
    condition     = contains(["ECS", "CODE_DEPLOY"], var.deployment_controller_type)
    error_message = "deployment_controller_type must be either 'ECS' or 'CODE_DEPLOY'."
  }
}

variable "load_balancers" {
  description = "Optional list of ALB/NLB target group attachments for the ECS service."
  type = list(object({
    target_group_arn = string
    container_name   = string
    container_port   = number
  }))
  default  = []
  nullable = false

  validation {
    condition = alltrue([
      for lb in var.load_balancers :
      can(regex("^arn:aws(-[a-z]+)?:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/.+$", lb.target_group_arn)) &&
      length(trimspace(lb.container_name)) > 0 &&
      lb.container_port >= 1 && lb.container_port <= 65535
    ])
    error_message = "Each load_balancers entry must include a valid ELB target group ARN, container_name, and container_port (1-65535)."
  }
}

variable "task_role_inline_policy_json" {
  description = "Optional least-privilege inline IAM policy JSON attached to the separate runtime task role (zero permissions by default)."
  type        = string
  default     = ""
  nullable    = false
}

variable "permissions_boundary_arn" {
  description = "Optional IAM Permissions Boundary policy ARN attached to both the ECS execution and runtime task IAM roles (ADR-0017)."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or a valid AWS IAM policy ARN."
  }
}

variable "tags" {
  description = "Additional tags applied to all ECS, IAM, and CloudWatch Logs resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
