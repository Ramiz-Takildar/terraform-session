locals {
  # String functions: format bucket name using environment and random suffix
  formatted_name = format("%s-bucket-%s", lower(var.environment), random_id.suffix.hex)

  # Collection functions: merge default tags with environment-specific tag
  merged_tags = merge(var.tags, { Environment = var.environment })

  # Lookup function: get environment-specific configuration
  env_prefix   = lookup({ dev = "d", staging = "s", prod = "p" }, var.environment, "x")
  bucket_label = lookup({ dev = "sandbox", staging = "staging", prod = "production" }, var.environment, "other")

  # Collection functions: toset removes duplicates, length counts items
  unique_environments = toset(["dev", "staging", "prod", "dev", "staging"])
  env_count           = length(local.unique_environments)

  # Collection functions: contains checks membership
  is_production = contains(["prod", "production"], var.environment)

  # Type conversion: tostring converts values to strings
  bucket_suffix = tostring(random_id.suffix.dec)
}