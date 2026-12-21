mock_provider "aws" {
  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:000000000000:security-group/sg-0123456789abcdef0"
    }
  }
}

variables {
  name        = "acme-app-sg"
  description = "Guarded security group for unit testing."
  vpc_id      = "vpc-0123456789abcdef0"
}

run "private_sg_to_sg_and_prefix_list_egress" {
  command = apply

  variables {
    ingress_rules = {
      postgres_from_app = {
        description                  = "Allow PostgreSQL from private application security group."
        ip_protocol                  = "tcp"
        from_port                    = 5432
        to_port                      = 5432
        referenced_security_group_id = "sg-11111111111111111"
      }
      otel_from_vpc = {
        description = "Allow OpenTelemetry gRPC and HTTP from internal VPC CIDR."
        ip_protocol = "tcp"
        from_port   = 4317
        to_port     = 4318
        cidr_ipv4   = "10.10.0.0/16"
      }
    }
    egress_rules = {
      https_to_s3_gateway = {
        description    = "Allow HTTPS egress to S3 Gateway VPC Endpoint prefix list."
        ip_protocol    = "tcp"
        from_port      = 443
        to_port        = 443
        prefix_list_id = "pl-63a5400a"
      }
    }
  }

  assert {
    condition     = aws_security_group.this.revoke_rules_on_delete == true
    error_message = "Expected revoke_rules_on_delete to be true."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 2 && length(aws_vpc_security_group_egress_rule.this) == 1
    error_message = "Expected 2 standalone ingress rules and 1 explicit egress rule."
  }

  assert {
    condition     = output.security_group_id == "sg-0123456789abcdef0" && output.security_group_name == "acme-app-sg"
    error_message = "Expected security_group_id and security_group_name outputs to match."
  }
}

run "explicit_public_web_ingress_opt_in" {
  command = apply

  variables {
    allow_public_web_ingress = true
    ingress_rules = {
      https_ipv4 = {
        description = "Allow HTTPS from internet to public ALB."
        ip_protocol = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_ipv4   = "0.0.0.0/0"
      }
      http_redirect_ipv6 = {
        description = "Allow HTTP for HTTPS redirect from IPv6 internet."
        ip_protocol = "tcp"
        from_port   = 80
        to_port     = 80
        cidr_ipv6   = "::/0"
      }
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 2 && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "Expected public web TCP 80/443 ingress when explicitly opted in and zero implicit egress."
  }
}

run "rejects_public_https_by_default" {
  command = plan

  variables {
    allow_public_web_ingress = false
    ingress_rules = {
      https_public = {
        description = "Should fail when allow_public_web_ingress is false."
        ip_protocol = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_ipv4   = "0.0.0.0/0"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_public_ssh_even_with_web_opt_in" {
  command = plan

  variables {
    allow_public_web_ingress = true
    ingress_rules = {
      ssh_public = {
        description = "Public SSH must always be rejected."
        ip_protocol = "tcp"
        from_port   = 22
        to_port     = 22
        cidr_ipv4   = "0.0.0.0/0"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_public_rdp_ipv6" {
  command = plan

  variables {
    allow_public_web_ingress = true
    ingress_rules = {
      rdp_public = {
        description = "Public RDP IPv6 must always be rejected."
        ip_protocol = "tcp"
        from_port   = 3389
        to_port     = 3389
        cidr_ipv6   = "::/0"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_public_postgres_5432" {
  command = plan

  variables {
    ingress_rules = {
      pg_public = {
        description = "Public PostgreSQL must always be rejected."
        ip_protocol = "tcp"
        from_port   = 5432
        to_port     = 5432
        cidr_ipv4   = "0.0.0.0/0"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_public_redis_6379_range_overlap" {
  command = plan

  variables {
    allow_public_web_ingress = true
    ingress_rules = {
      wide_range = {
        description = "Wide public range overlapping Redis 6379 must be rejected."
        ip_protocol = "tcp"
        from_port   = 6000
        to_port     = 6500
        cidr_ipv4   = "0.0.0.0/0"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_public_all_protocols" {
  command = plan

  variables {
    allow_public_web_ingress = true
    ingress_rules = {
      all_public = {
        description = "All-protocol public ingress must always be rejected."
        ip_protocol = "-1"
        cidr_ipv4   = "0.0.0.0/0"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_rule_with_multiple_sources" {
  command = plan

  variables {
    ingress_rules = {
      ambiguous_source = {
        description                  = "Must reject rule specifying both CIDR and SG source."
        ip_protocol                  = "tcp"
        from_port                    = 8080
        to_port                      = 8080
        cidr_ipv4                    = "10.10.0.0/16"
        referenced_security_group_id = "sg-11111111111111111"
      }
    }
  }

  expect_failures = [
    var.ingress_rules,
  ]
}

run "rejects_empty_egress_description" {
  command = plan

  variables {
    egress_rules = {
      missing_desc = {
        description = "   "
        ip_protocol = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_ipv4   = "10.10.0.0/16"
      }
    }
  }

  expect_failures = [
    var.egress_rules,
  ]
}
