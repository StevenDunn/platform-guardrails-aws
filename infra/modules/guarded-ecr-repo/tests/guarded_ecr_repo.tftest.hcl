mock_provider "aws" {
  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-east-1:000000000000:repository/acme/api"
      repository_url = "000000000000.dkr.ecr.us-east-1.amazonaws.com/acme/api"
      registry_id    = "000000000000"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  name = "acme/api"
}

run "zero_cost_immutable_defaults" {
  command = apply

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE"
    error_message = "Expected image_tag_mutability to be hardcoded IMMUTABLE."
  }

  assert {
    condition     = aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push == true
    error_message = "Expected scan_on_push to be hardcoded true."
  }

  assert {
    condition     = aws_ecr_repository.this.encryption_configuration[0].encryption_type == "AES256" && aws_ecr_repository.this.force_delete == false
    error_message = "Expected AES256 ($0/mo) encryption and force_delete = false by default."
  }

  assert {
    condition     = length(aws_ecr_repository_policy.this) == 0 && strcontains(aws_ecr_lifecycle_policy.this.policy, "imageCountMoreThan")
    error_message = "Expected no repository policy by default and a bounded lifecycle policy."
  }

  assert {
    condition     = output.repository_name == "acme/api" && output.registry_id == "000000000000"
    error_message = "Expected repository_name and registry_id outputs to match."
  }
}

run "kms_cmk_and_scoped_policies" {
  command = apply

  variables {
    kms_key_arn                = "arn:aws:kms:us-east-1:000000000000:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    untagged_image_expiry_days = 14
    max_image_count            = 50
    pull_principal_arns        = ["arn:aws:iam::000000000000:role/ecs-exec-role"]
    push_principal_arns        = ["arn:aws:iam::000000000000:role/github-ci-build"]
    pull_organization_id       = "o-1234567890"
    force_delete               = true
  }

  assert {
    condition     = aws_ecr_repository.this.encryption_configuration[0].encryption_type == "KMS" && aws_ecr_repository.this.encryption_configuration[0].kms_key == "arn:aws:kms:us-east-1:000000000000:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    error_message = "Expected KMS encryption when kms_key_arn is provided."
  }

  assert {
    condition     = length(aws_ecr_repository_policy.this) == 1 && aws_ecr_repository.this.force_delete == true
    error_message = "Expected scoped repository policy and opt-in force_delete = true."
  }
}

run "rejects_uppercase_repo_name" {
  command = plan

  variables {
    name = "Acme/API"
  }

  expect_failures = [
    var.name,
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

run "rejects_invalid_org_id" {
  command = plan

  variables {
    pull_organization_id = "org-invalid"
  }

  expect_failures = [
    var.pull_organization_id,
  ]
}

run "rejects_invalid_pull_principal_arn" {
  command = plan

  variables {
    pull_principal_arns = ["*"]
  }

  expect_failures = [
    var.pull_principal_arns,
  ]
}

run "rejects_zero_untagged_expiry" {
  command = plan

  variables {
    untagged_image_expiry_days = 0
  }

  expect_failures = [
    var.untagged_image_expiry_days,
  ]
}

run "rejects_excessive_max_image_count" {
  command = plan

  variables {
    max_image_count = 501
  }

  expect_failures = [
    var.max_image_count,
  ]
}
