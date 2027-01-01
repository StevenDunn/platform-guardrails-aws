output "account_id" {
  description = "AWS account ID where preview-bootstrap is deployed."
  value       = local.account_id
}

output "github_oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC identity provider in the preview account."
  value       = module.github_oidc_role.oidc_provider_arn
}

output "github_oidc_role_arn" {
  description = "ARN of the GitHub Actions preview deployer OIDC IAM role (set as PREVIEW_OIDC_ROLE_ARN)."
  value       = module.github_oidc_role.role_arn
}

output "github_oidc_effective_subs" {
  description = "Resolved OIDC subject claims permitted to assume the preview deployer role."
  value       = module.github_oidc_role.effective_subs
}

output "cloudtrail_arn" {
  description = "ARN of the preview account CloudTrail trail."
  value       = module.security_baseline.cloudtrail_arn
}

output "cloudtrail_bucket_id" {
  description = "ID of the preview account CloudTrail S3 bucket."
  value       = module.security_baseline.cloudtrail_bucket_id
}

output "preview_role_permissions_boundary_arn" {
  description = "ARN of the mandatory IAM Permissions Boundary policy attached to all preview-pr-* IAM roles (ADR-0017)."
  value       = aws_iam_policy.preview_role_boundary.arn
}
