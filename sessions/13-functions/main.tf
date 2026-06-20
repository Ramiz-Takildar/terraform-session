provider "aws" {
  region = "us-east-1"
}

# Random ID to demonstrate the random_id provider
resource "random_id" "suffix" {
  byte_length = 8
}

# S3 bucket with name built using string and collection functions
resource "aws_s3_bucket" "demo" {
  # formatted_name uses format() and lower() — string functions
  # join() joins array elements with a separator
  bucket = join("-", [lower(var.environment), "bucket", random_id.suffix.hex])

  # merged_tags uses merge() — combines multiple tag maps into one
  tags = local.merged_tags
}

# Demonstrate lookup() with a conditional region map
resource "aws_s3_bucket" "regional_copy" {
  count = local.is_production ? 1 : 0

  # Only create in production — uses contains() and conditional count
  bucket = join("-", [lower(var.environment), "bucket-regional", random_id.suffix.hex])
  tags   = local.merged_tags

  # Override region for this copy (demonstrates lookup)
  # Note: S3 bucket names must be globally unique regardless of region
}

# Output values demonstrating function results
output "bucket_name" {
  description = "The computed bucket name"
  value       = aws_s3_bucket.demo.bucket
}

output "formatted_name_local" {
  description = "The formatted_name local using format() and lower()"
  value       = local.formatted_name
}

output "env_prefix_local" {
  description = "The env_prefix using lookup()"
  value       = local.env_prefix
}

output "bucket_label_local" {
  description = "The bucket_label using lookup()"
  value       = local.bucket_label
}

output "env_count_local" {
  description = "Number of unique environments (length of toset())"
  value       = local.env_count
}

output "is_production_local" {
  description = "Whether environment is production (contains())"
  value       = local.is_production
}

output "bucket_suffix_local" {
  description = "Bucket suffix as string (tostring())"
  value       = local.bucket_suffix
}

output "merged_tags_local" {
  description = "The merged tags map"
  value       = local.merged_tags
}