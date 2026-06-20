variable "bucket_names" {
  description = "List of S3 bucket names to create with for_each"
  type        = list(string)
  default     = ["alpha", "beta", "gamma"]
}

variable "enable_logging" {
  description = "Whether to create the S3 access logging bucket"
  type        = bool
  default     = true
}