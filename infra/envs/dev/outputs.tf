output "github_oidc_role_arn" {
  description = "ARN of the GitHub Actions OIDC IAM role"
  value       = module.github_oidc_role.role_arn
}

output "github_oidc_role_name" {
  description = "Name of the GitHub Actions OIDC IAM role"
  value       = module.github_oidc_role.role_name
}

output "github_oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider"
  value       = module.github_oidc_role.oidc_provider_arn
}

output "github_oidc_allowed_subs" {
  description = "Resolved subject claims allowed by the OIDC trust policy"
  value       = module.github_oidc_role.allowed_subs
}