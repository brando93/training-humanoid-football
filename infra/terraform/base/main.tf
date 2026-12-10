# Base stack: GitHub Actions identity in AWS (OIDC).
# VPC, data buckets, launch template, etc. live in the other files of this stack.
# Fixed cost of this file: $0 (IAM and OIDC are free).

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  backend "s3" {
    bucket       = "humanoid-tfstate-611606529792"
    key          = "base/terraform.tfstate"
    region       = "us-east-1"
    profile      = "humanoid"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region              = var.region
  profile             = "humanoid"
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project   = "humanoid"
      ManagedBy = "terraform"
      Stack     = "base"
    }
  }
}
