mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      name = "us-east-1"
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

  mock_resource "aws_eip" {
    defaults = {
      id = "eipalloc-0123456789abcdef0"
    }
  }

  mock_resource "aws_nat_gateway" {
    defaults = {
      id = "nat-0123456789abcdef0"
    }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = {
      name = "acme-dev-db-subnets"
    }
  }

  mock_resource "aws_vpc_endpoint" {
    defaults = {
      id = "vpce-0123456789abcdef0"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0123456789abcdef0"
    }
  }
}

variables {
  name_prefix               = "acme-dev"
  vpc_cidr                  = "10.10.0.0/16"
  availability_zones        = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs       = ["10.10.0.0/24", "10.10.1.0/24"]
  private_app_subnet_cidrs  = ["10.10.10.0/24", "10.10.11.0/24"]
  private_data_subnet_cidrs = ["10.10.20.0/24", "10.10.21.0/24"]
}

run "zero_cost_defaults" {
  command = apply

  assert {
    condition     = aws_vpc.this.enable_dns_support == true && aws_vpc.this.enable_dns_hostnames == true
    error_message = "Expected VPC DNS support and hostnames to be enabled."
  }

  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.private_app) == 2 && length(aws_subnet.private_data) == 2
    error_message = "Expected 2 subnets in each of the 3 tiers."
  }

  assert {
    condition     = alltrue([for s in concat(aws_subnet.public, aws_subnet.private_app, aws_subnet.private_data) : s.map_public_ip_on_launch == false])
    error_message = "Expected map_public_ip_on_launch = false on all subnets."
  }

  assert {
    condition     = length(aws_db_subnet_group.this) == 1 && output.db_subnet_group_name == "acme-dev-db-subnets"
    error_message = "Expected free DB subnet group spanning private_data subnets by default."
  }

  assert {
    condition     = length(aws_vpc_endpoint.s3) == 1 && aws_vpc_endpoint.s3[0].vpc_endpoint_type == "Gateway" && length(aws_vpc_endpoint.dynamodb) == 1 && aws_vpc_endpoint.dynamodb[0].vpc_endpoint_type == "Gateway"
    error_message = "Expected free S3 and DynamoDB Gateway VPC Endpoints by default."
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 0 && length(aws_eip.nat) == 0 && length(aws_vpc_endpoint.interface) == 0 && length(aws_security_group.interface_endpoints) == 0 && length(aws_flow_log.this) == 0
    error_message = "Expected all paid networking resources to default off for $0.00/mo idle cost."
  }
}

run "paid_toggles_single_nat_interface_endpoints_and_s3_flow_logs" {
  command = apply

  variables {
    enable_nat_gateway        = true
    single_nat_gateway        = true
    interface_endpoints       = ["ecr.api", "logs"]
    enable_flow_logs          = true
    flow_log_destination_type = "s3"
    flow_log_destination_arn  = "arn:aws:s3:::acme-vpc-flow-logs"
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(aws_eip.nat) == 1 && length(aws_route_table.private_app) == 1 && length(aws_route.private_app_nat) == 1
    error_message = "Expected single cost-capped NAT Gateway and private_app route when single_nat_gateway is true."
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 2 && length(aws_security_group.interface_endpoints) == 1 && aws_vpc_security_group_ingress_rule.interface_endpoints_https[0].from_port == 443
    error_message = "Expected 2 Interface VPC Endpoints with VPC-CIDR HTTPS-443 security group."
  }

  assert {
    condition     = length(aws_flow_log.this) == 1 && aws_flow_log.this[0].log_destination_type == "s3"
    error_message = "Expected S3 VPC Flow Log to be provisioned when enabled."
  }
}

run "paid_toggles_ha_nat_per_az" {
  command = apply

  variables {
    enable_nat_gateway = true
    single_nat_gateway = false
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 2 && length(aws_eip.nat) == 2 && length(aws_route_table.private_app) == 2 && length(aws_route.private_app_nat) == 2
    error_message = "Expected one NAT Gateway and route table per AZ when single_nat_gateway is false."
  }
}

run "rejects_single_availability_zone" {
  command = plan

  variables {
    availability_zones        = ["us-east-1a"]
    public_subnet_cidrs       = ["10.10.0.0/24"]
    private_app_subnet_cidrs  = ["10.10.10.0/24"]
    private_data_subnet_cidrs = ["10.10.20.0/24"]
  }

  expect_failures = [
    var.availability_zones,
  ]
}

run "rejects_invalid_vpc_cidr" {
  command = plan

  variables {
    vpc_cidr = "not-a-cidr"
  }

  expect_failures = [
    var.vpc_cidr,
  ]
}

run "rejects_mismatched_subnet_cidr_count" {
  command = plan

  variables {
    private_data_subnet_cidrs = ["10.10.20.0/24"]
  }

  expect_failures = [
    var.private_data_subnet_cidrs,
  ]
}

run "rejects_flow_logs_without_destination_arn" {
  command = plan

  variables {
    enable_flow_logs         = true
    flow_log_destination_arn = ""
  }

  expect_failures = [
    var.flow_log_destination_arn,
  ]
}

run "rejects_cw_flow_logs_without_iam_role" {
  command = plan

  variables {
    enable_flow_logs          = true
    flow_log_destination_type = "cloud-watch-logs"
    flow_log_destination_arn  = "arn:aws:logs:us-east-1:000000000000:log-group:/aws/vpc/flow-logs"
    flow_log_iam_role_arn     = ""
  }

  expect_failures = [
    var.flow_log_iam_role_arn,
  ]
}
