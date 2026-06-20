locals {
  # Local value that concatenates all bucket names into a single string
  all_buckets = join(", ", toset(var.bucket_names))

  # Count of dynamic buckets (excluding the logging bucket)
  dynamic_bucket_count = length(var.bucket_names)
}

# ---------------------------------------------------------------------------
# for_each — creates one S3 bucket per name in var.bucket_names
# Uses toset() to convert the list to a set, giving each bucket a stable identity
# even if the list order changes
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "dynamic" {
  for_each = toset(var.bucket_names)

  bucket = each.value

  tags = {
    Name        = each.value
    Environment = "lab"
    CreatedWith = "terraform"
  }
}

# Attach versioning configuration to each bucket using for_each on the resource
resource "aws_s3_bucket_versioning" "dynamic" {
  for_each = aws_s3_bucket.dynamic

  bucket = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ---------------------------------------------------------------------------
# count — creates 0 or 1 resource based on a boolean
# count index is an integer (0, 1, 2...) — identity is VOLATILE if the list
# order changes, which is why for_each is preferred for named resources
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = "tf-session-12-logging"

  tags = {
    Name        = "tf-session-12-logging"
    Purpose     = "access-logging"
    Environment = "lab"
  }
}

# Reference the logging bucket for target_bucket in logging configuration
# The [0] is safe because count = 1 when enable_logging is true
resource "aws_s3_bucket_logging" "dynamic" {
  for_each = var.enable_logging ? aws_s3_bucket.dynamic : tomap({})

  bucket        = each.value.id
  target_bucket = aws_s3_bucket.logging[0].id
  target_prefix = "logs/${each.value.bucket}/"
}

# ---------------------------------------------------------------------------
# Outputs
# ---------------------------------------------------------------------------

output "dynamic_bucket_names" {
  description = "Names of all dynamically created buckets"
  value       = [for bucket in aws_s3_bucket.dynamic : bucket.bucket]
}

output "dynamic_bucket_ids" {
  description = "IDs (bucket names) of all dynamically created buckets"
  value       = keys(aws_s3_bucket.dynamic)
}

output "logging_bucket_name" {
  description = "Name of the logging bucket (empty string if disabled)"
  value       = var.enable_logging ? aws_s3_bucket.logging[0].bucket : ""
}

output "all_buckets_summary" {
  description = "Summary of all bucket names"
  value       = local.all_buckets
}