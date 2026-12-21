resource "aws_organizations_organization" "this" {
  feature_set = "ALL"

  enabled_policy_types = [
    "SERVICE_CONTROL_POLICY",
  ]

  aws_service_access_principals = [
    "access-analyzer.amazonaws.com",
    "cloudtrail.amazonaws.com",
    "config.amazonaws.com",
    "guardduty.amazonaws.com",
    "securityhub.amazonaws.com",
  ]
}

resource "aws_organizations_organizational_unit" "security" {
  name      = "Security"
  parent_id = aws_organizations_organization.this.roots[0].id
  tags      = var.tags
}

resource "aws_organizations_organizational_unit" "workloads" {
  name      = "Workloads"
  parent_id = aws_organizations_organization.this.roots[0].id
  tags      = var.tags
}

resource "aws_organizations_organizational_unit" "nonprod" {
  name      = "NonProd"
  parent_id = aws_organizations_organizational_unit.workloads.id
  tags      = var.tags
}

resource "aws_organizations_organizational_unit" "prod" {
  name      = "Prod"
  parent_id = aws_organizations_organizational_unit.workloads.id
  tags      = var.tags
}

resource "aws_organizations_organizational_unit" "sandbox" {
  name      = "Sandbox"
  parent_id = aws_organizations_organization.this.roots[0].id
  tags      = var.tags
}

locals {
  account_definitions = {
    security = {
      parent_id = aws_organizations_organizational_unit.security.id
    }
    dev = {
      parent_id = aws_organizations_organizational_unit.nonprod.id
    }
    staging = {
      parent_id = aws_organizations_organizational_unit.nonprod.id
    }
    prod = {
      parent_id = aws_organizations_organizational_unit.prod.id
    }
    preview = {
      parent_id = aws_organizations_organizational_unit.sandbox.id
    }
  }
}

resource "aws_organizations_account" "members" {
  for_each = {
    for key, def in local.account_definitions :
    key => def if contains(var.enabled_accounts, key)
  }

  name                       = "${var.account_name_prefix}-${each.key}"
  email                      = "${var.account_email_prefix}+aws-${each.key}@${var.account_email_domain}"
  parent_id                  = each.value.parent_id
  role_name                  = "OrganizationAccountAccessRole"
  iam_user_access_to_billing = "DENY"
  close_on_deletion          = false

  tags = merge(var.tags, {
    AccountRole = each.key
  })

  lifecycle {
    ignore_changes = [
      role_name,
      iam_user_access_to_billing,
    ]
  }
}

module "scp_guardrails" {
  source = "../../modules/org-scp-guardrails"

  organization_root_id = aws_organizations_organization.this.roots[0].id

  region_restricted_ou_ids = {
    workloads = aws_organizations_organizational_unit.workloads.id
    sandbox   = aws_organizations_organizational_unit.sandbox.id
  }

  sandbox_ou_id                 = aws_organizations_organizational_unit.sandbox.id
  allowed_regions               = var.allowed_regions
  enable_region_restriction     = true
  enable_sandbox_cost_guardrail = true
  tags                          = var.tags
}

resource "aws_budgets_budget" "monthly_consolidated" {
  name         = "${var.account_name_prefix}-monthly-cost-guardrail"
  budget_type  = "COST"
  limit_amount = var.monthly_budget_limit_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = var.budget_alert_emails
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = var.budget_alert_emails
  }

  tags = var.tags
}
