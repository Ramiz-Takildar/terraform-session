provider "aws" {
  region = "us-east-1"
}

resource "aws_s3_bucket" "imported" {
  bucket = var.bucket_name

  tags = {
    ManagedBy = "Terraform"
    Session   = "14-import"
  }
}

resource "aws_s3_bucket_versioning" "imported" {
  bucket = aws_s3_bucket.imported.id

  versioning_configuration {
    status = "Enabled"
  }
}