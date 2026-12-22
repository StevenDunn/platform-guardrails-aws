data "aws_partition" "current" {}

locals {
  create_state_cmk      = var.enable_state_cmk && var.kms_key_arn == ""
  effective_kms_key_arn = var.kms_key_arn != "" ? var.kms_key_arn : (local.create_state_cmk ? module.tfstate_kms_key[0].key_arn : "")
  state_bucket_arn      = "arn:${data.aws_partition.current.partition}:s3:::${var.state_bucket_name}"
}

data "aws_iam_policy_document" "state_kms_cross_account" {
  #checkov:skip=CKV_AWS_109:KMS key policy statements require Resource '*' per AWS KMS syntax; scoped strictly to this CMK, S3 ViaService, and state bucket EncryptionContext.
  #checkov:skip=CKV_AWS_111:KMS key policy statements require Resource '*' per AWS KMS syntax; scoped via aws:PrincipalArn and S3 state bucket EncryptionContext.
  #checkov:skip=CKV_AWS_356:KMS key policy statements require Resource '*' per AWS KMS syntax; applies solely to this CMK.
  count = length(var.workload_state_principals) > 0 ? 1 : 0

  dynamic "statement" {
    for_each = var.workload_state_principals

    content {
      sid    = "AllowWorkloadStateKms${title(replace(statement.key, "-", ""))}"
      effect = "Allow"

      actions = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:GenerateDataKey*",
      ]

      resources = ["*"]

      principals {
        type        = "AWS"
        identifiers = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:root"]
      }

      condition {
        test     = "ArnEquals"
        variable = "aws:PrincipalArn"
        values   = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:role/${statement.value.oidc_role_name}"]
      }

      condition {
        test     = "StringEquals"
        variable = "kms:ViaService"
        values   = ["s3.${var.aws_region}.amazonaws.com"]
      }

      condition {
        test     = "StringEquals"
        variable = "kms:EncryptionContext:aws:s3:arn"
        values   = [local.state_bucket_arn]
      }
    }
  }
}

module "tfstate_kms_key" {
  count  = local.create_state_cmk ? 1 : 0
  source = "../../modules/guarded-kms-key"

  alias_name              = "platform-guardrails-tfstate"
  description             = "Shared customer-managed KMS key for encrypted cross-account Terraform state storage (ADR-0010)."
  deletion_window_in_days = 30
  additional_policy_json  = length(var.workload_state_principals) > 0 ? data.aws_iam_policy_document.state_kms_cross_account[0].json : ""
  tags                    = var.tags
}

data "aws_iam_policy_document" "state_bucket_cross_account" {
  count = length(var.workload_state_principals) > 0 ? 1 : 0

  dynamic "statement" {
    for_each = var.workload_state_principals

    content {
      sid       = "ListStateBucket${title(replace(statement.key, "-", ""))}"
      effect    = "Allow"
      actions   = ["s3:ListBucket"]
      resources = [local.state_bucket_arn]

      principals {
        type        = "AWS"
        identifiers = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:root"]
      }

      condition {
        test     = "ArnEquals"
        variable = "aws:PrincipalArn"
        values   = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:role/${statement.value.oidc_role_name}"]
      }

      condition {
        test     = "StringLike"
        variable = "s3:prefix"
        values   = [statement.value.state_key, "${statement.value.state_key}.tflock"]
      }
    }
  }

  dynamic "statement" {
    for_each = var.workload_state_principals

    content {
      sid     = "ReadStateAndLock${title(replace(statement.key, "-", ""))}"
      effect  = "Allow"
      actions = ["s3:GetObject"]
      resources = [
        "${local.state_bucket_arn}/${statement.value.state_key}",
        "${local.state_bucket_arn}/${statement.value.state_key}.tflock",
      ]

      principals {
        type        = "AWS"
        identifiers = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:root"]
      }

      condition {
        test     = "ArnEquals"
        variable = "aws:PrincipalArn"
        values   = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:role/${statement.value.oidc_role_name}"]
      }
    }
  }

  dynamic "statement" {
    for_each = var.workload_state_principals

    content {
      sid    = "ManageLockOrState${title(replace(statement.key, "-", ""))}"
      effect = "Allow"

      actions = [
        "s3:PutObject",
        "s3:DeleteObject",
      ]

      resources = statement.value.allow_state_write ? ["${local.state_bucket_arn}/${statement.value.state_key}", "${local.state_bucket_arn}/${statement.value.state_key}.tflock"] : ["${local.state_bucket_arn}/${statement.value.state_key}.tflock"]

      principals {
        type        = "AWS"
        identifiers = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:root"]
      }

      condition {
        test     = "ArnEquals"
        variable = "aws:PrincipalArn"
        values   = ["arn:${data.aws_partition.current.partition}:iam::${statement.value.account_id}:role/${statement.value.oidc_role_name}"]
      }
    }
  }
}

module "tfstate_bucket" {
  source = "../../modules/guarded-s3-bucket"

  bucket_name                            = var.state_bucket_name
  kms_key_arn                            = local.effective_kms_key_arn
  enable_versioning                      = true
  force_destroy                          = false
  abort_incomplete_multipart_upload_days = 7
  noncurrent_version_expiration_days     = var.noncurrent_version_expiration_days
  additional_policy_json                 = length(var.workload_state_principals) > 0 ? data.aws_iam_policy_document.state_bucket_cross_account[0].json : ""
  tags                                   = var.tags
}
