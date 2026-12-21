output "role_arn" {
  description = "ARN of the IAM role for GitHub Actions OIDC authentication."
  value       = aws_iam_role.this.arn
}

output "role_name" {
  description = "Name of the IAM role for the GitHub Actions OIDC authentication."
  value       = aws_iam_role.this.name
}

output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider used by this role."
  value       = local.oidc_provider_arn
}

output "allowed_subs" {
  description = "Effective list of OIDC subject claims permitted to assume the role."
  value       = local.effective_subs
}

output "effective_subs" {
  description = "Resolved list of OIDC subject claims configured in the IAM role trust policy."
  value       = local.effective_subs
}