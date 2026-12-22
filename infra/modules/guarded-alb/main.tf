resource "aws_lb" "this" {
  #checkov:skip=CKV_AWS_150:Deletion protection defaults to true and is configurable for ephemeral demo teardown
  #checkov:skip=CKV_AWS_91:Access logging is wired conditionally via access_logs_bucket_name to keep ephemeral demos zero-overhead
  #checkov:skip=CKV2_AWS_20:HTTP-to-HTTPS redirect is enforced whenever certificate_arn is provided; ephemeral demos without ACM certs use HTTP
  #checkov:skip=CKV2_AWS_28:WAFv2 is omitted by default to preserve the $1.00/mo idle cost guardrail

  name                       = var.name
  internal                   = var.internal
  load_balancer_type         = "application"
  security_groups            = var.security_group_ids
  subnets                    = var.subnet_ids
  drop_invalid_header_fields = true
  enable_deletion_protection = var.enable_deletion_protection

  dynamic "access_logs" {
    for_each = var.access_logs_bucket_name != "" ? [1] : []
    content {
      bucket  = var.access_logs_bucket_name
      prefix  = "alb/${var.name}"
      enabled = true
    }
  }

  tags = var.tags
}

resource "aws_lb_target_group" "blue" {
  #checkov:skip=CKV_AWS_378:TLS terminates at the ALB; internal VPC ALB-to-Fargate target group traffic is restricted by SG-to-SG rules

  name                 = "${var.name}-blue"
  port                 = var.target_port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    enabled             = true
    path                = var.health_check_path
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(var.tags, { TrafficSlot = "blue" })
}

resource "aws_lb_target_group" "green" {
  #checkov:skip=CKV_AWS_378:TLS terminates at the ALB; internal VPC ALB-to-Fargate target group traffic is restricted by SG-to-SG rules

  name                 = "${var.name}-green"
  port                 = var.target_port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    enabled             = true
    path                = var.health_check_path
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(var.tags, { TrafficSlot = "green" })
}

resource "aws_lb_listener" "http" {
  #checkov:skip=CKV_AWS_2:Port 80 redirects to HTTPS when certificate_arn is set; HTTP forwarding is used only for ephemeral demos without ACM certs
  #checkov:skip=CKV_AWS_103:TLS 1.3 policy is enforced on the HTTPS listener when certificate_arn is supplied

  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = var.certificate_arn != "" ? [1] : []
    content {
      type = "redirect"
      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = var.certificate_arn == "" ? [1] : []
    content {
      type = "forward"
      forward {
        target_group {
          arn    = aws_lb_target_group.blue.arn
          weight = 100
        }
        target_group {
          arn    = aws_lb_target_group.green.arn
          weight = 0
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [default_action]
  }

  tags = var.tags
}

resource "aws_lb_listener" "https" {
  count = var.certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type = "forward"
    forward {
      target_group {
        arn    = aws_lb_target_group.blue.arn
        weight = 100
      }
      target_group {
        arn    = aws_lb_target_group.green.arn
        weight = 0
      }
    }
  }

  lifecycle {
    ignore_changes = [default_action]
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "target_5xx" {
  alarm_name          = "${var.name}-target-5xx-high"
  alarm_description   = "Triggers CodeDeploy canary auto-rollback when ALB target 5xx errors breach threshold."
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = var.alarm_5xx_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.this.arn_suffix
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "target_p99_latency" {
  alarm_name          = "${var.name}-target-p99-latency-high"
  alarm_description   = "Triggers CodeDeploy canary auto-rollback when ALB p99 TargetResponseTime breaches threshold."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "TargetResponseTime"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  extended_statistic  = "p99"
  threshold           = var.alarm_p99_latency_seconds
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.this.arn_suffix
  }

  tags = var.tags
}
