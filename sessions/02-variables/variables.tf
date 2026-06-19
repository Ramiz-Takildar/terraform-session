variable "bucket_prefix" {
  description = "A unique prefix for the S3 bucket name"
  type        = string
  default     = "my-terraform-lab"
}

variable "region" {
  description = "AWS region to deploy resources in"
  type        = string
  default     = "us-east-1"
}

variable "enable_versioning" {
  description = "Whether to enable versioning on the S3 bucket"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default = {
    Project   = "terraform-session"
    ManagedBy = "Terraform"
  }
}
