mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "000000000000"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      name = "us-east-1"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = {
      id                          = "acme-security-cloudtrail-logs"
      arn                         = "arn:aws:s3:::acme-security-cloudtrail-logs"
      bucket_domain_name          = "acme-security-cloudtrail-logs.s3.amazonaws.com"
      bucket_regional_domain_name = "acme-security-cloudtrail-logs.s3.us-east-1.amazonaws.com"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      id     = "00000000-0000-0000-0000-000000000000"
      key_id = "00000000-0000-0000-0000-000000000000"
      arn    = "arn:aws:kms:us-east-1:000000000000:key/00000000-0000-0000-0000-000000000000"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:000000000000:alias/acme-sec-security-baseline"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:000000000000:log-group:/aws/cloudtrail/acme-sec"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      id   = "acme-sec-role"
      name = "acme-sec-role"
      arn  = "arn:aws:iam::000000000000:role/acme-sec-role"
    }
  }

  mock_resource "aws_cloudtrail" {
    defaults = {
      arn = "arn:aws:cloudtrail:us-east-1:000000000000:trail/acme-sec-trail"
    }
  }

  mock_resource "aws_accessanalyzer_analyzer" {
    defaults = {
      arn = "arn:aws:access-analyzer:us-east-1:000000000000:analyzer/acme-sec-external-access"
    }
  }

  mock_resource "aws_guardduty_detector" {
    defaults = {
      id = "gd-mock12345"
    }
  }

  mock_resource "aws_securityhub_account" {
    defaults = {
      arn = "arn:aws:securityhub:us-east-1:000000000000:hub/default"
    }
  }
}

variables {
  name_prefix            = "acme-sec"
  cloudtrail_bucket_name = "acme-security-cloudtrail-logs"
}

run "zero_cost_defaults" {
  command = apply

  assert {
    condition     = aws_s3_account_public_access_block.this.block_public_acls == true && aws_s3_account_public_access_block.this.block_public_policy == true && aws_s3_account_public_access_block.this.ignore_public_acls == true && aws_s3_account_public_access_block.this.restrict_public_buckets == true
    error_message = "Expected all four account-level S3 Public Access Block flags to be true."
  }

  assert {
    condition     = aws_ebs_encryption_by_default.this.enabled == true
    error_message = "Expected account-level EBS default encryption to be enabled."
  }

  assert {
    condition     = aws_iam_account_password_policy.this.minimum_password_length == 14 && aws_iam_account_password_policy.this.max_password_age == 90 && aws_iam_account_password_policy.this.password_reuse_prevention == 24
    error_message = "Expected CIS-compliant IAM account password policy."
  }

  assert {
    condition     = aws_accessanalyzer_analyzer.this.type == "ACCOUNT" && aws_cloudtrail.this[0].is_multi_region_trail == true && aws_cloudtrail.this[0].enable_log_file_validation == true
    error_message = "Expected IAM Access Analyzer and multi-region validated CloudTrail to be enabled by default."
  }

  assert {
    condition     = length(module.baseline_kms_key) == 0 && length(aws_ebs_default_kms_key.this) == 0 && length(aws_guardduty_detector.this) == 0 && length(aws_securityhub_account.this) == 0 && length(aws_config_configuration_recorder.this) == 0 && length(aws_cloudwatch_log_group.cloudtrail) == 0
    error_message = "Expected all five paid service toggles to default to false for $0.00/mo idle cost."
  }

  assert {
    condition     = output.kms_key_arn == "" && output.guardduty_detector_id == "" && output.security_hub_arn == ""
    error_message = "Expected paid optional outputs to be empty when disabled."
  }
}

run "all_paid_toggles_enabled" {
  command = apply

  variables {
    enable_kms_cmk                    = true
    enable_guardduty                  = true
    enable_security_hub               = true
    enable_aws_config                 = true
    enable_cloudtrail_cloudwatch_logs = true
  }

  assert {
    condition     = length(module.baseline_kms_key) == 1 && length(aws_ebs_default_kms_key.this) == 1 && aws_cloudtrail.this[0].kms_key_id == output.kms_key_arn
    error_message = "Expected KMS CMK to be created and wired into EBS default key and CloudTrail."
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.cloudtrail) == 1 && aws_cloudwatch_log_group.cloudtrail[0].retention_in_days == 365
    error_message = "Expected CloudTrail CloudWatch Log Group with 365-day retention."
  }

  assert {
    condition     = length(aws_guardduty_detector.this) == 1 && length(aws_securityhub_account.this) == 1 && length(aws_securityhub_standards_subscription.cis) == 1 && length(aws_securityhub_standards_subscription.fsbp) == 1
    error_message = "Expected GuardDuty and Security Hub (CIS v3.0 + FSBP) to be provisioned when enabled."
  }

  assert {
    condition     = length(aws_config_configuration_recorder.this) == 1 && length(aws_config_delivery_channel.this) == 1 && length(aws_config_configuration_recorder_status.this) == 1
    error_message = "Expected AWS Config recorder, delivery channel, and enabled status when enabled."
  }
}

run "cloudtrail_disabled_minimal_account_baseline" {
  command = apply

  variables {
    enable_cloudtrail      = false
    cloudtrail_bucket_name = ""
  }

  assert {
    condition     = length(aws_cloudtrail.this) == 0 && length(module.cloudtrail_bucket) == 0 && output.cloudtrail_arn == ""
    error_message = "Expected CloudTrail resources to be omitted when enable_cloudtrail is false."
  }

  assert {
    condition     = aws_s3_account_public_access_block.this.block_public_acls == true && aws_ebs_encryption_by_default.this.enabled == true
    error_message = "Expected always-on account guardrails to remain active even when CloudTrail is disabled."
  }
}

run "rejects_invalid_name_prefix" {
  command = plan

  variables {
    name_prefix = "Bad_Prefix"
  }

  expect_failures = [
    var.name_prefix,
  ]
}

run "rejects_missing_cloudtrail_bucket_when_enabled" {
  command = plan

  variables {
    enable_cloudtrail      = true
    cloudtrail_bucket_name = ""
  }

  expect_failures = [
    var.cloudtrail_bucket_name,
  ]
}

run "rejects_invalid_access_analyzer_type" {
  command = plan

  variables {
    access_analyzer_type = "GLOBAL"
  }

  expect_failures = [
    var.access_analyzer_type,
  ]
}

run "rejects_aws_config_without_cloudtrail" {
  command = plan

  variables {
    enable_cloudtrail      = false
    cloudtrail_bucket_name = ""
    enable_aws_config      = true
  }

  expect_failures = [
    var.enable_aws_config,
  ]
}
