terraform {
  required_version = "~> 1.10"

  backend "s3" {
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
  region              = var.aws_region
  allowed_account_ids = var.target_account_id != "" ? [var.target_account_id] : null

  assume_role {
    role_arn     = var.assume_role_arn != "" ? var.assume_role_arn : null
    session_name = var.assume_role_arn != "" ? "terraform-preview-pr-${var.pr_number}" : null
  }

  default_tags {
    tags = {
      Project     = "platform-guardrails-aws"
      Environment = "preview"
      ManagedBy   = "terraform"
      Owner       = var.owner
      PreviewPR   = "pr-${var.pr_number}"
      Ephemeral   = "true"
    }
  }
}
