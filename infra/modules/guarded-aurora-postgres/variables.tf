variable "cluster_identifier" {
  description = "Unique identifier for the Aurora Serverless v2 PostgreSQL cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,60}[a-z0-9]$", var.cluster_identifier))
    error_message = "cluster_identifier must be 4-62 lowercase alphanumeric characters or hyphens, starting with a letter."
  }
}

variable "database_name" {
  description = "Initial PostgreSQL database name created inside the cluster."
  type        = string
  default     = "appdb"
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{1,62}$", var.database_name))
    error_message = "database_name must start with a letter and contain only letters, digits, and underscores."
  }
}

variable "master_username" {
  description = "Master database username (password is always managed automatically by AWS Secrets Manager)."
  type        = string
  default     = "appadmin"
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{1,62}$", var.master_username)) && lower(var.master_username) != "postgres" && lower(var.master_username) != "admin"
    error_message = "master_username must be alphanumeric/underscore and must not be 'postgres' or 'admin'."
  }
}

variable "engine_version" {
  description = "Aurora PostgreSQL engine version supporting Serverless v2 scale-to-zero (16.x)."
  type        = string
  default     = "16.6"
  nullable    = false

  validation {
    condition     = can(regex("^16\\.[0-9]+$", var.engine_version))
    error_message = "engine_version must be an Aurora PostgreSQL 16.x version (e.g., '16.6')."
  }
}

variable "db_subnet_group_name" {
  description = "Name of the isolated private data DB subnet group."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.db_subnet_group_name)) > 0
    error_message = "db_subnet_group_name must be non-empty."
  }
}

variable "vpc_security_group_ids" {
  description = "List of least-privilege security group IDs attached to the Aurora cluster."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.vpc_security_group_ids) >= 1 && alltrue([for sg in var.vpc_security_group_ids : can(regex("^sg-[0-9a-f]+$", sg))])
    error_message = "vpc_security_group_ids must contain at least one valid security group ID (sg-...)."
  }
}

variable "kms_key_arn" {
  description = "Optional KMS CMK ARN for cluster storage and Secrets Manager master password encryption (empty uses AWS-managed keys)."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.kms_key_arn == "" || can(regex("^arn:aws(-[a-z]+)?:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be empty or a valid AWS KMS key ARN."
  }
}

variable "min_capacity" {
  description = "Minimum Aurora Serverless v2 ACU capacity (0 enables scale-to-zero auto-pause for $0 compute idle cost)."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.min_capacity >= 0 && var.min_capacity <= 128
    error_message = "min_capacity must be between 0 and 128 ACU."
  }
}

variable "max_capacity" {
  description = "Maximum Aurora Serverless v2 ACU capacity."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.max_capacity >= 0.5 && var.max_capacity <= 128
    error_message = "max_capacity must be between 0.5 and 128 ACU."
  }
}

variable "seconds_until_auto_pause" {
  description = "Idle seconds before Aurora Serverless v2 auto-pauses to 0 ACU (valid 300-86400 when min_capacity = 0)."
  type        = number
  default     = 300
  nullable    = false

  validation {
    condition     = var.seconds_until_auto_pause >= 300 && var.seconds_until_auto_pause <= 86400
    error_message = "seconds_until_auto_pause must be between 300 and 86400 seconds."
  }
}

variable "backup_retention_period" {
  description = "Automated backup retention period in days (>= 7)."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = var.backup_retention_period >= 7 && var.backup_retention_period <= 35
    error_message = "backup_retention_period must be between 7 and 35 days."
  }
}

variable "deletion_protection" {
  description = "Protect the cluster from accidental deletion (defaults to true; set false only in ephemeral demo stacks)."
  type        = bool
  default     = true
  nullable    = false
}

variable "skip_final_snapshot" {
  description = "Skip final snapshot on destroy (defaults to false; set true only in ephemeral demo stacks)."
  type        = bool
  default     = false
  nullable    = false
}

variable "performance_insights_enabled" {
  description = "Optional toggle: enable RDS Performance Insights (disabled by default for $0/mo idle cost)."
  type        = bool
  default     = false
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to all Aurora resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
