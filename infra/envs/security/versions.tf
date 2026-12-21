terraform {
  required_version = "~> 1.10"

  backend "s3" {
    key          = "security/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  assume_role {
    role_arn     = "arn:aws:iam::${var.security_account_id}:role/OrganizationAccountAccessRole"
    session_name = "terraform-security-baseline"
  }

  default_tags {
    tags = {
      Project     = "platform-guardrails-aws"
      Environment = "security"
      ManagedBy   = "terraform"
      Owner       = var.owner
    }
  }
}
