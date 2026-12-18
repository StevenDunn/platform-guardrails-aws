data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_iam_policy_document" "ci_plan_readonly" {
  count = var.tfstate_bucket_name != "" ? 1 : 0

  source_policy_documents = var.inline_policy_json != null && var.inline_policy_json != "" ? [var.inline_policy_json] : []

  statement {
    sid       = "ListDevStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.tfstate_bucket_name}"]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["dev/terraform.tfstate", "dev/terraform.tfstate.tflock"]
    }
  }

  statement {
    sid     = "ReadDevStateAndLock"
    effect  = "Allow"
    actions = ["s3:GetObject"]

    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::${var.tfstate_bucket_name}/dev/terraform.tfstate",
      "arn:${data.aws_partition.current.partition}:s3:::${var.tfstate_bucket_name}/dev/terraform.tfstate.tflock",
    ]
  }

  statement {
    sid    = "ManageDevLockfileOnly"
    effect = "Allow"

    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::${var.tfstate_bucket_name}/dev/terraform.tfstate.tflock",
    ]
  }

  statement {
    sid    = "ReadDevGitHubOidcProvider"
    effect = "Allow"

    actions = [
      "iam:GetOpenIDConnectProvider",
      "iam:ListOpenIDConnectProviderTags",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com",
    ]
  }

  statement {
    sid    = "ReadDevGitHubOidcRole"
    effect = "Allow"

    actions = [
      "iam:GetRole",
      "iam:ListRoleTags",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:GetRolePolicy",
      "iam:ListInstanceProfilesForRole",
    ]

    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${var.role_name}",
    ]
  }
}

module "github_oidc_role" {
  source = "../../modules/github-oidc-role"

  create_oidc_provider       = var.create_oidc_provider
  existing_oidc_provider_arn = var.existing_oidc_provider_arn
  github_org                 = var.github_org
  github_org_id              = var.github_org_id
  github_repo                = var.github_repo
  github_repo_id             = var.github_repo_id
  allowed_subs               = var.allowed_subs
  role_name                  = var.role_name
  max_session_duration       = var.max_session_duration
  policy_arns                = var.policy_arns
  inline_policy_json         = var.tfstate_bucket_name != "" ? data.aws_iam_policy_document.ci_plan_readonly[0].json : var.inline_policy_json
  tags                       = var.tags
}
