locals {
  common_tags = merge(var.tags, {
    Environment = var.environment
    Name        = var.project_name
  })

  name_prefix = "${var.project_name}-${var.environment}"
}
