data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  secretsmanager_arns = [
    for arn in var.secret_arns : arn if can(regex("^arn:aws(-[a-z]+)?:secretsmanager:", arn))
  ]
  ssm_parameter_arns = [
    for arn in var.secret_arns : arn if can(regex("^arn:aws(-[a-z]+)?:ssm:", arn))
  ]

  tmp_mount_points = var.enable_tmp_volume ? [
    {
      sourceVolume  = "tmp"
      containerPath = "/tmp"
      readOnly      = false
    }
  ] : []

  primary_container = {
    name                   = var.container_name
    image                  = var.container_image
    essential              = true
    user                   = var.container_user
    readonlyRootFilesystem = true
    privileged             = false
    linuxParameters = {
      initProcessEnabled = true
      capabilities = {
        add  = []
        drop = ["ALL"]
      }
    }
    portMappings = [
      {
        containerPort = var.container_port
        hostPort      = var.container_port
        protocol      = "tcp"
      }
    ]
    environment = [
      for k in sort(keys(var.container_environment)) : {
        name  = k
        value = var.container_environment[k]
      }
    ]
    secrets = [
      for k in sort(keys(var.container_secrets)) : {
        name      = k
        valueFrom = var.container_secrets[k]
      }
    ]
    mountPoints = local.tmp_mount_points
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.this.name
        "awslogs-region"        = data.aws_region.current.name
        "awslogs-stream-prefix" = var.container_name
      }
    }
  }

  sidecar_container_defs = [
    for s in var.sidecar_containers : merge(
      {
        name                   = s.name
        image                  = s.image
        essential              = s.essential
        user                   = s.user
        readonlyRootFilesystem = true
        privileged             = false
        linuxParameters = {
          initProcessEnabled = true
          capabilities = {
            add  = []
            drop = ["ALL"]
          }
        }
        portMappings = s.port == null ? [] : [
          {
            containerPort = s.port
            hostPort      = s.port
            protocol      = "tcp"
          }
        ]
        environment = [
          for k in sort(keys(s.environment)) : {
            name  = k
            value = s.environment[k]
          }
        ]
        mountPoints = local.tmp_mount_points
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            "awslogs-group"         = aws_cloudwatch_log_group.this.name
            "awslogs-region"        = data.aws_region.current.name
            "awslogs-stream-prefix" = s.name
          }
        }
      },
      length(s.command) > 0 ? { command = s.command } : {}
    )
  ]
}

resource "aws_cloudwatch_log_group" "this" {
  #checkov:skip=CKV_AWS_158:ADR-0009 uses AWS-managed log encryption by default ($0/mo) and supports opt-in KMS CMK via log_group_kms_key_arn.
  name              = "/ecs/${var.name_prefix}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.log_group_kms_key_arn != "" ? var.log_group_kms_key_arn : null

  tags = merge(var.tags, {
    Name = "/ecs/${var.name_prefix}"
  })
}

resource "aws_ecs_cluster" "this" {
  #checkov:skip=CKV_AWS_65:ADR-0009 toggles Container Insights off by default for $0/mo idle cost; opt-in via enable_container_insights = true.
  name = "${var.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = var.enable_container_insights ? "enabled" : "disabled"
  }

  dynamic "configuration" {
    for_each = var.enable_execute_command && var.log_group_kms_key_arn != "" ? [1] : []

    content {
      execute_command_configuration {
        kms_key_id = var.log_group_kms_key_arn
        logging    = "OVERRIDE"

        log_configuration {
          cloud_watch_encryption_enabled = true
          cloud_watch_log_group_name     = aws_cloudwatch_log_group.this.name
        }
      }
    }
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-cluster"
  })
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = ["FARGATE", "FARGATE_SPOT"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

data "aws_iam_policy_document" "ecs_tasks_assume_role" {
  statement {
    sid     = "AllowEcsTasksAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:ecs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name                 = "${var.name_prefix}-ecs-exec-role"
  assume_role_policy   = data.aws_iam_policy_document.ecs_tasks_assume_role.json
  permissions_boundary = var.permissions_boundary_arn

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-ecs-exec-role"
  })
}

data "aws_iam_policy_document" "execution" {
  statement {
    sid    = "AllowScopedCloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${aws_cloudwatch_log_group.this.arn}:*"]
  }

  dynamic "statement" {
    for_each = length(var.ecr_repository_arns) > 0 ? [1] : []

    content {
      sid       = "AllowEcrAuthorizationToken"
      effect    = "Allow"
      actions   = ["ecr:GetAuthorizationToken"]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = length(var.ecr_repository_arns) > 0 ? [1] : []

    content {
      sid    = "AllowScopedEcrPull"
      effect = "Allow"
      actions = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
      ]
      resources = var.ecr_repository_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.secretsmanager_arns) > 0 ? [1] : []

    content {
      sid       = "AllowScopedSecretsManagerRead"
      effect    = "Allow"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = local.secretsmanager_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.ssm_parameter_arns) > 0 ? [1] : []

    content {
      sid       = "AllowScopedSsmParametersRead"
      effect    = "Allow"
      actions   = ["ssm:GetParameters"]
      resources = local.ssm_parameter_arns
    }
  }
}

resource "aws_iam_role_policy" "execution" {
  name   = "${var.name_prefix}-ecs-exec-policy"
  role   = aws_iam_role.execution.id
  policy = data.aws_iam_policy_document.execution.json
}

resource "aws_iam_role" "task" {
  name                 = "${var.name_prefix}-ecs-task-role"
  assume_role_policy   = data.aws_iam_policy_document.ecs_tasks_assume_role.json
  permissions_boundary = var.permissions_boundary_arn

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-ecs-task-role"
  })
}

resource "aws_iam_role_policy" "task_inline" {
  count = length(var.task_role_inline_policy_json) > 0 ? 1 : 0

  name   = "${var.name_prefix}-ecs-task-inline"
  role   = aws_iam_role.task.id
  policy = var.task_role_inline_policy_json
}

resource "aws_ecs_task_definition" "this" {
  family                   = "${var.name_prefix}-task"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = tostring(var.cpu)
  memory                   = tostring(var.memory)
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn
  container_definitions    = jsonencode(concat([local.primary_container], local.sidecar_container_defs))

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = var.cpu_architecture
  }

  dynamic "volume" {
    for_each = var.enable_tmp_volume ? [1] : []

    content {
      name = "tmp"
    }
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-task"
  })
}

resource "aws_ecs_service" "this" {
  name                   = "${var.name_prefix}-service"
  cluster                = aws_ecs_cluster.this.id
  task_definition        = aws_ecs_task_definition.this.arn
  desired_count          = var.desired_count
  launch_type            = "FARGATE"
  platform_version       = "LATEST"
  enable_execute_command = var.enable_execute_command

  deployment_controller {
    type = var.deployment_controller_type
  }

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = var.security_group_ids
    assign_public_ip = false
  }

  dynamic "load_balancer" {
    for_each = var.load_balancers

    content {
      target_group_arn = load_balancer.value.target_group_arn
      container_name   = load_balancer.value.container_name
      container_port   = load_balancer.value.container_port
    }
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-service"
  })
}
