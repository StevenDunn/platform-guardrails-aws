data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.name

  create_access_logs_bucket = var.access_logs_bucket_name != ""
}

# Account-level ECS service-linked role required before the first Fargate service is created in a fresh member account.
resource "aws_iam_service_linked_role" "ecs" {
  count            = var.create_ecs_service_linked_role ? 1 : 0
  aws_service_name = "ecs.amazonaws.com"
  description      = "Service-linked role enabling Amazon ECS Fargate preview services in the preview account."
}

# Dedicated SSE-S3 destination bucket for preview account CloudTrail server access logging (CIS 3.3).
resource "aws_s3_bucket" "access_logs" {
  #checkov:skip=CKV_AWS_18:This bucket is the S3 server access log destination itself (avoids circular logging).
  #checkov:skip=CKV_AWS_144:Single-region sandbox access-log destination bucket does not require cross-region replication.
  #checkov:skip=CKV_AWS_145:AWS S3 Server Access Logging destination buckets require SSE-S3 (AES256); SSE-KMS is unsupported by logging.s3.amazonaws.com.
  #checkov:skip=CKV2_AWS_62:Access-log destination bucket does not require SNS/SQS/Lambda event notifications per ADR-0003.
  count         = local.create_access_logs_bucket ? 1 : 0
  bucket        = var.access_logs_bucket_name
  force_destroy = false

  tags = var.tags
}

