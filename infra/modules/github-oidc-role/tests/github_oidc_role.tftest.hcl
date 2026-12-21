mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::000000000000:oidc-provider/token.actions.githubusercontent.com"
      id  = "arn:aws:iam::000000000000:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  github_org  = "acme"
  github_repo = "demo-repo"
  role_name   = "github-actions-demo-dev"
}

run "classic_default_subs" {
  command = apply

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 1
    error_message = "Expected OIDC provider to be created when create_oidc_provider defaults to true."
  }

  assert {
    condition     = aws_iam_role.this.max_session_duration == 3600
    error_message = "Expected default max_session_duration of 3600 seconds."
  }

  assert {
    condition     = tolist(output.allowed_subs) == tolist(["repo:acme/demo-repo:ref:refs/heads/main", "repo:acme/demo-repo:pull_request"])
    error_message = "Expected classic default subject claims when org/repo IDs are omitted."
  }

  assert {
    condition     = length(aws_iam_role_policy.inline) == 0
    error_message = "Expected no inline IAM policy by default."
  }
}

run "immutable_default_subs" {
  command = apply

  variables {
    github_org_id  = "12345"
    github_repo_id = "67890"
  }

  assert {
    condition     = tolist(output.allowed_subs) == tolist(["repo:acme@12345/demo-repo@67890:ref:refs/heads/main", "repo:acme@12345/demo-repo@67890:pull_request"])
    error_message = "Expected immutable subject claims when github_org_id and github_repo_id are provided."
  }
}

run "existing_oidc_provider_skips_creation" {
  command = apply

  variables {
    create_oidc_provider       = false
    existing_oidc_provider_arn = "arn:aws:iam::000000000000:oidc-provider/token.actions.githubusercontent.com"
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "Expected no new OIDC provider resource when create_oidc_provider is false."
  }

  assert {
    condition     = output.oidc_provider_arn == "arn:aws:iam::000000000000:oidc-provider/token.actions.githubusercontent.com"
    error_message = "Expected output oidc_provider_arn to reflect existing_oidc_provider_arn."
  }
}

run "custom_scoped_allowed_subs_and_policies" {
  command = apply

  variables {
    github_org_id      = "12345"
    github_repo_id     = "67890"
    allowed_subs       = ["repo:acme@12345/demo-repo@67890:ref:refs/heads/release/*"]
    policy_arns        = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    inline_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }

  assert {
    condition     = tolist(output.allowed_subs) == tolist(["repo:acme@12345/demo-repo@67890:ref:refs/heads/release/*"])
    error_message = "Expected narrow release prefix sub claim to be accepted."
  }

  assert {
    condition     = length(aws_iam_role_policy.inline) == 1
    error_message = "Expected inline IAM policy resource to be created when inline_policy_json is non-empty."
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.managed) == 1
    error_message = "Expected managed policy attachment for each policy_arns entry."
  }
}

run "rejects_missing_existing_provider_arn" {
  command = plan

  variables {
    create_oidc_provider       = false
    existing_oidc_provider_arn = ""
  }

  expect_failures = [
    var.existing_oidc_provider_arn,
  ]
}

run "rejects_max_session_duration_below_min" {
  command = plan

  variables {
    max_session_duration = 3599
  }

  expect_failures = [
    var.max_session_duration,
  ]
}

run "rejects_max_session_duration_above_max" {
  command = plan

  variables {
    max_session_duration = 43201
  }

  expect_failures = [
    var.max_session_duration,
  ]
}

run "rejects_unpaired_github_ids" {
  command = plan

  variables {
    github_org_id  = "12345"
    github_repo_id = ""
  }

  expect_failures = [
    var.github_repo_id,
  ]
}

run "rejects_non_numeric_github_org_id" {
  command = plan

  variables {
    github_org_id  = "not-a-number"
    github_repo_id = "67890"
  }

  expect_failures = [
    var.github_org_id,
  ]
}

run "rejects_wildcard_allowed_subs" {
  command = plan

  variables {
    github_org_id  = "12345"
    github_repo_id = "67890"
    allowed_subs   = ["repo:acme@12345/demo-repo@67890:*"]
  }

  expect_failures = [
    var.allowed_subs,
  ]
}

run "rejects_cross_repo_allowed_subs" {
  command = plan

  variables {
    github_org_id  = "12345"
    github_repo_id = "67890"
    allowed_subs   = ["repo:evil@999/other@888:ref:refs/heads/main"]
  }

  expect_failures = [
    var.allowed_subs,
  ]
}

run "rejects_empty_role_name" {
  command = plan

  variables {
    role_name = ""
  }

  expect_failures = [
    var.role_name,
  ]
}

run "structured_environment_claim_classic" {
  command = apply

  variables {
    allowed_environments = ["prod"]
  }

  assert {
    condition     = tolist(output.effective_subs) == tolist(["repo:acme/demo-repo:environment:prod"]) && tolist(output.allowed_subs) == tolist(output.effective_subs)
    error_message = "Expected classic environment OIDC subject claim and matching effective_subs output."
  }
}

run "structured_immutable_branches_environments_and_prs" {
  command = apply

  variables {
    github_org_id        = "12345"
    github_repo_id       = "67890"
    allowed_branches     = ["main"]
    allowed_environments = ["staging"]
    allow_pull_requests  = true
  }

  assert {
    condition = tolist(output.effective_subs) == tolist([
      "repo:acme@12345/demo-repo@67890:ref:refs/heads/main",
      "repo:acme@12345/demo-repo@67890:environment:staging",
      "repo:acme@12345/demo-repo@67890:pull_request",
    ])
    error_message = "Expected immutable OIDC subject claims for branch, environment, and pull_request."
  }
}

run "rejects_wildcard_allowed_environments" {
  command = plan

  variables {
    allowed_environments = ["prod*"]
  }

  expect_failures = [
    var.allowed_environments,
  ]
}

run "rejects_prefixed_allowed_environments" {
  command = plan

  variables {
    allowed_environments = ["environment:prod"]
  }

  expect_failures = [
    var.allowed_environments,
  ]
}

run "rejects_wildcard_allowed_branches" {
  command = plan

  variables {
    allowed_branches = ["release/*"]
  }

  expect_failures = [
    var.allowed_branches,
  ]
}
