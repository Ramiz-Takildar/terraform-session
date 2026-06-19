terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

locals {
  env_config = {
    default = {
      bucket_prefix     = "dev-terraform-lab"
      enable_versioning = false
    }
    dev = {
      bucket_prefix     = "dev-terraform-lab"
      enable_versioning = false
    }
    staging = {
      bucket_prefix     = "staging-terraform-lab"
      enable_versioning = true
    }
    prod = {
      bucket_prefix     = "prod-terraform-lab"
      enable_versioning = true
    }
  }

  current_env = lookup(local.env_config, terraform.workspace, local.env_config["default"])
}

resource "aws_s3_bucket" "demo" {
  bucket_prefix = local.current_env.bucket_prefix

  tags = merge(var.tags, {
    Environment = terraform.workspace
  })
}

resource "aws_s3_bucket_versioning" "demo" {
  bucket = aws_s3_bucket.demo.id

  versioning_configuration {
    status = local.current_env.enable_versioning ? "Enabled" : "Disabled"
  }
}
