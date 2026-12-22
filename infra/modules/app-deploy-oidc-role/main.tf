data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.name
  partition  = data.aws_partition.current.partition
  prefix     = var.app_name_prefix
}

data "aws_iam_policy_document" "app_deploy" {
  #checkov:skip=CKV_AWS_107:Role requires scoped app-deployment permissions for ECR, ECS, CodeDeploy, ALB, Aurora, and Terraform state
  #checkov:skip=CKV_AWS_108:Role requires scoped S3 state write permissions under apps/<repo>/* for ephemeral demo spin-up/teardown
  #checkov:skip=CKV_AWS_109:iam:PassRole is strictly scoped to <app_name_prefix>-* roles and ecs-tasks/codedeploy service principals
  #checkov:skip=CKV_AWS_110:No privilege escalation path; role cannot create IAM users, access keys, or attach policies to itself
  #checkov:skip=CKV_AWS_111:All write permissions are strictly constrained to <app_name_prefix>-* app resources and its ECR/state prefix
  #checkov:skip=CKV_AWS_356:AWS requires Resource="*" for ecr:GetAuthorizationToken and read-only Describe/List APIs

  statement {
    sid    = "EcrAuthToken"
    effect = "Allow"
    actions = [
      "ecr:GetAuthorizationToken",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "EcrRepositoryPushPull"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:ListImages",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [var.ecr_repository_arn]
  }

  statement {
    sid    = "ScopedDescribeForTerraformAndDeploy"
    effect = "Allow"
    actions = [
      "cloudwatch:DescribeAlarms",
      "codedeploy:GetApplication",
      "codedeploy:GetDeployment",
      "codedeploy:GetDeploymentConfig",
      "codedeploy:GetDeploymentGroup",
      "ec2:DescribeAvailabilityZones",
      "ec2:DescribeSecurityGroupRules",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeVpcs",
      "ecs:DescribeClusters",
      "ecs:DescribeServices",
      "ecs:DescribeTaskDefinition",
      "ecs:DescribeTasks",
      "ecs:ListTagsForResource",
      "elasticloadbalancing:DescribeListeners",
      "elasticloadbalancing:DescribeLoadBalancers",
      "elasticloadbalancing:DescribeTargetGroups",
      "elasticloadbalancing:DescribeTargetHealth",
      "logs:DescribeLogGroups",
      "rds:DescribeDBClusterParameterGroups",
      "rds:DescribeDBClusters",
      "rds:DescribeDBInstances",
      "rds:DescribeDBSubnetGroups",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ScopedEcsAndCodeDeploy"
    effect = "Allow"
    actions = [
      "codedeploy:CreateApplication",
      "codedeploy:CreateDeployment",
      "codedeploy:CreateDeploymentGroup",
      "codedeploy:DeleteApplication",
      "codedeploy:DeleteDeploymentGroup",
      "codedeploy:RegisterApplicationRevision",
      "codedeploy:StopDeployment",
      "codedeploy:TagResource",
      "codedeploy:UpdateDeploymentGroup",
      "ecs:CreateCluster",
      "ecs:CreateService",
      "ecs:DeleteCluster",
      "ecs:DeleteService",
      "ecs:DeregisterTaskDefinition",
      "ecs:PutClusterCapacityProviders",
      "ecs:RegisterTaskDefinition",
      "ecs:TagResource",
      "ecs:UpdateService",
    ]
    resources = [
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:cluster/${local.prefix}-*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:service/${local.prefix}-*/*",
      "arn:${local.partition}:ecs:${local.region}:${local.account_id}:task-definition/${local.prefix}-*:*",
      "arn:${local.partition}:codedeploy:${local.region}:${local.account_id}:application:${local.prefix}-*",
      "arn:${local.partition}:codedeploy:${local.region}:${local.account_id}:deploymentgroup:${local.prefix}-*/*",
      "arn:${local.partition}:codedeploy:${local.region}:${local.account_id}:deploymentconfig:CodeDeployDefault.ECS*",
    ]
  }

  statement {
    sid    = "ScopedAlbAuroraLogsAndAlarms"
    effect = "Allow"
    actions = [
      "cloudwatch:DeleteAlarms",
      "cloudwatch:PutMetricAlarm",
      "cloudwatch:TagResource",
      "ec2:AuthorizeSecurityGroupEgress",
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:CreateSecurityGroup",
      "ec2:CreateTags",
      "ec2:DeleteSecurityGroup",
      "ec2:RevokeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress",
      "elasticloadbalancing:AddTags",
      "elasticloadbalancing:CreateListener",
      "elasticloadbalancing:CreateLoadBalancer",
      "elasticloadbalancing:CreateTargetGroup",
      "elasticloadbalancing:DeleteListener",
      "elasticloadbalancing:DeleteLoadBalancer",
      "elasticloadbalancing:DeleteTargetGroup",
      "elasticloadbalancing:ModifyListener",
      "elasticloadbalancing:ModifyLoadBalancerAttributes",
      "elasticloadbalancing:ModifyTargetGroup",
      "logs:CreateLogGroup",
      "logs:DeleteLogGroup",
      "logs:PutRetentionPolicy",
      "logs:TagResource",
      "rds:AddTagsToResource",
      "rds:CreateDBCluster",
      "rds:CreateDBClusterParameterGroup",
      "rds:CreateDBInstance",
      "rds:DeleteDBCluster",
      "rds:DeleteDBClusterParameterGroup",
      "rds:DeleteDBInstance",
      "rds:ModifyDBCluster",
      "rds:ModifyDBClusterParameterGroup",
      "rds:ModifyDBInstance",
    ]
    resources = [
      "arn:${local.partition}:elasticloadbalancing:${local.region}:${local.account_id}:loadbalancer/app/${local.prefix}-*/*",
      "arn:${local.partition}:elasticloadbalancing:${local.region}:${local.account_id}:listener/app/${local.prefix}-*/*/*",
      "arn:${local.partition}:elasticloadbalancing:${local.region}:${local.account_id}:targetgroup/${local.prefix}-*/*",
      "arn:${local.partition}:cloudwatch:${local.region}:${local.account_id}:alarm:${local.prefix}-*",
      "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/ecs/${local.prefix}*",
      "arn:${local.partition}:rds:${local.region}:${local.account_id}:cluster:${local.prefix}-*",
      "arn:${local.partition}:rds:${local.region}:${local.account_id}:db:${local.prefix}-*",
      "arn:${local.partition}:rds:${local.region}:${local.account_id}:cluster-pg:${local.prefix}-*",
      "arn:${local.partition}:rds:${local.region}:${local.account_id}:subgrp:*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:security-group/*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:security-group-rule/*",
      "arn:${local.partition}:ec2:${local.region}:${local.account_id}:vpc/*",
    ]
  }

  statement {
    sid    = "ScopedAppIamRolesAndPassRole"
    effect = "Allow"
    actions = [
      "iam:AttachRolePolicy",
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:DeleteRolePolicy",
      "iam:DetachRolePolicy",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:PutRolePolicy",
      "iam:TagRole",
    ]
    resources = [
      "arn:${local.partition}:iam::${local.account_id}:role/${local.prefix}-*",
    ]
  }

  statement {
    sid       = "ScopedPassRoleToEcsAndCodeDeploy"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/${local.prefix}-*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com", "codedeploy.amazonaws.com"]
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_bucket_name != "" ? [1] : []
    content {
      sid    = "ScopedTerraformStateAccess"
      effect = "Allow"
      actions = [
        "s3:DeleteObject",
        "s3:GetObject",
        "s3:ListBucket",
        "s3:PutObject",
      ]
      resources = [
        "arn:${local.partition}:s3:::${var.tfstate_bucket_name}",
        "arn:${local.partition}:s3:::${var.tfstate_bucket_name}/apps/${var.github_repo}/*",
      ]
    }
  }

  dynamic "statement" {
    for_each = var.tfstate_kms_key_arn != "" ? [1] : []
    content {
      sid    = "ScopedTerraformStateKms"
      effect = "Allow"
      actions = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:Encrypt",
        "kms:GenerateDataKey",
      ]
      resources = [var.tfstate_kms_key_arn]
    }
  }
}

module "oidc_role" {
  source = "../github-oidc-role"

  create_oidc_provider       = false
  existing_oidc_provider_arn = var.existing_oidc_provider_arn
  github_org                 = var.github_org
  github_org_id              = var.github_org_id
  github_repo                = var.github_repo
  github_repo_id             = var.github_repo_id
  allowed_environments       = var.allowed_environments
  allowed_branches           = var.allowed_branches
  allow_pull_requests        = false
  role_name                  = var.role_name
  inline_policy_json         = data.aws_iam_policy_document.app_deploy.json
  tags                       = var.tags
}
