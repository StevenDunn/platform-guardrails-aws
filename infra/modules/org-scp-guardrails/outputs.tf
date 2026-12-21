output "scp_ids" {
  description = "Map of enabled Service Control Policy names to their AWS Organizations policy IDs."
  value = merge(
    {
      deny_leave_org_and_root_usage      = aws_organizations_policy.deny_leave_org_and_root_usage.id
      protect_security_baseline_controls = aws_organizations_policy.protect_security_baseline_controls.id
    },
    var.enable_region_restriction ? {
      restrict_allowed_regions = aws_organizations_policy.restrict_allowed_regions[0].id
    } : {},
    var.enable_sandbox_cost_guardrail ? {
      sandbox_cost_and_scope_guardrail = aws_organizations_policy.sandbox_cost_and_scope_guardrail[0].id
    } : {},
  )
}

output "scp_arns" {
  description = "Map of enabled Service Control Policy names to their AWS Organizations policy ARNs."
  value = merge(
    {
      deny_leave_org_and_root_usage      = aws_organizations_policy.deny_leave_org_and_root_usage.arn
      protect_security_baseline_controls = aws_organizations_policy.protect_security_baseline_controls.arn
    },
    var.enable_region_restriction ? {
      restrict_allowed_regions = aws_organizations_policy.restrict_allowed_regions[0].arn
    } : {},
    var.enable_sandbox_cost_guardrail ? {
      sandbox_cost_and_scope_guardrail = aws_organizations_policy.sandbox_cost_and_scope_guardrail[0].arn
    } : {},
  )
}
