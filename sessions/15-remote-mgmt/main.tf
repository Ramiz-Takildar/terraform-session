resource "aws_s3_bucket" "remote_bucket" {
  bucket_prefix = "remote-mgmt-${var.environment}-"

  tags = {
    Environment = var.environment
  }
}

output "bucket_name" {
  description = "Name of the created S3 bucket"
  value       = aws_s3_bucket.remote_bucket.id
}