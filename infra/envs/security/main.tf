# Dedicated S3 server access logging destination bucket.
# AWS S3 Server Access Logging requires SSE-S3 (AES256) on target buckets; SSE-KMS is unsupported by S3 log delivery.
resource "aws_s3_bucket" "central_access_logs" {
  #checkov:skip=CKV_AWS_18:This bucket is the S3 server access log destination itself (avoids circular logging).
  #checkov:skip=CKV_AWS_144:Single-region baseline log bucket does not require cross-region replication per ADR-0003/ADR-0007.
  #checkov:skip=CKV_AWS_145:AWS S3 Server Access Logging destination buckets require SSE-S3 (AES256); SSE-KMS is unsupported by logging.s3.amazonaws.com.
  #checkov:skip=CKV2_AWS_62:Baseline access-log destination bucket does not require SNS/SQS/Lambda event notifications per ADR-0003.
  bucket        = var.access_logs_bucket_name
  force_destroy = false

  tags = var.tags
}

resource "aws_s3_bucket_ownership_controls" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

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

  depends_on = [aws_s3_bucket_versioning.central_access_logs]
}

data "aws_iam_policy_document" "central_access_logs" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.central_access_logs.arn,
      "${aws_s3_bucket.central_access_logs.arn}/*",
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

    resources = ["${aws_s3_bucket.central_access_logs.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.security_account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id
  policy = data.aws_iam_policy_document.central_access_logs.json

  depends_on = [aws_s3_bucket_public_access_block.central_access_logs]
}

module "security_baseline" {
  source = "../../modules/aws-security-baseline"

  name_prefix                       = var.name_prefix
  enable_cloudtrail                 = true
  cloudtrail_bucket_name            = var.cloudtrail_bucket_name
  is_organization_trail             = false
  logging_target_bucket             = aws_s3_bucket.central_access_logs.id
  logging_target_prefix             = "cloudtrail-bucket-access-logs/"
  access_analyzer_type              = "ACCOUNT"
  enable_kms_cmk                    = var.enable_kms_cmk
  enable_guardduty                  = var.enable_guardduty
  enable_security_hub               = var.enable_security_hub
  enable_aws_config                 = var.enable_aws_config
  enable_cloudtrail_cloudwatch_logs = var.enable_cloudtrail_cloudwatch_logs
  tags                              = var.tags

  depends_on = [aws_s3_bucket_policy.central_access_logs]
}
