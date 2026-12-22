variable "name" {
  description = "Short unique name for the Application Load Balancer and its blue/green target groups (<= 24 chars)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,23}$", var.name))
    error_message = "name must be 3-24 lowercase alphanumeric characters or hyphens, starting with a letter."
  }
}

variable "vpc_id" {
  description = "VPC ID where the blue and green target groups are created."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id must be a valid AWS VPC ID (vpc-...)."
  }
}

variable "subnet_ids" {
  description = "List of at least two subnet IDs in distinct Availability Zones for the ALB."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.subnet_ids) >= 2 && alltrue([for s in var.subnet_ids : can(regex("^subnet-[0-9a-f]+$", s))])
    error_message = "subnet_ids must include at least two valid AWS subnet IDs (subnet-...)."
  }
}

variable "security_group_ids" {
  description = "List of least-privilege security group IDs attached to the ALB."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && alltrue([for sg in var.security_group_ids : can(regex("^sg-[0-9a-f]+$", sg))])
    error_message = "security_group_ids must include at least one valid AWS security group ID (sg-...)."
  }
}

variable "internal" {
  description = "Whether the ALB is internal-only (false = internet-facing in public subnets)."
  type        = bool
  default     = false
  nullable    = false
}

variable "target_port" {
  description = "Container port receiving forwarded traffic from the ALB."
  type        = number
  default     = 8000
  nullable    = false

  validation {
    condition     = var.target_port >= 1 && var.target_port <= 65535 && floor(var.target_port) == var.target_port
    error_message = "target_port must be an integer between 1 and 65535."
  }
}

variable "health_check_path" {
  description = "HTTP path probed by ALB target group health checks."
  type        = string
  default     = "/healthz"
  nullable    = false

  validation {
    condition     = startswith(var.health_check_path, "/")
    error_message = "health_check_path must start with '/'."
  }
}

variable "certificate_arn" {
  description = "Optional ACM certificate ARN for HTTPS listener (when set, port 80 redirects to 443 and TLS 1.3 policy is enforced)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.certificate_arn == "" || can(regex("^arn:aws(-[a-z]+)?:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.certificate_arn))
    error_message = "certificate_arn must be empty or a valid ACM certificate ARN."
  }
}

variable "access_logs_bucket_name" {
  description = "Optional S3 bucket name for ALB access logs (empty disables ALB access logs)."
  type        = string
  default     = ""
  nullable    = false
}

variable "enable_deletion_protection" {
  description = "Protect the ALB from accidental deletion (defaults to true; set false only in ephemeral demo stacks)."
  type        = bool
  default     = true
  nullable    = false
}

variable "alarm_5xx_threshold" {
  description = "CloudWatch Alarm threshold for ALB target 5xx errors per minute triggering canary rollback."
  type        = number
  default     = 3
  nullable    = false

  validation {
    condition     = var.alarm_5xx_threshold >= 1 && floor(var.alarm_5xx_threshold) == var.alarm_5xx_threshold
    error_message = "alarm_5xx_threshold must be an integer >= 1."
  }
}

variable "alarm_p99_latency_seconds" {
  description = "CloudWatch Alarm threshold for ALB target p99 response time in seconds triggering canary rollback."
  type        = number
  default     = 1.0
  nullable    = false

  validation {
    condition     = var.alarm_p99_latency_seconds > 0 && var.alarm_p99_latency_seconds <= 30
    error_message = "alarm_p99_latency_seconds must be > 0 and <= 30 seconds."
  }
}

variable "tags" {
  description = "Additional tags applied to all ALB, target group, and CloudWatch Alarm resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