resource "aws_s3_bucket_ownership_controls" "access_logs" {
  count  = local.create_access_logs_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  count  = local.create_access_logs_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "access_logs" {
  count  = local.create_access_logs_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  count  = local.create_access_logs_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "access_logs" {
  count  = local.create_access_logs_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id

  rule {
    id     = "access-logs-hygiene"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }

  depends_on = [aws_s3_bucket_versioning.access_logs]
}

data "aws_iam_policy_document" "access_logs" {
  count = local.create_access_logs_bucket ? 1 : 0

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.access_logs[0].arn,
      "${aws_s3_bucket.access_logs[0].arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid     = "AllowS3ServerAccessLogDelivery"
    effect  = "Allow"
    actions = ["s3:PutObject"]

    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }

    resources = ["${aws_s3_bucket.access_logs[0].arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "access_logs" {
  count  = local.create_access_logs_bucket ? 1 : 0
  bucket = aws_s3_bucket.access_logs[0].id
  policy = data.aws_iam_policy_document.access_logs[0].json

  depends_on = [
    aws_s3_bucket_ownership_controls.access_logs,
    aws_s3_bucket_public_access_block.access_logs,
  ]
}

module "security_baseline" {
  source = "../../modules/aws-security-baseline"

  name_prefix                       = var.name_prefix
  enable_cloudtrail                 = var.enable_cloudtrail
  cloudtrail_bucket_name            = var.cloudtrail_bucket_name
  logging_target_bucket             = var.access_logs_bucket_name
  logging_target_prefix             = "cloudtrail-bucket-logs/"
  enable_kms_cmk                    = false
  enable_guardduty                  = false
  enable_security_hub               = false
  enable_aws_config                 = false
  enable_cloudtrail_cloudwatch_logs = false
  tags                              = var.tags

  depends_on = [aws_s3_bucket_policy.access_logs]
}

# Least-privilege, prefix-scoped IAM policy for ephemeral PR preview lifecycle (ADR-0012).
data "aws_iam_policy_document" "preview_deployer" {
  #checkov:skip=CKV_AWS_111:ecs:DeregisterTaskDefinition is an AWS IAM action with no resource-level ARN support (required for preview cleanup); all other writes are scoped to preview-pr-* or the isolated preview sandbox account/region.
  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" ? [1] : []

    content {
      sid       = "ListPreviewStateBucket"
      effect    = "Allow"
      actions   = ["s3:ListBucket"]
      resources = ["arn:${local.partition}:s3:::${var.tfstate_bucket_name}"]

      condition {
        test     = "StringLike"
        variable = "s3:prefix"
        values   = ["previews/*", "previews/*.tflock"]
      }
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" ? [1] : []

    content {
      sid    = "ManagePreviewStateAndLocks"
      effect = "Allow"
      actions = [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
      ]
      resources = ["arn:${local.partition}:s3:::${var.tfstate_bucket_name}/previews/*"]
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" && var.tfstate_kms_key_arn != "" ? [1] : []

    content {
      sid    = "UseSharedStateKmsKey"
      effect = "Allow"
      actions = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:GenerateDataKey*",
      ]
      resources = [var.tfstate_kms_key_arn]

      condition {
        test     = "StringEquals"
        variable = "kms:ViaService"
        values   = ["s3.${local.region}.amazonaws.com"]
      }

      condition {
        test     = "StringEquals"
        variable = "kms:EncryptionContext:aws:s3:arn"
        values   = ["arn:${local.partition}:s3:::${var.tfstate_bucket_name}"]
      }
    }
  }

  statement {
    sid    = "CreatePreviewIamRolesWithBoundary"
    effect = "Allow"
    actions = [
      "iam:CreateRole",
    ]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/preview-pr-*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [aws_iam_policy.preview_role_boundary.arn]
    }
  }

  statement {
    sid    = "ManagePreviewIamRoles"
    effect = "Allow"
    actions = [
      "iam:DeleteRole",
      "iam:DeleteRolePolicy",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
      "iam:ListRolePolicies",
      "iam:ListRoleTags",
      "iam:PutRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:UpdateAssumeRolePolicy",
    ]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/preview-pr-*"]
  }

  statement {
    sid    = "DenyPreviewBoundaryTampering"
    effect = "Deny"
    actions = [
      "iam:DeleteRolePermissionsBoundary",
      "iam:PutRolePermissionsBoundary",
      "iam:CreatePolicyVersion",
      "iam:DeletePolicy",
      "iam:DeletePolicyVersion",
      "iam:SetDefaultPolicyVersion",
    ]
    resources = [
      "arn:${local.partition}:iam::${local.account_id}:role/preview-pr-*",
      aws_iam_policy.preview_role_boundary.arn,
    ]
  }

  statement {
    sid       = "PassPreviewEcsRoles"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/preview-pr-*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  statement {
    sid    = "ManagePreviewEcrRepos"
    effect = "Allow"
    actions = [
      "ecr:BatchDeleteImage",
      "ecr:CreateRepository",
      "ecr:DeleteLifecyclePolicy",
      "ecr:DeleteRepository",
      "ecr:DeleteRepositoryPolicy",
      "ecr:DescribeRepositories",
      "ecr:GetLifecyclePolicy",
      "ecr:GetRepositoryPolicy",
      "ecr:ListImages",
      "ecr:ListTagsForResource",
      "ecr:PutImageScanningConfiguration",
      "ecr:PutImageTagMutability",
      "ecr:PutLifecyclePolicy",
      "ecr:SetRepositoryPolicy",
      "ecr:TagResource",
      "ecr:UntagResource",
    ]
    resources = ["arn:${local.partition}:ecr:${local.region}:${local.account_id}:repository/preview-pr-*"]
  }

  statement {
    sid    = "ManagePreviewLogGroups"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:DeleteLogGroup",
      "logs:DeleteRetentionPolicy",
      "logs:ListTagsForResource",
      "logs:PutRetentionPolicy",
      "logs:TagResource",
      "logs:UntagResource",
    ]
    resources = [
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/ecs/preview-pr-*",
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/ecs/preview-pr-*:*",
    ]
  }

  statement {
    sid       = "DescribePreviewLogGroups"
    effect    = "Allow"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
  }

  statement {
    sid    = "ManagePreviewEcsResources"
    effect = "Allow"
    actions = [
      "ecs:CreateCluster",
      "ecs:CreateService",
      "ecs:DeleteCluster",
      "ecs:DeleteService",
      "ecs:DeleteTaskDefinitions",
      "ecs:DescribeClusters",
      "ecs:DescribeServices",
      "ecs:ListTagsForResource",
      "ecs:PutClusterCapacityProviders",
      "ecs:RegisterTaskDefinition",
      "ecs:TagResource",
      "ecs:UntagResource",
      "ecs:UpdateCluster",
      "ecs:UpdateService",
    ]
    resources = [
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:cluster/preview-pr-*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:service/preview-pr-*/*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:task-definition/preview-pr-*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:task-definition/preview-pr-*:*",
    ]
  }

  statement {
    sid    = "ManagePreviewEc2Networking"
    effect = "Allow"
    actions = [
      "ec2:AssociateRouteTable",
      "ec2:AttachInternetGateway",
      "ec2:AuthorizeSecurityGroupEgress",
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:CreateInternetGateway",
      "ec2:CreateRoute",
      "ec2:CreateRouteTable",
      "ec2:CreateSecurityGroup",
      "ec2:CreateSubnet",
      "ec2:CreateTags",
      "ec2:CreateVpc",
      "ec2:CreateVpcEndpoint",
      "ec2:DeleteInternetGateway",
      "ec2:DeleteRoute",
      "ec2:DeleteRouteTable",
      "ec2:DeleteSecurityGroup",
      "ec2:DeleteSubnet",
      "ec2:DeleteTags",
      "ec2:DeleteVpc",
      "ec2:DeleteVpcEndpoints",
      "ec2:DescribeVpcAttribute",
      "ec2:DetachInternetGateway",
      "ec2:DisassociateRouteTable",
      "ec2:ModifySubnetAttribute",
      "ec2:ModifyVpcAttribute",
      "ec2:ModifyVpcEndpoint",
      "ec2:ReplaceRoute",
      "ec2:ReplaceRouteTableAssociation",
      "ec2:RevokeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress",
    ]
    resources = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:*"]
  }

  statement {
    sid    = "UnrestrictablePreviewApis"
    effect = "Allow"
    actions = [
      "ec2:DescribeAccountAttributes",
      "ec2:DescribeAvailabilityZones",
      "ec2:DescribeInternetGateways",
      "ec2:DescribeNetworkInterfaces",
      "ec2:DescribePrefixLists",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroupRules",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeTags",
      "ec2:DescribeVpcEndpoints",
      "ec2:DescribeVpcs",
      "ecs:DeregisterTaskDefinition",
      "ecs:DescribeTaskDefinition",
      "ecs:ListClusters",
      "sts:GetCallerIdentity",
    ]
    resources = ["*"]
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
  role_name                  = var.role_name
  allowed_environments       = ["preview"]
  allowed_branches           = []
  allow_pull_requests        = false
  inline_policy_json         = data.aws_iam_policy_document.preview_deployer.json
  tags                       = var.tags
}

data "aws_iam_policy_document" "preview_role_boundary" {
  statement {
    sid       = "AllowEcrAuthorizationToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "AllowPreviewEcrPull"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
    ]
    resources = ["arn:${local.partition}:ecr:${local.region}:${local.account_id}:repository/preview-pr-*"]
  }

  statement {
    sid    = "AllowPreviewCloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/ecs/preview-pr-*:*"]
  }
}

resource "aws_iam_policy" "preview_role_boundary" {
  name        = "preview-role-permissions-boundary"
  description = "Mandatory IAM Permissions Boundary capping all preview-pr-* IAM roles to scoped ECR pull and CloudWatch Logs (ADR-0017)."
  policy      = data.aws_iam_policy_document.preview_role_boundary.json
  tags        = var.tags
}
