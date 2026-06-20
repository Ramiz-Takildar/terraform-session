# Session 07 — Outputs

## What You Will Learn

When Terraform creates infrastructure, you often need to know the results — an EC2 instance's IP address, a bucket's ARN, a subnet's ID. **Outputs** are how you expose these values to users, scripts, and other Terraform configurations. They turn your infrastructure code into a discoverable system.

In this session you will learn:
- How outputs expose resource attributes to the outside world
- The difference between simple, complex, and sensitive outputs
- When and why to use `sensitive = true`
- How outputs are consumed by automation pipelines (CI/CD)
- Output patterns: single values, maps, lists, computed values

---

## The Big Picture

```
┌──────────────────────┐
│    Your Terraform    │
│      Resources       │
│                      │
│  aws_s3_bucket.demo  │
│    ├── id            │
│    ├── arn           │
│    └── region        │
└──────────┬───────────┘
           │
           │ Outputs extract these
           │ values and make them
           │ available externally
           ▼
┌──────────────────────┐
│       Outputs        │
│  bucket_id = "..."   │
│  bucket_arn = "..."  │
│  bucket_info = {...} │
└──────────┬───────────┘
           │
     ┌─────┴─────┐
     ▼           ▼
┌─────────┐  ┌──────────┐
│  Human  │  │ CI/CD    │
│  CLI    │  │ Pipeline │
│  User   │  │ (JSON)   │
└─────────┘  └──────────┘
```

**Resources** contain data. **Outputs** make that data accessible.

---

## Core Concepts

### What Is an Output?

An output is a named value exported from your Terraform configuration:

```hcl
output "bucket_id" {
  description = "The ID of the S3 bucket"
  value       = aws_s3_bucket.demo.id
}
```

After `terraform apply`, this value is stored in state and can be:
- Printed to the console (`terraform output`)
- Read in JSON format (`terraform output -json`)
- Referenced by other Terraform workspaces via `terraform_remote_state`
- Used in CI/CD pipelines via shell scripts

### Output Types

| Type | Example | Use Case |
|------|---------|----------|
| Simple string | `aws_s3_bucket.demo.id` | Bucket name, instance ID |
| Nested attribute | `versioning_configuration[0].status` | Deeply nested values |
| Map/object | `{ id = ..., arn = ... }` | Grouping related values |
| List | `aws_subnet.public[*].id` | Multiple instances |
| Sensitive | `value = db_password` | Hidden in CLI, available via `-json` |

### Sensitive Outputs

Use `sensitive = true` when the output contains secrets:

```hcl
output "db_password" {
  value     = aws_db_instance.main.password
  sensitive = true
}
```

This hides the value from `terraform output` plain text, but it is still accessible via `terraform output -json` and stored in state. **State encryption is still required.**

### Output Composition with Objects and Maps

Rather than returning many unrelated string outputs, you can compose related values into a single structured output. This reduces output sprawl and makes consumption easier for downstream tools and modules:

```hcl
output "network_info" {
  description = "Combined VPC and subnet information"
  value = {
    vpc_id    = aws_vpc.main.id
    subnet_id = aws_subnet.public.id
    cidr      = aws_vpc.main.cidr_block
  }
}
```

### Output Dependencies and Timing

Outputs automatically respect Terraform's dependency graph. If an output references a computed attribute like `aws_instance.web.public_ip`, Terraform will not evaluate that output until the instance has finished creating and AWS has assigned an IP. This makes outputs safe to use in automation scripts — you never receive a partial or missing value. The dependency engine ensures that any resource depending on an output waits until the output is fully resolved.

---

## .tf Walkthrough

### main.tf

Creates a bucket with versioning (same as Session 03):

```hcl
terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

resource "aws_s3_bucket" "demo" {
  bucket_prefix = var.bucket_prefix

  tags = var.tags
}

resource "aws_s3_bucket_versioning" "demo" {
  bucket = aws_s3_bucket.demo.id

  versioning_configuration {
    status = var.enable_versioning ? "Enabled" : "Disabled"
  }
}
```

### outputs.tf

Exposes various output patterns:

```hcl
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
```

| Output | Pattern | Value Example |
|--------|---------|---------------|
| `bucket_id` | Single attribute | `"my-terraform-lab2024..."` |
| `bucket_arn` | Single attribute | `"arn:aws:s3:::my-bucket..."` |
| `bucket_region` | Single attribute | `"us-east-1"` |
| `versioning_status` | Nested access | `"Enabled"` |
| `all_bucket_info` | Map/object | `{ id = "...", arn = "...", region = "..." }` |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/07-outputs

# 2. Initialize Terraform
terraform init

# 3. Plan and apply
terraform plan
terraform apply

# 4. View all outputs
terraform output

# 5. Query a specific output
terraform output bucket_id

# 6. View the combined map output
terraform output -json all_bucket_info

# 7. Use outputs in a script
BUCKET_ARN=$(terraform output -raw bucket_arn)
echo "The bucket ARN is: $BUCKET_ARN"

# 8. Output the versioning status
terraform output versioning_status
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform output` | All declared outputs are displayed |
| `terraform output bucket_id` | Single output value |
| `terraform output -json` | Machine-readable JSON for all outputs |
| `terraform output -raw bucket_arn` | Pure text value, ideal for scripts |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Output not shown` | Output has `sensitive = true` | Use `-json` flag to view |
| `Empty output` | Resource not created yet | Run `terraform apply` first |
| `Value is null` | Referenced attribute doesn't exist | Check resource documentation for correct attribute name |

---

## Key Takeaways

1. **Outputs make your code consumable.** Without them, Terraform is a black box.
2. **`-json` outputs power automation.** CI/CD pipelines parse them to get resource IDs.
3. **`sensitive = true` hides but doesn't secure.** State encryption is still mandatory for secrets.
4. **Map outputs group related values.** Use them instead of 10 separate string outputs.
5. **Output descriptions are self-documentation.** A well-written `description` tells the next engineer what the value represents without reading the resource definition.

---

## Best Practices

- Every important resource should have at least one output
- Use `description` to document what the output represents
- Return maps/objects instead of flat strings when outputs are logically related
- Use `sensitive = true` for any output that could contain secrets
- In CI/CD, use `terraform output -json` and pipe to `jq` for parsing

---

## What's Next?

Session 08 introduces **workspaces** — you'll learn how to manage dev/staging/prod environments with the same code.
