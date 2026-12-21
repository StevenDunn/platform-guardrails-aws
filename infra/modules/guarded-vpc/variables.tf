variable "name_prefix" {
  description = "Lowercase prefix for VPC, subnet, route table, endpoint, and DB subnet group names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,35}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 3-37 lowercase alphanumeric characters or hyphens."
  }
}

variable "vpc_cidr" {
  description = "Primary IPv4 CIDR block for the VPC (e.g., 10.10.0.0/16)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "availability_zones" {
  description = "List of at least two distinct AWS Availability Zones spanning the 3-tier subnets."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(distinct(var.availability_zones)) == length(var.availability_zones)
    error_message = "availability_zones must contain at least 2 distinct Availability Zones."
  }
}

variable "public_subnet_cidrs" {
  description = "IPv4 CIDR blocks for public subnets (one per Availability Zone)."
  type        = list(string)

  validation {
    condition = length(var.public_subnet_cidrs) == length(var.availability_zones) && alltrue([
      for cidr in var.public_subnet_cidrs : can(cidrhost(cidr, 0))
    ])
    error_message = "public_subnet_cidrs must contain one valid IPv4 CIDR per Availability Zone."
  }
}

variable "private_app_subnet_cidrs" {
  description = "IPv4 CIDR blocks for private application subnets (one per Availability Zone)."
  type        = list(string)

  validation {
    condition = length(var.private_app_subnet_cidrs) == length(var.availability_zones) && alltrue([
      for cidr in var.private_app_subnet_cidrs : can(cidrhost(cidr, 0))
    ])
    error_message = "private_app_subnet_cidrs must contain one valid IPv4 CIDR per Availability Zone."
  }
}

variable "private_data_subnet_cidrs" {
  description = "IPv4 CIDR blocks for isolated private data subnets (one per Availability Zone)."
  type        = list(string)

  validation {
    condition = length(var.private_data_subnet_cidrs) == length(var.availability_zones) && alltrue([
      for cidr in var.private_data_subnet_cidrs : can(cidrhost(cidr, 0))
    ])
    error_message = "private_data_subnet_cidrs must contain one valid IPv4 CIDR per Availability Zone."
  }
}

variable "create_db_subnet_group" {
  description = "Whether to create a free aws_db_subnet_group spanning private_data subnets for Multi-AZ databases."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_s3_gateway_endpoint" {
  description = "Whether to create a free S3 Gateway VPC Endpoint attached to private route tables ($0.00/mo)."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_dynamodb_gateway_endpoint" {
  description = "Whether to create a free DynamoDB Gateway VPC Endpoint attached to private route tables ($0.00/mo)."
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
  description = "Paid toggle (~$7.30/endpoint/AZ/mo): set of AWS service short names for Interface VPC Endpoints (e.g., ecr.api, ecr.dkr, logs, sts)."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for svc in var.interface_endpoints :
      can(regex("^[a-z0-9][a-z0-9.-]*[a-z0-9]$", svc))
    ])
    error_message = "Every entry in interface_endpoints must be a valid lowercase AWS VPC endpoint service short name (e.g., ecr.api)."
  }
}

variable "enable_flow_logs" {
  description = "Optional toggle: enable VPC Flow Logs (requires flow_log_destination_arn when true)."
  type        = bool
  default     = false
  nullable    = false
}

variable "flow_log_destination_type" {
  description = "Destination type for optional VPC Flow Logs ('s3' or 'cloud-watch-logs')."
  type        = string
  default     = "s3"
  nullable    = false

  validation {
    condition     = contains(["s3", "cloud-watch-logs"], var.flow_log_destination_type)
    error_message = "flow_log_destination_type must be either 's3' or 'cloud-watch-logs'."
  }
}

variable "flow_log_destination_arn" {
  description = "Destination S3 bucket ARN or CloudWatch Log Group ARN when enable_flow_logs is true."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = !var.enable_flow_logs || can(regex("^arn:aws(-[a-z]+)?:", var.flow_log_destination_arn))
    error_message = "flow_log_destination_arn must be a valid AWS ARN when enable_flow_logs is true."
  }
}

variable "flow_log_iam_role_arn" {
  description = "IAM role ARN required when enable_flow_logs is true and flow_log_destination_type is 'cloud-watch-logs'."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = !(var.enable_flow_logs && var.flow_log_destination_type == "cloud-watch-logs") || can(regex("^arn:aws(-[a-z]+)?:iam::[0-9]{12}:role/", var.flow_log_iam_role_arn))
    error_message = "flow_log_iam_role_arn must be a valid IAM role ARN when flow_log_destination_type is 'cloud-watch-logs' and enable_flow_logs is true."
  }
}

variable "tags" {
  description = "Additional tags applied to VPC and networking resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
