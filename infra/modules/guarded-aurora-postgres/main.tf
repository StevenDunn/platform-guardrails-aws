locals {
  kms_key_id = var.kms_key_arn != "" ? var.kms_key_arn : null
}

resource "aws_rds_cluster_parameter_group" "this" {
  name        = "${var.cluster_identifier}-pg16"
  family      = "aurora-postgresql16"
  description = "Guarded Aurora PostgreSQL 16 parameter group enforcing TLS (rds.force_ssl = 1)."

  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }

  tags = var.tags
}

resource "aws_rds_cluster" "this" {
  #checkov:skip=CKV2_AWS_27:Cluster exports postgresql CloudWatch logs; per-statement query logging is omitted to avoid logging sensitive parameters
  #checkov:skip=CKV2_AWS_8:AWS Backup vault/plan is managed centrally at the organization layer when enabled

  cluster_identifier                  = var.cluster_identifier
  engine                              = "aurora-postgresql"
  engine_mode                         = "provisioned"
  engine_version                      = var.engine_version
  database_name                       = var.database_name
  master_username                     = var.master_username
  manage_master_user_password         = true
  master_user_secret_kms_key_id       = local.kms_key_id
  db_subnet_group_name                = var.db_subnet_group_name
  vpc_security_group_ids              = var.vpc_security_group_ids
  db_cluster_parameter_group_name     = aws_rds_cluster_parameter_group.this.name
  storage_encrypted                   = true
  kms_key_id                          = local.kms_key_id
  iam_database_authentication_enabled = true
  copy_tags_to_snapshot               = true
  backup_retention_period             = var.backup_retention_period
  deletion_protection                 = var.deletion_protection
  skip_final_snapshot                 = var.skip_final_snapshot
  final_snapshot_identifier           = var.skip_final_snapshot ? null : "${var.cluster_identifier}-final"
  enabled_cloudwatch_logs_exports     = ["postgresql"]

  serverlessv2_scaling_configuration {
    min_capacity             = var.min_capacity
    max_capacity             = var.max_capacity
    seconds_until_auto_pause = var.min_capacity == 0 ? var.seconds_until_auto_pause : null
  }

  tags = var.tags
}

resource "aws_rds_cluster_instance" "writer" {
  #checkov:skip=CKV_AWS_118:Enhanced Monitoring (60s IAM role) is disabled by default for $0/mo idle cost
  #checkov:skip=CKV_AWS_353:Performance Insights is disabled by default for $0/mo idle cost and opt-in via performance_insights_enabled

  identifier                   = "${var.cluster_identifier}-writer"
  cluster_identifier           = aws_rds_cluster.this.id
  instance_class               = "db.serverless"
  engine                       = aws_rds_cluster.this.engine
  engine_version               = aws_rds_cluster.this.engine_version
  publicly_accessible          = false
  auto_minor_version_upgrade   = true
  performance_insights_enabled = var.performance_insights_enabled
  copy_tags_to_snapshot        = true

  tags = var.tags
}
