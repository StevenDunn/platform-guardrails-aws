variable "organization_root_id" {
  description = "AWS Organizations root ID (r-xxxx) where baseline root SCPs are attached."
  type        = string

  validation {
    condition     = can(regex("^r-[0-9a-z]{4,32}$", var.organization_root_id))
    error_message = "organization_root_id must be a valid AWS Organizations root ID (e.g., r-ab12)."
  }
}

variable "region_restricted_ou_ids" {
  description = "Map of static labels to AWS Organizations OU IDs (ou-xxxx-xxxxxxxx) where RestrictAllowedRegions SCP is attached."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for ou_id in values(var.region_restricted_ou_ids) :
      can(regex("^ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$", ou_id))
    ])
    error_message = "Every value in region_restricted_ou_ids must be a valid AWS Organizations OU ID."
  }
}

variable "sandbox_ou_id" {
  description = "AWS Organizations OU ID for the ephemeral PR preview sandbox OU where SandboxCostAndScopeGuardrail is attached."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = (!var.enable_sandbox_cost_guardrail && var.sandbox_ou_id == "") || can(regex("^ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$", var.sandbox_ou_id))
    error_message = "sandbox_ou_id must be a valid AWS Organizations OU ID when enable_sandbox_cost_guardrail is true (or when non-empty)."
  }
}

variable "allowed_regions" {
  description = "Non-empty list of AWS regions permitted in region-restricted OUs."
  type        = list(string)
  default     = ["us-east-1"]
  nullable    = false

  validation {
    condition = length(var.allowed_regions) > 0 && alltrue([
      for region in var.allowed_regions :
      can(regex("^[a-z]{2}-[a-z]+-[0-9]$", region))
    ])
    error_message = "allowed_regions must contain at least one valid AWS region identifier (e.g., us-east-1)."
  }
}

variable "enable_region_restriction" {
  description = "Whether to attach the RestrictAllowedRegions SCP to region_restricted_ou_ids."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_sandbox_cost_guardrail" {
  description = "Whether to create and attach the SandboxCostAndScopeGuardrail SCP to sandbox_ou_id."
  type        = bool
  default     = true
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to SCP policy resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
