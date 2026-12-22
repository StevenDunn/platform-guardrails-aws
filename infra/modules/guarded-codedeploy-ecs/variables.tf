variable "app_name" {
  description = "Name of the AWS CodeDeploy ECS application."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9_-]{2,99}$", var.app_name))
    error_message = "app_name must be 3-100 alphanumeric, hyphen, or underscore characters."
  }
}

variable "deployment_group_name" {
  description = "Name of the CodeDeploy deployment group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9_-]{2,99}$", var.deployment_group_name))
    error_message = "deployment_group_name must be 3-100 alphanumeric, hyphen, or underscore characters."
  }
}

variable "ecs_cluster_name" {
  description = "Name of the target Amazon ECS cluster."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.ecs_cluster_name)) > 0
    error_message = "ecs_cluster_name must be non-empty."
  }
}

variable "ecs_service_name" {
  description = "Name of the target Amazon ECS service configured with deployment_controller = CODE_DEPLOY."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.ecs_service_name)) > 0
    error_message = "ecs_service_name must be non-empty."
  }
}

variable "prod_listener_arn" {
  description = "ARN of the ALB production listener shifted by CodeDeploy."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws(-[a-z]+)?:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:listener/app/.+$", var.prod_listener_arn))
    error_message = "prod_listener_arn must be a valid ALB listener ARN."
  }
}

variable "blue_target_group_name" {
  description = "Name of the blue ALB target group."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.blue_target_group_name)) > 0
    error_message = "blue_target_group_name must be non-empty."
  }
}

variable "green_target_group_name" {
  description = "Name of the green ALB target group."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.green_target_group_name)) > 0
    error_message = "green_target_group_name must be non-empty."
  }
}

variable "deployment_config_name" {
  description = "ECS CodeDeploy traffic-shifting strategy (defaults to 10% canary for 5 minutes before 100%)."
  type        = string
  default     = "CodeDeployDefault.ECSCanary10Percent5Minutes"
  nullable    = false

  validation {
    condition = contains([
      "CodeDeployDefault.ECSCanary10Percent5Minutes",
      "CodeDeployDefault.ECSCanary10Percent15Minutes",
      "CodeDeployDefault.ECSLinear10PercentEvery1Minutes",
      "CodeDeployDefault.ECSLinear10PercentEvery3Minutes",
      "CodeDeployDefault.ECSAllAtOnce",
    ], var.deployment_config_name)
    error_message = "deployment_config_name must be an approved CodeDeployDefault.ECS* traffic-shifting configuration."
  }
}

variable "alarm_names" {
  description = "List of CloudWatch Alarm names that trigger automatic CodeDeploy rollback on breach."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "termination_wait_time_in_minutes" {
  description = "Minutes to keep old blue tasks alive after cutover before terminating (default 5 to minimize Fargate cost)."
  type        = number
  default     = 5
  nullable    = false

  validation {
    condition     = var.termination_wait_time_in_minutes >= 0 && var.termination_wait_time_in_minutes <= 2880 && floor(var.termination_wait_time_in_minutes) == var.termination_wait_time_in_minutes
    error_message = "termination_wait_time_in_minutes must be an integer between 0 and 2880."
  }
}

variable "tags" {
  description = "Additional tags applied to CodeDeploy and IAM resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
