data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  trail_name = "${var.name_prefix}-trail"
  trail_arn  = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:trail/${local.trail_name}"
}

resource "aws_s3_account_public_access_block" "this" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_ebs_encryption_by_default" "this" {
  enabled = true
}

resource "aws_iam_account_password_policy" "this" {
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90
  password_reuse_prevention      = 24
  hard_expiry                    = false
}

resource "aws_accessanalyzer_analyzer" "this" {
  analyzer_name = "${var.name_prefix}-external-access"
  type          = var.access_analyzer_type

  tags = var.tags
}

module "baseline_kms_key" {
  count = var.enable_kms_cmk ? 1 : 0

  source = "../guarded-kms-key"

  alias_name  = "${var.name_prefix}-security-baseline"
  description = "Security baseline KMS CMK for ${var.name_prefix} (CloudTrail, S3, EBS, CloudWatch Logs)."

  service_principals = [
    {
      service = "cloudtrail.amazonaws.com"
      actions = [
        "kms:GenerateDataKey*",
        "kms:DescribeKey",
      ]
      source_arns = [local.trail_arn]
    },
    {
      service = "logs.${data.aws_region.current.name}.amazonaws.com"
      actions = [
        "kms:Encrypt*",
        "kms:Decrypt*",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:Describe*",
      ]
      source_arns = []
    },
  ]

  tags = var.tags
}

resource "aws_ebs_default_kms_key" "this" {
  count = var.enable_kms_cmk ? 1 : 0

  key_arn = module.baseline_kms_key[0].key_arn

  depends_on = [aws_ebs_encryption_by_default.this]
}

data "aws_iam_policy_document" "cloudtrail_bucket_policy" {
  count = var.enable_cloudtrail ? 1 : 0

  statement {
    sid       = "AWSCloudTrailAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.cloudtrail_bucket_name}"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "AWSCloudTrailWrite"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.cloudtrail_bucket_name}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }
}

module "cloudtrail_bucket" {
  count = var.enable_cloudtrail ? 1 : 0

  source = "../guarded-s3-bucket"

  bucket_name            = var.cloudtrail_bucket_name
  kms_key_arn            = var.enable_kms_cmk ? module.baseline_kms_key[0].key_arn : ""
  enable_versioning      = true
  force_destroy          = false
  logging_target_bucket  = var.logging_target_bucket
  logging_target_prefix  = var.logging_target_prefix
  additional_policy_json = data.aws_iam_policy_document.cloudtrail_bucket_policy[0].json
  tags                   = var.tags
}

resource "aws_cloudwatch_log_group" "cloudtrail" {
  #checkov:skip=CKV_AWS_158:KMS CMK encryption is gated behind enable_kms_cmk ($1/mo) per ADR-0007 $0 idle cost guardrail.
  count = var.enable_cloudtrail && var.enable_cloudtrail_cloudwatch_logs ? 1 : 0

  name              = "/aws/cloudtrail/${var.name_prefix}"
  retention_in_days = 365
  kms_key_id        = var.enable_kms_cmk ? module.baseline_kms_key[0].key_arn : null

  tags = var.tags
}

data "aws_iam_policy_document" "cloudtrail_cw_assume" {
  count = var.enable_cloudtrail && var.enable_cloudtrail_cloudwatch_logs ? 1 : 0

  statement {
    sid     = "AllowCloudTrailAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "cloudtrail_cloudwatch" {
  count = var.enable_cloudtrail && var.enable_cloudtrail_cloudwatch_logs ? 1 : 0

  name               = "${var.name_prefix}-cloudtrail-cw"
  assume_role_policy = data.aws_iam_policy_document.cloudtrail_cw_assume[0].json

  tags = var.tags
}

data "aws_iam_policy_document" "cloudtrail_cw_delivery" {
  count = var.enable_cloudtrail && var.enable_cloudtrail_cloudwatch_logs ? 1 : 0

  statement {
    sid    = "AllowCloudTrailWriteLogGroup"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]

    resources = ["${aws_cloudwatch_log_group.cloudtrail[0].arn}:*"]
  }
}

resource "aws_iam_role_policy" "cloudtrail_cloudwatch" {
  count = var.enable_cloudtrail && var.enable_cloudtrail_cloudwatch_logs ? 1 : 0

  name   = "${var.name_prefix}-cloudtrail-cw-delivery"
  role   = aws_iam_role.cloudtrail_cloudwatch[0].id
  policy = data.aws_iam_policy_document.cloudtrail_cw_delivery[0].json
}

