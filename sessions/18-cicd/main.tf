resource "aws_s3_bucket" "this" {
  bucket_prefix = var.bucket_prefix

  tags = {
    ManagedBy   = "Terraform"
    Environment = "demo"
  }
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}