terraform {
  required_version = ">= 1.5"

  backend "s3" {
    bucket         = "my-terraform-state-bucket"
    key            = "sessions/05-state/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks"
  }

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

resource "aws_s3_bucket" "state_example" {
  bucket_prefix = "state-demo-"

  tags = var.tags
}
