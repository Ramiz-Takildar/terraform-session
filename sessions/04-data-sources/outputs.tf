output "current_region" {
  description = "The current AWS region"
  value       = data.aws_region.current.name
}

output "account_id" {
  description = "The current AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "availability_zones" {
  description = "List of available AZs in the region"
  value       = data.aws_availability_zones.available.names
}

output "amazon_linux_ami_id" {
  description = "The AMI ID for the latest Amazon Linux 2023"
  value       = data.aws_ami.amazon_linux.id
}
