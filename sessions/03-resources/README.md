# Session 03 — Resources

## What You Will Learn

**Resources** are the heart of Terraform. Every piece of infrastructure you manage — an S3 bucket, an EC2 instance, a VPC, a database — is declared as a resource. Terraform reads your resource blocks, compares them to the current state of the world, and makes the minimum necessary changes to converge reality with your code.

In this session you will learn:
- What a resource block looks like and how it maps to a cloud API call
- How Terraform tracks resources in state
- The relationship between resource declaration and the actual cloud object
- How resources reference other resources (implicit dependencies)
- Meta-arguments like `count` and `for_each` (conceptual overview)
- Why you should avoid hardcoding credentials in resource blocks

---

## The Big Picture

```
Your Code                    Terraform State                Real World
─────────                    ───────────────                ──────────
resource "aws_s3_bucket"     aws_s3_bucket.demo {           S3 bucket exists
  "demo" {                     id = "my-bucket-123"           in us-east-1
    ...                        region = "us-east-1"
  }                          }
```

Terraform continuously reconciles three things:
1. **Your code** (what you declare)
2. **The state file** (what Terraform thinks exists)
3. **The real world** (what actually exists in AWS)

When you run `terraform plan`, Terraform diffs (1) against (2+3) and shows you what needs to change.

---

## Core Concepts

### Resource Address

Every resource has a unique address:

```
<resource_type>.<resource_name>
# Example: aws_s3_bucket.demo
```

This address is how Terraform tracks the resource in state and how other resources reference it.

### Implicit Dependencies

When one resource references another, Terraform automatically builds a dependency graph:

```hcl
resource "aws_s3_bucket_versioning" "demo" {
  bucket = aws_s3_bucket.demo.id   # <-- Implicit dependency
  ...
}
```

Terraform knows it must create `aws_s3_bucket.demo` **before** `aws_s3_bucket_versioning.demo` because the second references the first.

### The `terraform.tfstate` File

After `terraform apply`, Terraform writes resource details to `terraform.tfstate`:

```json
{
  "resources": [{
    "type": "aws_s3_bucket",
    "name": "demo",
    "instances": [{
      "attributes": {
        "id": "my-terraform-lab20241231000000000001"
      }
    }]
  }]
}
```

> **Critical:** Never edit `terraform.tfstate` manually. Never commit it to Git (unless using a remote backend). It is the source of truth for what Terraform manages.

### Resource Lifecycle

Every resource passes through a lifecycle managed by Terraform:

| Phase | What Happens |
|-------|--------------|
| **Create** | Terraform calls the provider to provision a new object |
| **Read** | Terraform refreshes state by querying the provider for current attributes |
| **Update** | Terraform modifies attributes that support in-place changes |
| **Replace** | Terraform destroys and recreates the resource when an immutable attribute changes |
| **Delete** | Terraform removes the resource when the block is removed from code |

Understanding which attributes are **immutable** (force replacement) versus **mutable** (in-place update) is essential for safe infrastructure changes.

### Explicit Dependencies

Implicit dependencies handle most cases, but sometimes resources depend on each other without direct attribute references. Use `depends_on` to declare these manually:

```hcl
resource "aws_s3_bucket_policy" "demo" {
  bucket = aws_s3_bucket.demo.id

  depends_on = [aws_s3_bucket_versioning.demo]

  policy = jsonencode({...})
}
```

Terraform guarantees `aws_s3_bucket_versioning.demo` is created before the policy is applied. Use `depends_on` sparingly — implicit references are preferred because they are self-documenting.

---

## .tf Walkthrough

### main.tf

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

| Block | Meaning |
|-------|---------|
| `resource "aws_s3_bucket"` | Declares an S3 bucket managed by Terraform |
| `bucket_prefix` | Prefix for the generated bucket name (adds random suffix) |
| `tags` | Metadata applied to the bucket in AWS |
| `aws_s3_bucket_versioning` | A separate resource for bucket versioning (AWS splits this into its own API) |
| `var.enable_versioning ? "Enabled" : "Disabled"` | Conditional expression — turns a boolean variable into a string |

### variables.tf

See the file in this directory. It declares `bucket_prefix`, `region`, `enable_versioning`, and `tags`.

---

## Why S3 for a First Resource?

S3 buckets are:
- **Free to create** (storage incurs cost, but empty buckets are free)
- **Globally unique names** — teaches you about uniqueness constraints
- **Fast to create/destroy** — feedback loop is under 10 seconds
- **Complex enough** — versioning, tags, and encryption teach real patterns

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/03-resources

# 2. Initialize Terraform
terraform init

# 3. Review the execution plan
terraform plan
# Expected: 2 to add (aws_s3_bucket, aws_s3_bucket_versioning)

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted

# 5. Note the bucket name from the output
# Example: my-terraform-lab20241231000000000001

# 6. Verify in AWS Console
# Open S3 → Buckets → find the bucket with your prefix

# 7. Check bucket properties in the console
# Properties → Versioning should show "Enabled" or "Disabled"
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | Shows 2 resources to add |
| `terraform apply` | Bucket and versioning config are created |
| `terraform show` | Displays the actual bucket name and ARN in state |
| `terraform state list` | Shows `aws_s3_bucket.demo` and `aws_s3_bucket_versioning.demo` |
| `terraform state show aws_s3_bucket.demo` | Full details of the bucket resource |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `BucketAlreadyExists` | S3 names are globally unique | Change `bucket_prefix` in `terraform.tfvars` |
| `AccessDenied` | Missing IAM permissions | Ensure your IAM user/role has `s3:CreateBucket` |
| `Resource already managed` | State file conflict | Run `terraform state list` to see what's tracked |
| `terraform plan` wants to replace | Changing a force-new attribute | Some changes require recreation — read the plan carefully |

---

## Key Takeaways

1. **Resources are the only things that cost money.** Providers, variables, and outputs create nothing.
2. **Terraform tracks state.** Without `terraform.tfstate`, Terraform would have no memory.
3. **References build the dependency graph.** You don't need `depends_on` when you reference an attribute.
4. **Conditional expressions make code dynamic.** `bool ? "A" : "B"` is a pattern you'll use constantly.
5. **Immutable attributes force replacement.** Changing a force-new attribute destroys and recreates the resource — always review the plan carefully.

---

## Best Practices

- Use `bucket_prefix` (auto-generated suffix) instead of `bucket` (hardcoded name) to avoid name collisions
- Always tag resources — it makes cost allocation and cleanup easier
- Run `terraform plan` before every `apply` — never apply blindly
- Store state remotely (Session 05) before working in teams

---

## What's Next?

Session 04 introduces **data sources** — you'll learn how to query existing AWS infrastructure without managing it.
