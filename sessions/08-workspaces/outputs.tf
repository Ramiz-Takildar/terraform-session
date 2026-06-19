output "bucket_id" {
  description = "The ID of the S3 bucket"
  value       = aws_s3_bucket.demo.id
}

output "bucket_arn" {
  description = "The ARN of the S3 bucket"
  value       = aws_s3_bucket.demo.arn
}

output "current_workspace" {
  description = "The active Terraform workspace"
  value       = terraform.workspace
}
