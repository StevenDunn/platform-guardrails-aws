output "organization_id" {
  description = "AWS Organizations ID."
  value       = aws_organizations_organization.this.id
}

output "organization_root_id" {
  description = "AWS Organizations root ID."
  value       = aws_organizations_organization.this.roots[0].id
}

output "ou_ids" {
  description = "Map of Organizational Unit names to their AWS Organizations OU IDs."
  value = {
    security  = aws_organizations_organizational_unit.security.id
    workloads = aws_organizations_organizational_unit.workloads.id
    nonprod   = aws_organizations_organizational_unit.nonprod.id
    prod      = aws_organizations_organizational_unit.prod.id
    sandbox   = aws_organizations_organizational_unit.sandbox.id
  }
}

output "account_ids" {
  description = "Map of enabled member account roles to their 12-digit AWS account IDs."
  value = {
    for key, acct in aws_organizations_account.members :
    key => acct.id
  }
}

output "scp_ids" {
  description = "Map of Service Control Policy names to their policy IDs."
  value       = module.scp_guardrails.scp_ids
}
