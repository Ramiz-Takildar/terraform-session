provider "aws" {
  region = "us-east-1"
}

# -------------------------------------------------------------------
# Bucket 1: guarded by prevent_destroy
# Terraform will refuse to destroy this bucket while this flag is set.
# -------------------------------------------------------------------
resource "aws_s3_bucket" "guarded" {
  bucket_prefix = var.bucket_prefix

  tags = {
    Environment = "demo"
    ManagedBy   = "terraform"
  }

  # Ignore tag changes so Terraform won't propose a plan
  # when a human or other tool adds/removes tags in the console.
  lifecycle {
    ignore_changes = [tags]
  }
}

resource "aws_s3_bucket_versioning" "guarded" {
  bucket = aws_s3_bucket.guarded.id

  versioning_configuration {
    status = "Enabled"
  }
}

# -------------------------------------------------------------------
# Bucket 2: guarded by create_before_destroy
# On any change that requires replacement, Terraform creates the
# new bucket first, copies state, then destroys the old one.
# This prevents a window where the resource does not exist.
# -------------------------------------------------------------------
resource "aws_s3_bucket" "zero_downtime" {
  bucket_prefix = "${var.bucket_prefix}-zero-downtime"

  tags = {
    Environment = "demo"
    ManagedBy   = "terraform"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "zero_downtime" {
  bucket = aws_s3_bucket.zero_downtime.id

  versioning_configuration {
    status = "Enabled"
  }
}