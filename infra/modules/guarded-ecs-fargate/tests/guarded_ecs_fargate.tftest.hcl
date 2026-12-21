mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "000000000000"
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

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:000000000000:log-group:/ecs/acme-app"
    }
  }

  mock_resource "aws_ecs_cluster" {
    defaults = {
      id  = "arn:aws:ecs:us-east-1:000000000000:cluster/acme-app-cluster"
      arn = "arn:aws:ecs:us-east-1:000000000000:cluster/acme-app-cluster"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      id  = "acme-app-role"
      arn = "arn:aws:iam::000000000000:role/acme-app-role"
    }
  }

  mock_resource "aws_ecs_task_definition" {
    defaults = {
      arn = "arn:aws:ecs:us-east-1:000000000000:task-definition/acme-app-task:1"
    }
  }

  mock_resource "aws_ecs_service" {
    defaults = {
      id = "arn:aws:ecs:us-east-1:000000000000:service/acme-app-cluster/acme-app-service"
    }
  }
}

variables {
  name_prefix        = "acme-app"
  private_subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  container_image    = "000000000000.dkr.ecr.us-east-1.amazonaws.com/acme/api@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
}

run "zero_cost_hardened_defaults" {
  command = apply

  assert {
    condition     = aws_ecs_service.this.desired_count == 0 && aws_ecs_service.this.enable_execute_command == false && aws_ecs_service.this.platform_version == "LATEST"
    error_message = "Expected desired_count = 0 ($0/mo idle), enable_execute_command = false, and LATEST platform version."
  }

  assert {
    condition     = aws_ecs_service.this.network_configuration[0].assign_public_ip == false
    error_message = "Expected assign_public_ip to be hardcoded false."
  }

  assert {
    condition     = one([for s in aws_ecs_cluster.this.setting : s.value if s.name == "containerInsights"]) == "disabled"
    error_message = "Expected Container Insights disabled by default for $0/mo idle cost."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 365 && length(aws_iam_role_policy.task_inline) == 0
    error_message = "Expected 365-day log retention and zero default task-role permissions."
  }

  assert {
    condition = (
      jsondecode(aws_ecs_task_definition.this.container_definitions)[0].readonlyRootFilesystem == true &&
      jsondecode(aws_ecs_task_definition.this.container_definitions)[0].privileged == false &&
      jsondecode(aws_ecs_task_definition.this.container_definitions)[0].user == "65532:65532" &&
      tolist(jsondecode(aws_ecs_task_definition.this.container_definitions)[0].linuxParameters.capabilities.drop) == tolist(["ALL"])
    )
    error_message = "Expected hardened non-root, read-only root FS, non-privileged container with ALL capabilities dropped."
  }
}

run "production_codedeploy_sidecar_and_secrets" {
  command = apply

  variables {
    desired_count                = 2
    enable_container_insights    = true
    enable_execute_command       = true
    log_group_kms_key_arn        = "arn:aws:kms:us-east-1:000000000000:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    ecr_repository_arns          = ["arn:aws:ecr:us-east-1:000000000000:repository/acme/api"]
    secret_arns                  = ["arn:aws:secretsmanager:us-east-1:000000000000:secret:acme/db-AbCdEf", "arn:aws:ssm:us-east-1:000000000000:parameter/acme/config"]
    container_environment        = { LOG_LEVEL = "info" }
    container_secrets            = { DATABASE_URL = "arn:aws:secretsmanager:us-east-1:000000000000:secret:acme/db-AbCdEf" }
    deployment_controller_type   = "CODE_DEPLOY"
    task_role_inline_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    load_balancers = [
      {
        target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:000000000000:targetgroup/acme-blue/1234567890abcdef"
        container_name   = "app"
        container_port   = 8080
      },
    ]
    sidecar_containers = [
      {
        name        = "otel-collector"
        image       = "000000000000.dkr.ecr.us-east-1.amazonaws.com/acme/otel@sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"
        port        = 4317
        environment = { OTEL_ENV = "staging" }
        command     = ["--config=/etc/otel/config.yaml"]
      },
    ]
  }

  assert {
    condition     = aws_ecs_service.this.desired_count == 2 && aws_ecs_service.this.deployment_controller[0].type == "CODE_DEPLOY" && length(aws_ecs_service.this.load_balancer) == 1
    error_message = "Expected CODE_DEPLOY controller, desired_count = 2, and ALB target group attachment."
  }

  assert {
    condition     = one([for s in aws_ecs_cluster.this.setting : s.value if s.name == "containerInsights"]) == "enabled" && length(aws_iam_role_policy.task_inline) == 1
    error_message = "Expected Container Insights enabled and task inline policy attached."
  }

  assert {
    condition = (
      length(jsondecode(aws_ecs_task_definition.this.container_definitions)) == 2 &&
      jsondecode(aws_ecs_task_definition.this.container_definitions)[1].name == "otel-collector" &&
      jsondecode(aws_ecs_task_definition.this.container_definitions)[1].readonlyRootFilesystem == true &&
      jsondecode(aws_ecs_task_definition.this.container_definitions)[1].privileged == false
    )
    error_message = "Expected hardened sidecar container definition inheriting read-only root FS and non-privileged execution."
  }
}

run "rejects_root_container_user" {
  command = plan

  variables {
    container_user = "root"
  }

  expect_failures = [
    var.container_user,
  ]
}

run "rejects_uid_zero_container_user" {
  command = plan

  variables {
    container_user = "0:0"
  }

  expect_failures = [
    var.container_user,
  ]
}

run "rejects_plaintext_secret_env_var" {
  command = plan

  variables {
    container_environment = {
      DB_PASSWORD = "never-commit-plaintext"
    }
  }

  expect_failures = [
    var.container_environment,
  ]
}

run "rejects_root_sidecar_user" {
  command = plan

  variables {
    sidecar_containers = [
      {
        name  = "sidecar"
        image = "000000000000.dkr.ecr.us-east-1.amazonaws.com/acme/sidecar:v1"
        user  = "0"
      },
    ]
  }

  expect_failures = [
    var.sidecar_containers,
  ]
}

run "rejects_single_private_subnet" {
  command = plan

  variables {
    private_subnet_ids = ["subnet-0123456789abcdef0"]
  }

  expect_failures = [
    var.private_subnet_ids,
  ]
}

run "rejects_invalid_fargate_cpu" {
  command = plan

  variables {
    cpu = 300
  }

  expect_failures = [
    var.cpu,
  ]
}

run "rejects_invalid_deployment_controller" {
  command = plan

  variables {
    deployment_controller_type = "EXTERNAL"
  }

  expect_failures = [
    var.deployment_controller_type,
  ]
}

run "rejects_invalid_ecr_repository_arn" {
  command = plan

  variables {
    ecr_repository_arns = ["not-an-ecr-arn"]
  }

  expect_failures = [
    var.ecr_repository_arns,
  ]
}
