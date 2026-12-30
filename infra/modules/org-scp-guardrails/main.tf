data "aws_iam_policy_document" "deny_leave_org_and_root_usage" {
  statement {
    sid       = "DenyLeaveOrganization"
    effect    = "Deny"
    actions   = ["organizations:LeaveOrganization"]
    resources = ["*"]
  }

  statement {
    sid       = "DenyRootUserActions"
    effect    = "Deny"
    actions   = ["*"]
    resources = ["*"]

    condition {
      test     = "StringLike"
      variable = "aws:PrincipalArn"
      values   = ["arn:aws:iam::*:root"]
    }
  }
}

resource "aws_organizations_policy" "deny_leave_org_and_root_usage" {
  name        = "DenyLeaveOrgAndRootUsage"
  description = "Blocks member accounts from leaving AWS Organizations and blocks root user API calls."
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.deny_leave_org_and_root_usage.json

  tags = var.tags
}

resource "aws_organizations_policy_attachment" "deny_leave_org_and_root_usage" {
  policy_id = aws_organizations_policy.deny_leave_org_and_root_usage.id
  target_id = var.organization_root_id
}

data "aws_iam_policy_document" "protect_security_baseline_controls" {
  statement {
    sid    = "DenyDisableCoreSecurityControls"
    effect = "Deny"

    actions = [
      "ec2:DisableEbsEncryptionByDefault",
      "cloudtrail:StopLogging",
      "cloudtrail:DeleteTrail",
      "access-analyzer:DeleteAnalyzer",
      "config:StopConfigurationRecorder",
      "config:DeleteConfigurationRecorder",
      "guardduty:DeleteDetector",
      "guardduty:DisassociateFromMasterAccount",
      "securityhub:DisableSecurityHub",
    ]

    resources = ["*"]
  }

  statement {
    sid       = "DenyRelaxAccountS3PublicAccessBlock"
    effect    = "Deny"
    actions   = ["s3:PutAccountPublicAccessBlock"]
    resources = ["*"]

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = ["arn:aws:iam::*:role/OrganizationAccountAccessRole"]
    }
  }
}

resource "aws_organizations_policy" "protect_security_baseline_controls" {
  name        = "ProtectSecurityBaselineControls"
  description = "Prevents member accounts from disabling core security baseline controls or weakening account-level S3 Public Access Block."
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.protect_security_baseline_controls.json

  tags = var.tags
}

resource "aws_organizations_policy_attachment" "protect_security_baseline_controls" {
  policy_id = aws_organizations_policy.protect_security_baseline_controls.id
  target_id = var.organization_root_id
}

data "aws_iam_policy_document" "restrict_allowed_regions" {
  statement {
    sid    = "DenyUnapprovedRegions"
    effect = "Deny"

    not_actions = [
      "account:*",
      "aws-portal:*",
      "budgets:*",
      "ce:*",
      "cloudfront:*",
      "globalaccelerator:*",
      "iam:*",
      "organizations:*",
      "route53:*",
      "shield:*",
      "sts:*",
      "support:*",
      "waf:*",
    ]

    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }
}

resource "aws_organizations_policy" "restrict_allowed_regions" {
  count = var.enable_region_restriction ? 1 : 0

  name        = "RestrictAllowedRegions"
  description = "Denies non-global AWS service actions outside the approved regions."
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.restrict_allowed_regions.json

  tags = var.tags
}

resource "aws_organizations_policy_attachment" "restrict_allowed_regions" {
  for_each = var.enable_region_restriction ? var.region_restricted_ou_ids : {}

  policy_id = aws_organizations_policy.restrict_allowed_regions[0].id
  target_id = each.value
}

data "aws_iam_policy_document" "sandbox_cost_and_scope_guardrail" {
  statement {
    sid    = "DenyHighCostServicesInSandbox"
    effect = "Deny"

    actions = [
      "ec2:CreateNatGateway",
      "rds:CreateDBInstance",
      "rds:CreateDBCluster",
      "eks:*",
      "redshift:*",
      "sagemaker:*",
      "emr:*",
    ]

    resources = ["*"]
  }
}

resource "aws_organizations_policy" "sandbox_cost_and_scope_guardrail" {
  count = var.enable_sandbox_cost_guardrail ? 1 : 0

  name        = "SandboxCostAndScopeGuardrail"
  description = "Blocks high-cost and out-of-scope AWS services inside the ephemeral PR preview sandbox OU."
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.sandbox_cost_and_scope_guardrail.json

  tags = var.tags
}

resource "aws_organizations_policy_attachment" "sandbox_cost_and_scope_guardrail" {
  count = var.enable_sandbox_cost_guardrail ? 1 : 0

  policy_id = aws_organizations_policy.sandbox_cost_and_scope_guardrail[0].id
  target_id = var.sandbox_ou_id
}
