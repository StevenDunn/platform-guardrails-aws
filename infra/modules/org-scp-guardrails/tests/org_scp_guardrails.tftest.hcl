mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_organizations_policy" {
    defaults = {
      id  = "p-mock12345"
      arn = "arn:aws:organizations::000000000000:policy/o-mockorg/service_control_policy/p-mock12345"
    }
  }
}

variables {
  organization_root_id = "r-ab12"
  region_restricted_ou_ids = {
    workloads = "ou-ab12-11111111"
    sandbox   = "ou-ab12-22222222"
  }
  sandbox_ou_id = "ou-ab12-22222222"
}

run "all_scps_enabled_defaults" {
  command = apply

  assert {
    condition     = aws_organizations_policy.deny_leave_org_and_root_usage.type == "SERVICE_CONTROL_POLICY"
    error_message = "Expected DenyLeaveOrgAndRootUsage to be a SERVICE_CONTROL_POLICY."
  }

  assert {
    condition     = aws_organizations_policy_attachment.deny_leave_org_and_root_usage.target_id == "r-ab12"
    error_message = "Expected DenyLeaveOrgAndRootUsage to attach to organization_root_id."
  }

  assert {
    condition     = aws_organizations_policy_attachment.protect_security_baseline_controls.target_id == "r-ab12"
    error_message = "Expected ProtectSecurityBaselineControls to attach to organization_root_id."
  }

  assert {
    condition     = length(aws_organizations_policy.restrict_allowed_regions) == 1 && length(aws_organizations_policy_attachment.restrict_allowed_regions) == 2
    error_message = "Expected RestrictAllowedRegions to be created and attached to both specified OUs."
  }

  assert {
    condition     = length(aws_organizations_policy.sandbox_cost_and_scope_guardrail) == 1 && aws_organizations_policy_attachment.sandbox_cost_and_scope_guardrail[0].target_id == "ou-ab12-22222222"
    error_message = "Expected SandboxCostAndScopeGuardrail to attach to sandbox_ou_id."
  }

  assert {
    condition     = length(keys(output.scp_ids)) == 4 && length(keys(output.scp_arns)) == 4
    error_message = "Expected all 4 SCP IDs and ARNs in module outputs."
  }
}

run "optional_scps_disabled" {
  command = apply

  variables {
    enable_region_restriction     = false
    enable_sandbox_cost_guardrail = false
    sandbox_ou_id                 = ""
  }

  assert {
    condition     = length(aws_organizations_policy.restrict_allowed_regions) == 0 && length(aws_organizations_policy_attachment.restrict_allowed_regions) == 0
    error_message = "Expected RestrictAllowedRegions resources to be omitted when disabled."
  }

  assert {
    condition     = length(aws_organizations_policy.sandbox_cost_and_scope_guardrail) == 0 && length(aws_organizations_policy_attachment.sandbox_cost_and_scope_guardrail) == 0
    error_message = "Expected SandboxCostAndScopeGuardrail resources to be omitted when disabled."
  }

  assert {
    condition     = length(keys(output.scp_ids)) == 2 && length(keys(output.scp_arns)) == 2
    error_message = "Expected only the 2 mandatory root SCPs in outputs when optional SCPs are disabled."
  }
}

run "rejects_invalid_organization_root_id" {
  command = plan

  variables {
    organization_root_id = "not-a-root-id"
  }

  expect_failures = [
    var.organization_root_id,
  ]
}

run "rejects_invalid_region_restricted_ou_id" {
  command = plan

  variables {
    region_restricted_ou_ids = {
      workloads = "bad-ou-id"
    }
  }

  expect_failures = [
    var.region_restricted_ou_ids,
  ]
}

run "rejects_missing_sandbox_ou_when_enabled" {
  command = plan

  variables {
    enable_sandbox_cost_guardrail = true
    sandbox_ou_id                 = ""
  }

  expect_failures = [
    var.sandbox_ou_id,
  ]
}

run "rejects_invalid_sandbox_ou_id" {
  command = plan

  variables {
    sandbox_ou_id = "ou-invalid"
  }

  expect_failures = [
    var.sandbox_ou_id,
  ]
}

run "rejects_empty_allowed_regions" {
  command = plan

  variables {
    allowed_regions = []
  }

  expect_failures = [
    var.allowed_regions,
  ]
}

run "rejects_invalid_region_name" {
  command = plan

  variables {
    allowed_regions = ["US_EAST_1"]
  }

  expect_failures = [
    var.allowed_regions,
  ]
}
