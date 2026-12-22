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

  mock_resource "aws_vpc" {
    defaults = {
      id  = "vpc-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:000000000000:vpc/vpc-0123456789abcdef0"
    }
  }

  mock_resource "aws_subnet" {
    defaults = {
      id = "subnet-0123456789abcdef0"
    }
  }

  mock_resource "aws_internet_gateway" {
    defaults = {
      id = "igw-0123456789abcdef0"
    }
  }

  mock_resource "aws_route_table" {
    defaults = {
      id = "rtb-0123456789abcdef0"
    }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = {
      name = "platform-dev-db-subnets"
    }
  }

  mock_resource "aws_vpc_endpoint" {
    defaults = {
      id = "vpce-0123456789abcdef0"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:000000000000:security-group/sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-east-1:000000000000:repository/platform-dev-app"
      repository_url = "000000000000.dkr.ecr.us-east-1.amazonaws.com/platform-dev-app"
      registry_id    = "000000000000"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:000000000000:log-group:/ecs/platform-dev"
    }
  }

  mock_resource "aws_ecs_cluster" {
    defaults = {
      id  = "arn:aws:ecs:us-east-1:000000000000:cluster/platform-dev-cluster"
      arn = "arn:aws:ecs:us-east-1:000000000000:cluster/platform-dev-cluster"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      id  = "platform-dev-role"
      arn = "arn:aws:iam::000000000000:role/platform-dev-role"
    }
  }

  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      id  = "arn:aws:iam::000000000000:oidc-provider/token.actions.githubusercontent.com"
      arn = "arn:aws:iam::000000000000:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  mock_resource "aws_ecs_task_definition" {
    defaults = {
      arn = "arn:aws:ecs:us-east-1:000000000000:task-definition/platform-dev-task:1"
    }
  }

  mock_resource "aws_ecs_service" {
    defaults = {
      id = "arn:aws:ecs:us-east-1:000000000000:service/platform-dev-cluster/platform-dev-service"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = {
      id                          = "acme-dev-bucket"
      arn                         = "arn:aws:s3:::acme-dev-bucket"
      bucket_regional_domain_name = "acme-dev-bucket.s3.us-east-1.amazonaws.com"
    }
  }

  mock_resource "aws_cloudtrail" {
    defaults = {
      arn = "arn:aws:cloudtrail:us-east-1:000000000000:trail/platform-dev-trail"
    }
  }

  mock_resource "aws_accessanalyzer_analyzer" {
    defaults = {
      arn = "arn:aws:access-analyzer:us-east-1:000000000000:analyzer/platform-dev-analyzer"
    }
  }
}

variables {
  environment               = "dev"
  name_prefix               = "platform-dev"
  vpc_cidr                  = "10.10.0.0/16"
  availability_zones        = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs       = ["10.10.0.0/24", "10.10.1.0/24"]
  private_app_subnet_cidrs  = ["10.10.10.0/24", "10.10.11.0/24"]
  private_data_subnet_cidrs = ["10.10.20.0/24", "10.10.21.0/24"]
  cloudtrail_bucket_name    = "acme-dev-cloudtrail-logs"
  access_logs_bucket_name   = "acme-dev-access-logs"
  github_org                = "acme"
  github_org_id             = "12345"
  github_repo               = "platform-guardrails-aws"
  github_repo_id            = "67890"
  oidc_role_name            = "github-actions-dev-plan"
  oidc_allowed_environments = ["dev"]
  oidc_allowed_branches     = ["main"]
  oidc_allow_pull_requests  = true
  tfstate_bucket_name       = "acme-tfstate-bucket"
  tfstate_key               = "dev/terraform.tfstate"
  tfstate_kms_key_arn       = "arn:aws:kms:us-east-1:000000000000:key/1234abcd-12ab-34cd-56ef-1234567890ab"
}

run "dev_zero_cost_defaults_with_cloudtrail_and_access_logs" {
  command = apply

  assert {
    condition     = length(aws_s3_bucket.access_logs) == 1 && output.environment == "dev" && output.vpc_cidr_block == "10.10.0.0/16"
    error_message = "Expected SSE-S3 access_logs bucket, dev environment output, and 10.10.0.0/16 VPC CIDR."
  }

  assert {
    condition     = output.ecs_cluster_name == "platform-dev-cluster" && output.ecs_service_name == "platform-dev-service" && output.app_security_group_id == "sg-0123456789abcdef0"
    error_message = "Expected wired ECS cluster, service, and private application security group outputs."
  }

  assert {
    condition = tolist(output.github_oidc_effective_subs) == tolist([
      "repo:acme@12345/platform-guardrails-aws@67890:ref:refs/heads/main",
      "repo:acme@12345/platform-guardrails-aws@67890:environment:dev",
      "repo:acme@12345/platform-guardrails-aws@67890:pull_request",
    ])
    error_message = "Expected immutable OIDC claims for main, environment:dev, and pull_request."
  }
}

run "prod_strict_environment_only_oidc_and_optional_access_logs" {
  command = apply

  variables {
    environment               = "prod"
    name_prefix               = "platform-prod"
    vpc_cidr                  = "10.30.0.0/16"
    public_subnet_cidrs       = ["10.30.0.0/24", "10.30.1.0/24"]
    private_app_subnet_cidrs  = ["10.30.10.0/24", "10.30.11.0/24"]
    private_data_subnet_cidrs = ["10.30.20.0/24", "10.30.21.0/24"]
    cloudtrail_bucket_name    = "acme-prod-cloudtrail-logs"
    access_logs_bucket_name   = ""
    oidc_role_name            = "github-actions-prod-plan"
    oidc_allowed_environments = ["prod"]
    oidc_allowed_branches     = []
    oidc_allow_pull_requests  = false
    tfstate_key               = "prod/terraform.tfstate"
  }

  assert {
    condition     = length(aws_s3_bucket.access_logs) == 0 && output.vpc_cidr_block == "10.30.0.0/16"
    error_message = "Expected optional access_logs bucket to be omitted when access_logs_bucket_name is empty."
  }

  assert {
    condition     = tolist(output.github_oidc_effective_subs) == tolist(["repo:acme@12345/platform-guardrails-aws@67890:environment:prod"])
    error_message = "Expected prod OIDC role to permit environment:prod exclusively."
  }
}

run "rejects_bootstrap_state_key" {
  command = plan

  variables {
    tfstate_key = "bootstrap/terraform.tfstate"
  }

  expect_failures = [
    var.tfstate_key,
  ]
}

run "rejects_org_state_key" {
  command = plan

  variables {
    tfstate_key = "org/terraform.tfstate"
  }

  expect_failures = [
    var.tfstate_key,
  ]
}

run "rejects_security_state_key" {
  command = plan

  variables {
    tfstate_key = "security/terraform.tfstate"
  }

  expect_failures = [
    var.tfstate_key,
  ]
}

run "rejects_invalid_state_kms_key_arn" {
  command = plan

  variables {
    tfstate_kms_key_arn = "not-a-kms-arn"
  }

  expect_failures = [
    var.tfstate_kms_key_arn,
  ]
}
