mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn                         = "arn:aws:s3:::acme-guarded-dev-bucket"
      id                          = "acme-guarded-dev-bucket"
      bucket_domain_name          = "acme-guarded-dev-bucket.s3.amazonaws.com"
      bucket_regional_domain_name = "acme-guarded-dev-bucket.s3.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  bucket_name = "acme-guarded-dev-bucket"
}

run "secure_defaults" {
  command = apply

  assert {
    condition     = aws_s3_bucket.this.force_destroy == false
    error_message = "Expected force_destroy to default to false."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "Expected BucketOwnerEnforced ownership controls."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_acls == true && aws_s3_bucket_public_access_block.this.block_public_policy == true && aws_s3_bucket_public_access_block.this.ignore_public_acls == true && aws_s3_bucket_public_access_block.this.restrict_public_buckets == true
    error_message = "Expected all four public access block flags to be hardcoded true."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Expected bucket versioning to be Enabled by default."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "Expected default SSE algorithm to be aws:kms."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == true
    error_message = "Expected S3 Bucket Keys to be enabled."
  }

  assert {
    condition     = aws_s3_bucket_lifecycle_configuration.this.rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7
    error_message = "Expected incomplete multipart uploads to abort after 7 days by default."
  }

  assert {
    condition     = aws_s3_bucket_lifecycle_configuration.this.rule[0].noncurrent_version_expiration[0].noncurrent_days == 90
    error_message = "Expected noncurrent versions to expire after 90 days by default."
  }

  assert {
    condition     = length(aws_s3_bucket_logging.this) == 0
    error_message = "Expected server access logging to be disabled when logging_target_bucket is empty."
  }

  assert {
    condition     = output.bucket_id == "acme-guarded-dev-bucket" && output.bucket_arn == "arn:aws:s3:::acme-guarded-dev-bucket"
    error_message = "Expected bucket_id and bucket_arn outputs to match the bucket."
  }
}

run "custom_kms_logging_and_overrides" {
  command = apply

  variables {
    enable_versioning                      = false
    force_destroy                          = true
    kms_key_arn                            = "arn:aws:kms:us-east-1:000000000000:key/00000000-0000-0000-0000-000000000000"
    abort_incomplete_multipart_upload_days = 14
    noncurrent_version_expiration_days     = 0
    logging_target_bucket                  = "acme-central-access-logs"
    logging_target_prefix                  = "s3/acme-guarded-dev-bucket/"
    additional_policy_json                 = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Suspended"
    error_message = "Expected versioning status Suspended when enable_versioning is false."
  }

  assert {
    condition     = aws_s3_bucket.this.force_destroy == true
    error_message = "Expected force_destroy override to apply."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == "arn:aws:kms:us-east-1:000000000000:key/00000000-0000-0000-0000-000000000000"
    error_message = "Expected custom kms_key_arn to be wired into encryption configuration."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this.rule[0].noncurrent_version_expiration) == 0
    error_message = "Expected noncurrent_version_expiration block to be omitted when days == 0."
  }

  assert {
    condition     = length(aws_s3_bucket_logging.this) == 1 && aws_s3_bucket_logging.this[0].target_bucket == "acme-central-access-logs"
    error_message = "Expected server access logging resource when logging_target_bucket is provided."
  }
}

run "rejects_uppercase_bucket_name" {
  command = plan

  variables {
    bucket_name = "Acme-Invalid-Bucket"
  }

  expect_failures = [
    var.bucket_name,
  ]
}

run "rejects_consecutive_dots_bucket_name" {
  command = plan

  variables {
    bucket_name = "acme..invalid-bucket"
  }

  expect_failures = [
    var.bucket_name,
  ]
}

run "rejects_ip_address_bucket_name" {
  command = plan

  variables {
    bucket_name = "192.168.5.4"
  }

  expect_failures = [
    var.bucket_name,
  ]
}

run "rejects_invalid_kms_key_arn" {
  command = plan

  variables {
    kms_key_arn = "not-a-kms-arn"
  }

  expect_failures = [
    var.kms_key_arn,
  ]
}

run "rejects_multipart_days_zero" {
  command = plan

  variables {
    abort_incomplete_multipart_upload_days = 0
  }

  expect_failures = [
    var.abort_incomplete_multipart_upload_days,
  ]
}

run "rejects_multipart_days_over_365" {
  command = plan

  variables {
    abort_incomplete_multipart_upload_days = 366
  }

  expect_failures = [
    var.abort_incomplete_multipart_upload_days,
  ]
}

run "rejects_negative_noncurrent_days" {
  command = plan

  variables {
    noncurrent_version_expiration_days = -1
  }

  expect_failures = [
    var.noncurrent_version_expiration_days,
  ]
}

run "rejects_circular_self_logging" {
  command = plan

  variables {
    logging_target_bucket = "acme-guarded-dev-bucket"
  }

  expect_failures = [
    var.logging_target_bucket,
  ]
}

run "rejects_invalid_additional_policy_json" {
  command = plan

  variables {
    additional_policy_json = "{not-valid-json"
  }

  expect_failures = [
    var.additional_policy_json,
  ]
}
