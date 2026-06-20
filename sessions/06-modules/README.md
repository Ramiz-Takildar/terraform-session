# Session 06 — Modules

## What You Will Learn

As your infrastructure grows, copying and pasting the same resource blocks across projects becomes unmaintainable. **Modules** solve this by packaging reusable Terraform code into self-contained units. Think of a module as a function: it takes inputs (variables), does work (creates resources), and returns outputs.

In this session you will learn:
- What a module is and why DRY (Don't Repeat Yourself) matters in IaC
- How to create a child module and call it from a root module
- The relationship between module inputs (variables), internals (resources), and outputs
- The module directory structure convention
- When to use local modules vs modules from the Terraform Registry
- How module outputs are consumed by the root module

---

## The Big Picture

```
Root Module (sessions/06-modules/)
├─ main.tf          ← Calls the module
├─ variables.tf     ← Root-level inputs
├─ outputs.tf       ← Exposes module outputs
│
└─ modules/
   └─ s3-bucket/
      ├─ main.tf      ← Resources (the actual work)
      ├─ variables.tf ← Module inputs
      └─ outputs.tf   ← Module outputs

┌────────────────────┐
│    Root Module     │
│   (calls module)   │
└─────────┬──────────┘
          │ source = "./modules/s3-bucket"
          ▼
┌────────────────────┐
│   Child Module     │
│ (creates bucket)   │
└────────────────────┘
```

**Root module** = your working directory. **Child module** = a reusable package called from the root.

---

## Core Concepts

### Module = Reusable Package

A module is simply a directory containing `.tf` files. The module's `variables.tf` defines its **API** — what inputs it accepts. The module's `main.tf` does the work. The module's `outputs.tf` returns results.

### Calling a Module

```hcl
module "s3_bucket" {
  source = "./modules/s3-bucket"

  bucket_prefix     = var.bucket_prefix
  enable_versioning = var.enable_versioning
  tags              = var.tags
}
```

| Argument | Purpose |
|----------|---------|
| `module "s3_bucket"` | Gives this module call a name (used in outputs) |
| `source` | Path to the module directory |
| `bucket_prefix`, etc. | Passing variable values into the module |

### Consuming Module Outputs

```hcl
output "bucket_id" {
  value = module.s3_bucket.bucket_id
}
```

The root module accesses child outputs via `module.<call_name>.<output_name>`.

### Module Scope

Resources inside a module are namespaced. If the child module creates `aws_s3_bucket.this`, the full address is `module.s3_bucket.aws_s3_bucket.this`. This prevents name collisions.

### Module Versioning and Sources

Modules can be sourced from multiple locations, and version constraints apply when using registries or Git:

```hcl
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "my-vpc"
  cidr = "10.0.0.0/16"
}
```

Pinning a module version is just as important as pinning a provider version. Without a version constraint, `terraform init` always downloads the latest release, which may introduce breaking changes. For local modules, versioning is managed through Git tags or directory structure.

---

## .tf Walkthrough

### modules/s3-bucket/variables.tf

```hcl
variable "bucket_prefix" {
  description = "Prefix for the S3 bucket name"
  type        = string
}

variable "enable_versioning" {
  description = "Enable versioning on the bucket"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags to apply to the bucket"
  type        = map(string)
  default     = {}
}
```

### modules/s3-bucket/main.tf

```hcl
resource "aws_s3_bucket" "this" {
  bucket_prefix = var.bucket_prefix

  tags = var.tags
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = var.enable_versioning ? "Enabled" : "Disabled"
  }
}
```

> **Naming convention:** Naming the main resource `this` inside a module is an idiomatic pattern. It means "the single instance of this thing the module manages."

### modules/s3-bucket/outputs.tf

```hcl
output "bucket_id" {
  description = "The ID of the created S3 bucket"
  value       = aws_s3_bucket.this.id
}

output "bucket_arn" {
  description = "The ARN of the created S3 bucket"
  value       = aws_s3_bucket.this.arn
}

output "bucket_domain_name" {
  description = "The domain name of the created S3 bucket"
  value       = aws_s3_bucket.this.bucket_domain_name
}
```

### main.tf (root module)

```hcl
module "s3_bucket" {
  source = "./modules/s3-bucket"

  bucket_prefix     = var.bucket_prefix
  enable_versioning = var.enable_versioning
  tags              = var.tags
}
```

### outputs.tf (root module)

```hcl
output "bucket_id" {
  description = "ID of the S3 bucket created by the module"
  value       = module.s3_bucket.bucket_id
}

output "bucket_arn" {
  description = "ARN of the S3 bucket created by the module"
  value       = module.s3_bucket.bucket_arn
}
```

---

## Module Sources

You can source modules from many locations:

| Source | Example |
|--------|---------|
| Local path | `source = "./modules/s3-bucket"` |
| Terraform Registry | `source = "terraform-aws-modules/vpc/aws"` |
| Git repository | `source = "git::https://github.com/org/repo.git//modules/vpc"` |
| S3 bucket | `source = "s3::https://s3.amazonaws.com/bucket/modules.zip"` |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/06-modules

# 2. Initialize Terraform (downloads and prepares modules)
terraform init

# 3. Review the module plan
terraform plan
# Expected: Module will create aws_s3_bucket and aws_s3_bucket_versioning

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted

# 5. Verify outputs
terraform output
# Expected: bucket_id and bucket_arn from the module

# 6. Inspect module structure
terraform providers
# Expected: Shows module paths

# 7. View the full resource address in state
terraform state list
# Expected:
#   module.s3_bucket.aws_s3_bucket.this
#   module.s3_bucket.aws_s3_bucket_versioning.this
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | Module resources planned correctly |
| `terraform output` | Root module exposes child outputs |
| `terraform state list` | Resources namespaced under `module.s3_bucket.*` |
| `terraform show` | Full state includes module internals |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Module not found` | `source` path is wrong | Verify path is relative to main.tf |
| `Variable not found` | Missing module input | Check child module's variables.tf for required inputs |
| `Output is empty` | Root outputs.tf missing | Ensure root module forwards child outputs |
| `Resource already exists` | Previous apply left state | Run `terraform destroy` first |

---

## Key Takeaways

1. **Modules encapsulate complexity.** The root module sees a clean API (variables + outputs), not the internals.
2. **Modules are just directories.** Any directory with `.tf` files can be a module.
3. **Resource naming inside modules uses `this`.** This is the convention for single-instance modules.
4. **The Terraform Registry hosts thousands of modules.** For production, prefer published modules over building your own.
5. **Always pin module versions.** Unpinned registry modules can introduce breaking changes on the next `terraform init`.

---

## Best Practices

- Keep modules focused — one module = one logical component (VPC, database, bucket)
- Always document module variables with `description`
- Always document module outputs with `description`
- Validate module inputs with `validation` rules
- Use `count` or `for_each` in the root module, not inside child modules
- Version your modules with Git tags when publishing to a registry

---

## What's Next?

Session 07 introduces **outputs** in depth — you'll learn advanced output patterns for exposing data from both root and child modules.
