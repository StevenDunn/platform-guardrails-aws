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

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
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
      arn = "arn:aws:kms:us-east-1:000000000000:alias/platform-dev-key"
    }
  }
}

variables {
  alias_name  = "platform-dev-key"
  description = "Guarded KMS CMK for unit tests."
}

run "secure_defaults" {
  command = apply

  assert {
    condition     = aws_kms_key.this.enable_key_rotation == true
    error_message = "Expected automatic KMS key rotation to be hardcoded true."
  }

  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 30
    error_message = "Expected deletion_window_in_days to default to 30."
  }

  assert {
    condition     = aws_kms_alias.this.name == "alias/platform-dev-key"
    error_message = "Expected KMS alias to include leading alias/ prefix."
  }

  assert {
    condition     = output.key_arn == "arn:aws:kms:us-east-1:000000000000:key/00000000-0000-0000-0000-000000000000" && output.alias_name == "alias/platform-dev-key"
    error_message = "Expected key_arn and alias_name outputs to match."
  }
}

run "custom_admins_users_and_service_principals" {
  command = apply

  variables {
    deletion_window_in_days = 7
    key_admin_arns          = ["arn:aws:iam::000000000000:role/kms-admin"]
    key_user_arns           = ["arn:aws:iam::000000000000:role/app-worker"]
    service_principals = [
      {
        service     = "cloudtrail.amazonaws.com"
        actions     = ["kms:GenerateDataKey*", "kms:DescribeKey"]
        source_arns = ["arn:aws:cloudtrail:us-east-1:000000000000:trail/test-trail"]
      },
    ]
  }

  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 7 && aws_kms_key.this.enable_key_rotation == true
    error_message = "Expected custom deletion window and mandatory key rotation."
  }
}

run "rejects_aws_reserved_alias_prefix" {
  command = plan

  variables {
    alias_name = "aws/s3"
  }

  expect_failures = [
    var.alias_name,
  ]
}

run "rejects_empty_description" {
  command = plan

  variables {
    description = "   "
  }

  expect_failures = [
    var.description,
  ]
}

run "rejects_deletion_window_below_7" {
  command = plan

  variables {
    deletion_window_in_days = 6
  }

  expect_failures = [
    var.deletion_window_in_days,
  ]
}

run "rejects_deletion_window_above_30" {
  command = plan

  variables {
    deletion_window_in_days = 31
  }

  expect_failures = [
    var.deletion_window_in_days,
  ]
}

run "rejects_invalid_key_admin_arn" {
  command = plan

  variables {
    key_admin_arns = ["not-an-iam-arn"]
  }

  expect_failures = [
    var.key_admin_arns,
  ]
}

run "additional_policy_json_merges_cleanly" {
  command = apply

  variables {
    additional_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation == true && output.alias_name == "alias/platform-dev-key"
    error_message = "Expected additional_policy_json to merge cleanly while preserving mandatory key rotation."
  }
}
