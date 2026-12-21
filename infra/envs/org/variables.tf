variable "aws_region" {
  description = "Primary AWS region for the Organizations management stack."
  type        = string
}

variable "account_email_prefix" {
  description = "Local email part before '+' used to construct unique per-account root email aliases (supplied via gitignored terraform.tfvars)."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.account_email_prefix))
    error_message = "account_email_prefix must contain only valid email local-part characters without '+' or '@'."
  }
}

variable "account_email_domain" {
  description = "Email domain used to construct unique per-account root email aliases (supplied via gitignored terraform.tfvars)."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$", var.account_email_domain))
    error_message = "account_email_domain must be a valid domain name (e.g., gmail.com)."
  }
}

variable "account_name_prefix" {
  description = "Name prefix for vended AWS Organizations member accounts."
  type        = string
  default     = "platform-guardrails"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,35}[a-z0-9]$", var.account_name_prefix))
    error_message = "account_name_prefix must be 3-37 lowercase alphanumeric characters or hyphens."
  }
}

variable "enabled_accounts" {
  description = "Subset of member accounts to provision (supports starting with 4 if initial AWS Organizations quota L-29A0C5DF is 4)."
  type        = set(string)
  default     = ["security", "dev", "staging", "prod", "preview"]
  nullable    = false

  validation {
    condition = length(var.enabled_accounts) > 0 && alltrue([
      for acct in var.enabled_accounts :
      contains(["security", "dev", "staging", "prod", "preview"], acct)
    ])
    error_message = "enabled_accounts must be a non-empty subset of: security, dev, staging, prod, preview."
  }
}

variable "allowed_regions" {
  description = "Approved AWS regions enforced by the RestrictAllowedRegions SCP on Workloads and Sandbox OUs."
  type        = list(string)
  default     = ["us-east-1"]
  nullable    = false
}

variable "monthly_budget_limit_usd" {
  description = "Monthly consolidated AWS Budget ceiling in USD covering the management and all member accounts."
  type        = string
  default     = "5"
  nullable    = false

  validation {
    condition     = can(tonumber(var.monthly_budget_limit_usd)) && tonumber(var.monthly_budget_limit_usd) > 0
    error_message = "monthly_budget_limit_usd must be a positive numeric string."
  }
}

variable "budget_alert_emails" {
  description = "Non-empty list of email addresses receiving 80% forecasted and 100% actual consolidated budget alerts."
  type        = list(string)

  validation {
    condition = length(var.budget_alert_emails) > 0 && alltrue([
      for email in var.budget_alert_emails :
      can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email))
    ])
    error_message = "budget_alert_emails must contain at least one valid email address."
  }
}

variable "owner" {
  description = "Owner tag applied via provider default_tags in the org environment."
  type        = string
  default     = "platform-engineering"
  nullable    = false
}

variable "tags" {
  description = "Additional tags applied to organization resources."
  type        = map(string)
  default     = {}
  nullable    = false
}
