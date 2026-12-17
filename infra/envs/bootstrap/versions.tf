terraform {
  required_version = "~> 1.10"

  # Step 2 (after initial bucket creation): uncomment the backend block below
  # and run `terraform init -backend-config=backend.tfbackend -migrate-state`.
  #
  # backend "s3" {
  #   key          = "bootstrap/terraform.tfstate"
  #   encrypt      = true
  #   use_lockfile = true
  # }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "platform-guardrails-aws"
      Environment = "bootstrap"
      ManagedBy   = "terraform"
      Owner       = var.owner
    }
  }
}
