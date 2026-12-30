locals {
  use_immutable_sub = var.github_org_id != "" && var.github_repo_id != ""
  repo_sub_prefix   = local.use_immutable_sub ? "repo:${var.github_org}@${var.github_org_id}/${var.github_repo}@${var.github_repo_id}:" : "repo:${var.github_org}/${var.github_repo}:"

  default_subs = [
    "${local.repo_sub_prefix}ref:refs/heads/main",
    "${local.repo_sub_prefix}pull_request"
  ]

  structured_subs = concat(
    [for branch in var.allowed_branches : "${local.repo_sub_prefix}ref:refs/heads/${branch}"],
    [for env in var.allowed_environments : "${local.repo_sub_prefix}environment:${env}"],
    var.allow_pull_requests ? ["${local.repo_sub_prefix}pull_request"] : []
  )

  explicit_subs      = distinct(concat(var.allowed_subs, local.structured_subs))
  effective_subs     = length(local.explicit_subs) > 0 ? local.explicit_subs : local.default_subs
  sub_condition_test = anytrue([for sub in local.effective_subs : strcontains(sub, "*") || strcontains(sub, "?")]) ? "StringLike" : "StringEquals"

  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : var.existing_oidc_provider_arn
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]

  tags = var.tags
}

data "aws_iam_policy_document" "github_assume_role" {
  statement {
    sid     = "GitHubActionsOIDCAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = local.sub_condition_test
      variable = "token.actions.githubusercontent.com:sub"
      values   = local.effective_subs
    }
  }
}

resource "aws_iam_role" "this" {
  name                 = var.role_name
  assume_role_policy   = data.aws_iam_policy_document.github_assume_role.json
  max_session_duration = var.max_session_duration

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = toset(var.policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_iam_role_policy" "inline" {
  count = length(var.inline_policy_json) > 0 ? 1 : 0

  name   = "${var.role_name}-inline"
  role   = aws_iam_role.this.id
  policy = var.inline_policy_json
}