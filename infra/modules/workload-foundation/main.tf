data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  create_access_logs_bucket = var.enable_cloudtrail && var.access_logs_bucket_name != ""
  partition                 = data.aws_partition.current.partition
  account_id                = data.aws_caller_identity.current.account_id
  region                    = data.aws_region.current.name

  workload_bucket_arns = compact([
    var.enable_cloudtrail && var.cloudtrail_bucket_name != "" ? "arn:${local.partition}:s3:::${var.cloudtrail_bucket_name}" : "",
    local.create_access_logs_bucket ? "arn:${local.partition}:s3:::${var.access_logs_bucket_name}" : "",
  ])
}

# Dedicated SSE-S3 server access logging destination bucket for CloudTrail logs (S3 log delivery requires AES256).
resource "aws_s3_bucket" "access_logs" {
  #checkov:skip=CKV_AWS_18:This bucket is the S3 server access log destination itself (avoids circular logging).
  #checkov:skip=CKV_AWS_144:Single-region workload log bucket does not require cross-region replication per ADR-0003/ADR-0010.
  #checkov:skip=CKV_AWS_145:AWS S3 Server Access Logging destination buckets require SSE-S3 (AES256); SSE-KMS is unsupported by logging.s3.amazonaws.com.
  #checkov:skip=CKV2_AWS_62:Workload access-log destination bucket does not require event notifications per ADR-0003.
  count = local.create_access_logs_bucket ? 1 : 0

  bucket        = var.access_logs_bucket_name
  force_destroy = false
  tags          = var.tags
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

  depends_on = [aws_s3_bucket_public_access_block.access_logs]
}

module "security_baseline" {
  source = "../aws-security-baseline"

  name_prefix                       = var.name_prefix
  enable_cloudtrail                 = var.enable_cloudtrail
  cloudtrail_bucket_name            = var.cloudtrail_bucket_name
  is_organization_trail             = false
  logging_target_bucket             = local.create_access_logs_bucket ? var.access_logs_bucket_name : ""
  logging_target_prefix             = "cloudtrail-bucket-access-logs/"
  access_analyzer_type              = "ACCOUNT"
  enable_kms_cmk                    = var.enable_kms_cmk
  enable_guardduty                  = var.enable_guardduty
  enable_security_hub               = var.enable_security_hub
  enable_aws_config                 = var.enable_aws_config
  enable_cloudtrail_cloudwatch_logs = var.enable_cloudtrail_cloudwatch_logs
  tags                              = var.tags

  depends_on = [aws_s3_bucket_policy.access_logs]
}

module "vpc" {
  source = "../guarded-vpc"

  name_prefix                      = var.name_prefix
  vpc_cidr                         = var.vpc_cidr
  availability_zones               = var.availability_zones
  public_subnet_cidrs              = var.public_subnet_cidrs
  private_app_subnet_cidrs         = var.private_app_subnet_cidrs
  private_data_subnet_cidrs        = var.private_data_subnet_cidrs
  create_db_subnet_group           = var.create_db_subnet_group
  enable_s3_gateway_endpoint       = true
  enable_dynamodb_gateway_endpoint = true
  enable_nat_gateway               = var.enable_nat_gateway
  single_nat_gateway               = var.single_nat_gateway
  interface_endpoints              = var.interface_endpoints
  enable_flow_logs                 = var.enable_flow_logs
  tags                             = var.tags
}

module "app_security_group" {
  source = "../guarded-security-group"

  name                     = "${var.name_prefix}-app-sg"
  description              = "Private application security group for ${var.environment} Fargate workloads."
  vpc_id                   = module.vpc.vpc_id
  allow_public_web_ingress = false

  ingress_rules = {
    internal_app_http = {
      description = "Allow application traffic from internal VPC CIDR only."
      ip_protocol = "tcp"
      from_port   = var.container_port
      to_port     = var.container_port
      cidr_ipv4   = var.vpc_cidr
    }
  }

  egress_rules = {
    vpc_https = {
      description = "Allow HTTPS egress within the VPC CIDR for private AWS endpoints and internal services."
      ip_protocol = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = var.vpc_cidr
    }
  }

  tags = var.tags
}

module "ecr_repo" {
  source = "../guarded-ecr-repo"

  name         = "${var.name_prefix}-app"
  force_delete = var.ecr_force_delete
  tags         = var.tags
}

module "ecs_fargate" {
  source = "../guarded-ecs-fargate"

  name_prefix                = var.name_prefix
  private_subnet_ids         = module.vpc.private_app_subnet_ids
  security_group_ids         = [module.app_security_group.security_group_id]
  container_image            = var.container_image
  container_port             = var.container_port
  desired_count              = var.desired_count
  enable_container_insights  = var.enable_container_insights
  enable_execute_command     = var.enable_execute_command
  deployment_controller_type = var.deployment_controller_type
  ecr_repository_arns        = [module.ecr_repo.repository_arn]
  tags                       = var.tags
}

