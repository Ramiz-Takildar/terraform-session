terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Demonstrate a remote backend configuration
  backend "s3" {
    bucket         = "my-terraform-state-bucket"
    key            = "remote-mgmt/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}