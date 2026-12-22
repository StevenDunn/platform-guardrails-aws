output "role_arn" {
  description = "ARN of the app-scoped GitHub Actions deployment IAM role."
  value       = module.oidc_role.role_arn
}

output "role_name" {
  description = "Name of the app-scoped GitHub Actions deployment IAM role."
  value       = module.oidc_role.role_name
}

output "effective_subs" {
  description = "Resolved immutable OIDC subject claims permitted to assume the app deploy role."
  value       = module.oidc_role.effective_subs
}