data "aws_iam_policy_document" "ci_plan_readonly" {
  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" && var.tfstate_key != "" ? [1] : []

    content {
      sid       = "ListEnvStateBucket"
      effect    = "Allow"
      actions   = ["s3:ListBucket"]
      resources = ["arn:${local.partition}:s3:::${var.tfstate_bucket_name}"]

      condition {
        test     = "StringLike"
        variable = "s3:prefix"
        values   = [var.tfstate_key, "${var.tfstate_key}.tflock"]
      }
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" && var.tfstate_key != "" ? [1] : []

    content {
      sid     = "ReadEnvStateAndLock"
      effect  = "Allow"
      actions = ["s3:GetObject"]
      resources = [
        "arn:${local.partition}:s3:::${var.tfstate_bucket_name}/${var.tfstate_key}",
        "arn:${local.partition}:s3:::${var.tfstate_bucket_name}/${var.tfstate_key}.tflock",
      ]
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" && var.tfstate_key != "" ? [1] : []

    content {
      sid    = "ManageEnvLockfileOnly"
      effect = "Allow"
      actions = [
        "s3:PutObject",
        "s3:DeleteObject",
      ]
      resources = [
        "arn:${local.partition}:s3:::${var.tfstate_bucket_name}/${var.tfstate_key}.tflock",
      ]
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_kms_key_arn != "" ? [1] : []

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
    }
  }

  statement {
    sid    = "ReadWorkloadIamMetadata"
    effect = "Allow"
    actions = [
      "iam:GetOpenIDConnectProvider",
      "iam:ListOpenIDConnectProviderTags",
      "iam:GetRole",
      "iam:ListRoleTags",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:GetRolePolicy",
      "iam:ListInstanceProfilesForRole",
    ]
    resources = [
      "arn:${local.partition}:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com",
      "arn:${local.partition}:iam::${local.account_id}:role/${var.oidc_role_name}",
      "arn:${local.partition}:iam::${local.account_id}:role/${var.name_prefix}-*",
    ]
  }

  dynamic "statement" {
    for_each = length(local.workload_bucket_arns) > 0 ? [1] : []

    content {
      sid    = "ReadWorkloadS3MetadataOnly"
      effect = "Allow"
      actions = [
        "s3:GetAccelerateConfiguration",
        "s3:GetBucketAcl",
        "s3:GetBucketCORS",
        "s3:GetBucketLocation",
        "s3:GetBucketLogging",
        "s3:GetBucketObjectLockConfiguration",
        "s3:GetBucketOwnershipControls",
        "s3:GetBucketPolicy",
        "s3:GetBucketPublicAccessBlock",
        "s3:GetBucketRequestPayment",
        "s3:GetBucketTagging",
        "s3:GetBucketVersioning",
        "s3:GetBucketWebsite",
        "s3:GetEncryptionConfiguration",
        "s3:GetLifecycleConfiguration",
        "s3:GetReplicationConfiguration",
        "s3:ListBucket",
      ]
      resources = local.workload_bucket_arns
    }
  }

  statement {
    sid    = "ReadWorkloadSecurityAndDataMetadata"
    effect = "Allow"
    actions = [
      "access-analyzer:GetAnalyzer",
      "access-analyzer:ListTagsForResource",
      "cloudtrail:GetEventSelectors",
      "cloudtrail:GetTrail",
      "cloudtrail:GetTrailStatus",
      "cloudtrail:ListTags",
      "ec2:DescribeVpcAttribute",
      "ecr:DescribeRepositories",
      "ecr:GetLifecyclePolicy",
      "ecr:GetRepositoryPolicy",
      "ecr:ListTagsForResource",
      "ecs:DescribeClusters",
      "ecs:DescribeServices",
      "ecs:DescribeTaskDefinition",
      "ecs:ListTagsForResource",
      "logs:DescribeLogGroups",
      "logs:ListTagsForResource",
      "rds:DescribeDBSubnetGroups",
      "rds:ListTagsForResource",
    ]
    resources = [
      "arn:${local.partition}:access-analyzer:${local.region}:${local.account_id}:analyzer/${var.name_prefix}-*",
      "arn:${local.partition}:cloudtrail:${local.region}:${local.account_id}:trail/${var.name_prefix}-*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:vpc/*",
      "arn:${local.partition}:ecr:${local.region}:${local.account_id}:repository/${var.name_prefix}-*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:cluster/${var.name_prefix}-*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:service/${var.name_prefix}-*/*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:task-definition/${var.name_prefix}-*:*",
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*",
      "arn:${local.partition}:rds:${local.region}:${local.account_id}:subgrp:${var.name_prefix}-*",
    ]
  }

  statement {
    sid    = "ReadUnrestrictableAwsDescribeApis"
    effect = "Allow"
    actions = [
      "access-analyzer:ListAnalyzers",
      "cloudtrail:DescribeTrails",
      "ec2:DescribeAddresses",
      "ec2:DescribeAvailabilityZones",
      "ec2:DescribeFlowLogs",
      "ec2:DescribeInternetGateways",
      "ec2:DescribeNatGateways",
      "ec2:DescribeNetworkInterfaces",
      "ec2:DescribePrefixLists",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroupRules",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeTags",
      "ec2:DescribeVpcEndpoints",
      "ec2:DescribeVpcs",
      "ec2:GetEbsEncryptionByDefault",
      "iam:GetAccountPasswordPolicy",
      "s3:GetAccountPublicAccessBlock",
      "sts:GetCallerIdentity",
    ]
    resources = ["*"]
  }
}

module "github_oidc_role" {
  source = "../github-oidc-role"

  create_oidc_provider       = var.create_oidc_provider
  existing_oidc_provider_arn = var.existing_oidc_provider_arn
  github_org                 = var.github_org
  github_org_id              = var.github_org_id
  github_repo                = var.github_repo
  github_repo_id             = var.github_repo_id
  allowed_branches           = var.oidc_allowed_branches
  allowed_environments       = var.oidc_allowed_environments
  allow_pull_requests        = var.oidc_allow_pull_requests
  role_name                  = var.oidc_role_name
  inline_policy_json         = data.aws_iam_policy_document.ci_plan_readonly.json
  tags                       = var.tags
}
