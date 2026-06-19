output "bucket_id" {
  description = "The ID of the S3 bucket"
  value       = aws_s3_bucket.demo.id
}

output "bucket_arn" {
  description = "The ARN of the S3 bucket"
  value       = aws_s3_bucket.demo.arn
}

output "bucket_region" {
  description = "The region the bucket was created in"
  value       = aws_s3_bucket.demo.region
}

output "versioning_status" {
  description = "Current versioning status of the bucket"
  value       = aws_s3_bucket_versioning.demo.versioning_configuration[0].status
}

output "all_bucket_info" {
  description = "Combined bucket information map"
  value = {
    id     = aws_s3_bucket.demo.id
    arn    = aws_s3_bucket.demo.arn
    region = aws_s3_bucket.demo.region
  }
}