resource "aws_cloudtrail" "this" {
  #checkov:skip=CKV_AWS_35:Dedicated CloudTrail KMS CMK is opt-in via enable_kms_cmk ($1/mo) per ADR-0007; S3 bucket always enforces SSE-KMS (aws/s3) at rest.
  #checkov:skip=CKV_AWS_252:SNS topic notifications on CloudTrail delivery are intentionally omitted per ADR-0007 cost and noise guardrails.
  #checkov:skip=CKV2_AWS_10:CloudWatch Logs streaming is opt-in via enable_cloudtrail_cloudwatch_logs per ADR-0007 $0 idle cost guardrail.
  count = var.enable_cloudtrail ? 1 : 0

  name                          = local.trail_name
  s3_bucket_name                = module.cloudtrail_bucket[0].bucket_id
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  is_organization_trail         = var.is_organization_trail
  kms_key_id                    = var.enable_kms_cmk ? module.baseline_kms_key[0].key_arn : null
  cloud_watch_logs_group_arn    = var.enable_cloudtrail_cloudwatch_logs ? "${aws_cloudwatch_log_group.cloudtrail[0].arn}:*" : null
  cloud_watch_logs_role_arn     = var.enable_cloudtrail_cloudwatch_logs ? aws_iam_role.cloudtrail_cloudwatch[0].arn : null

  tags = var.tags

  depends_on = [module.cloudtrail_bucket]
}

resource "aws_guardduty_detector" "this" {
  #checkov:skip=CKV2_AWS_3:GuardDuty detector is a per-account opt-in toggle (enable_guardduty = false by default per ADR-0007 $0 idle cost guardrail) rather than an always-on org-wide configuration.
  count = var.enable_guardduty ? 1 : 0

  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"

  tags = var.tags
}

resource "aws_securityhub_account" "this" {
  count = var.enable_security_hub ? 1 : 0

  enable_default_standards = false
}

resource "aws_securityhub_standards_subscription" "cis" {
  count = var.enable_security_hub ? 1 : 0

  standards_arn = "arn:${data.aws_partition.current.partition}:securityhub:${data.aws_region.current.name}::standards/cis-aws-foundations-benchmark/v/3.0.0"

  depends_on = [aws_securityhub_account.this]
}

resource "aws_securityhub_standards_subscription" "fsbp" {
  count = var.enable_security_hub ? 1 : 0

  standards_arn = "arn:${data.aws_partition.current.partition}:securityhub:${data.aws_region.current.name}::standards/aws-foundational-security-best-practices/v/1.0.0"

  depends_on = [aws_securityhub_account.this]
}

data "aws_iam_policy_document" "config_assume" {
  count = var.enable_aws_config ? 1 : 0

  statement {
    sid     = "AllowAwsConfigAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "config" {
  count = var.enable_aws_config ? 1 : 0

  name               = "${var.name_prefix}-aws-config"
  assume_role_policy = data.aws_iam_policy_document.config_assume[0].json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "config" {
  count = var.enable_aws_config ? 1 : 0

  role       = aws_iam_role.config[0].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWS_ConfigRole"
}

data "aws_iam_policy_document" "config_s3_delivery" {
  count = var.enable_aws_config ? 1 : 0

  statement {
    sid       = "AllowConfigBucketAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.cloudtrail_bucket_name}"]
  }

  statement {
    sid       = "AllowConfigBucketPutObject"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.cloudtrail_bucket_name}/config/AWSLogs/${data.aws_caller_identity.current.account_id}/Config/*"]

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }
}

resource "aws_iam_role_policy" "config_s3_delivery" {
  count = var.enable_aws_config ? 1 : 0

  name   = "${var.name_prefix}-aws-config-s3-delivery"
  role   = aws_iam_role.config[0].id
  policy = data.aws_iam_policy_document.config_s3_delivery[0].json
}

resource "aws_config_configuration_recorder" "this" {
  count = var.enable_aws_config ? 1 : 0

  name     = "${var.name_prefix}-recorder"
  role_arn = aws_iam_role.config[0].arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_config_delivery_channel" "this" {
  count = var.enable_aws_config ? 1 : 0

  name           = "${var.name_prefix}-delivery"
  s3_bucket_name = module.cloudtrail_bucket[0].bucket_id
  s3_key_prefix  = "config"

  depends_on = [
    aws_config_configuration_recorder.this,
    aws_iam_role_policy.config_s3_delivery,
  ]
}

resource "aws_config_configuration_recorder_status" "this" {
  count = var.enable_aws_config ? 1 : 0

  name       = aws_config_configuration_recorder.this[0].name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.this]
}
