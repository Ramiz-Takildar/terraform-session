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

module "s3_bucket" {
  source = "./modules/s3-bucket"

  bucket_prefix     = var.bucket_prefix
  enable_versioning = var.enable_versioning
  tags              = var.tags
}
