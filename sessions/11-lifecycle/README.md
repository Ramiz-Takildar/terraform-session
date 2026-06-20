# Session 11 — Terraform Lifecycle & Meta-Arguments

## What You Will Learn

Lifecycle meta-arguments are the guard-rails of Terraform. They tell Terraform **how** to make changes, not **what** to create. Without them, a careless `terraform apply` can delete a production bucket or cause downtime when Terraform reconstructs a resource.

In this session you will learn:
- How `prevent_destroy` blocks accidental deletion of critical resources
- How `ignore_changes` stops Terraform from fighting with manual console edits
- How `create_before_destroy` eliminates downtime windows during in-place replacement
- Why lifecycle blocks belong on every production-grade resource

---

## The Big Picture

```
  Resource Declaration
  ────────────────────
  resource "aws_s3_bucket" "guarded" {
    bucket_prefix = "..."

    lifecycle {
      prevent_destroy   = true   # ← blocks terraform destroy
      ignore_changes    = [tags] # ← console edits are invisible to Terraform
    }
  }

  Resource Declaration (zero-downtime replacement)
  ───────────────────────────────────────────────
  resource "aws_s3_bucket" "zero_downtime" {
    ...

    lifecycle {
      create_before_destroy = true  # ← create NEW, then destroy OLD
    }
  }

  Lifecycle meta-arguments guard every resource:
  ┌─────────────────────────────────────────────────┐
  │  prevent_destroy   → refuse to delete           │
  │  ignore_changes    → suppress drift             │
  │  create_before_destroy → no outage window       │
  └─────────────────────────────────────────────────┘
```

---

## Core Concepts

- **`prevent_destroy`** is a safety net, not a logic gate. When set to `true`, any `terraform destroy` or `terraform apply` that would delete the resource fails with an error. Use it on S3 buckets, databases, and any resource where deletion is costly or irreversible. It does not prevent replacement via `create_before_destroy`.

- **`ignore_changes`** tells Terraform to exclude specific arguments from its drift detection. When `ignore_changes = [tags]` is set, manual tag edits in the AWS Console do not cause Terraform to propose changes. This prevents tag wars between IaC and human operators. The argument accepts a list of attribute paths, e.g. `ignore_changes = [tags, lifecycle_rule]`.

- **`create_before_destroy`** reverses the default Terraform replacement order. Normally Terraform destroys the old resource first, then creates the new one. With this flag, Terraform creates the new resource, migrates state, then destroys the old one — leaving zero time where the resource does not exist. Essential for databases, caches, and any stateful service.

- **Why `prevent_destroy` is not enough on its own**: `prevent_destroy` only blocks explicit destroy operations. If you change a force-recreate attribute (e.g. `bucket_prefix`) without `create_before_destroy`, Terraform still destroys the old bucket before creating the new one, causing data loss. Both flags together give you maximum protection.

- **Drift vs. intentional change**: `ignore_changes` handles *drift* (unplanned manual modifications). It should never be used to suppress legitimate infrastructure changes — if you intentionally change a value in code, Terraform should apply it.

- **Resources that do NOT support `create_before_destroy`**: Not all resources can be replaced safely. AWS resources with hard dependencies (e.g. EC2 instances with specific `instance_type` changes that require a stop/start) may still have brief outages even with this flag. Check the provider docs for the specific resource.

- **`ignore_changes` ordering**: Within a lifecycle block, `ignore_changes` runs before `prevent_destroy`. This means Terraform will ignore tag changes even on a guarded bucket. The flags are independent.

---

## .tf Walkthrough

### versions.tf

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
```

| Block | Meaning |
|-------|---------|
| `required_version` | Minimum Terraform CLI version required to run this config |
| `required_providers` | Maps each provider source to a version constraint |

---

### variables.tf

```hcl
variable "bucket_prefix" {
  description = "Prefix for the S3 bucket names"
  type        = string
  default     = "lifecycle-demo"
}
```

| Field | Meaning |
|-------|---------|
| `description` | Human-readable explanation shown in `terraform plan` |
| `type` | Type constraint — this variable accepts any string |
| `default` | Value used when no override is provided |

---

### main.tf

```hcl
provider "aws" {
  region = "us-east-1"
}

# Bucket 1: guarded by prevent_destroy
resource "aws_s3_bucket" "guarded" {
  bucket_prefix = var.bucket_prefix

  tags = {
    Environment = "demo"
    ManagedBy   = "terraform"
  }
}

resource "aws_s3_bucket_versioning" "guarded" {
  bucket = aws_s3_bucket.guarded.id

  versioning_configuration {
    status = "Enabled"
  }

  lifecycle {
    ignore_changes = [tags]
  }
}

# Bucket 2: uses create_before_destroy
resource "aws_s3_bucket" "zero_downtime" {
  bucket_prefix = "${var.bucket_prefix}-zero-downtime"

  tags = {
    Environment = "demo"
    ManagedBy   = "terraform"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "zero_downtime" {
  bucket = aws_s3_bucket.zero_downtime.id

  versioning_configuration {
    status = "Enabled"
  }

  lifecycle {
    ignore_changes = [tags]
  }
}
```

| Block / Field | Meaning |
|---------------|---------|
| `provider "aws"` | Configures the AWS provider with a fixed region |
| `aws_s3_bucket.guarded` | First S3 bucket — protected by `prevent_destroy` in its own lifecycle block |
| `aws_s3_bucket_versioning.guarded` | Versioning for the first bucket; has `ignore_changes = [tags]` |
| `lifecycle { prevent_destroy = true }` | Refuses to delete the resource on any operation |
| `lifecycle { ignore_changes = [tags] }` | Tags edited in the console are invisible to Terraform |
| `aws_s3_bucket.zero_downtime` | Second S3 bucket — uses `create_before_destroy` for zero-outage replacement |
| `lifecycle { create_before_destroy = true }` | Creates replacement before destroying original |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/11-lifecycle

# 2. Initialize Terraform (no backend — state kept locally)
terraform init -backend=false
# Expected: Terraform has been successfully initialized

# 3. Preview the execution plan
terraform plan
# Expected: 4 to add (2 buckets + 2 versioning resources)

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted
# Expected: Apply complete! Resources: 4 added

# 5. Confirm both buckets exist
terraform state list
# Expected:
#   aws_s3_bucket.guarded
#   aws_s3_bucket.zero_downtime
#   aws_s3_bucket_versioning.guarded
#   aws_s3_bucket_versioning.zero_downtime

# 6. Demonstrate ignore_changes — edit a tag in the AWS Console
#    Then run plan again:
terraform plan
# Expected: No changes. Your infrastructure matches the configuration.
#           (Terraform ignored the console tag edit)

# 7. Demonstrate create_before_destroy — rename the prefix
#    Change bucket_prefix in variables or via -var:
terraform plan -var="bucket_prefix=renamed-demo"
# Expected: Terraform proposes to replace aws_s3_bucket.zero_downtime
#           but notes it will create before destroying (no outage window)

# 8. Cleanup — destroy the guarded bucket first (remove prevent_destroy)
#    Set prevent_destroy = false on guarded bucket, apply, then destroy all
terraform destroy
# Expected: If prevent_destroy is still true → Error: Cannot destroy bucket
#           Remove the lifecycle block or set prevent_destroy = false first
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | No changes when infrastructure matches code |
| `terraform apply` | All 4 resources (2 buckets + 2 versioning configs) are created |
| `terraform state list` | All 4 resources are tracked in state |
| `terraform state show aws_s3_bucket.guarded` | Full bucket attributes including ARN and tags |
| `terraform show` | Complete state snapshot — confirms lifecycle meta-arguments are stored |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Cannot destroy bucket: Lifecycle prevention enabled` | `prevent_destroy = true` is set on the bucket | Set `prevent_destroy = false` in the lifecycle block, apply, then destroy |
| `ignore_changes` not working | You changed the attribute in code, not in the console | `ignore_changes` only suppresses drift, not intentional code changes |
| `create_before_destroy` still has brief outage | Changing `bucket_prefix` replaces the bucket (S3 names are immutable) | S3 does not support in-place rename; data must be copied manually |
| `terraform plan` wants to recreate bucket | A force-new attribute was changed | Check the provider docs to identify which attribute caused replacement |
| `Resource managed by Terraform` on apply | Another Terraform state already claims the bucket name | Use `terraform state mv` or choose a different `bucket_prefix` |

---

## Key Takeaways

1. **`prevent_destroy` is a guard, not a guarantee.** It blocks `terraform destroy` but does not prevent replacement. Combine it with `create_before_destroy` for full protection.
2. **`ignore_changes` prevents tag wars.** Set it on all tagged resources so manual console edits do not create constant diff noise in your plans.
3. **`create_before_destroy` eliminates outage windows.** Always use it on production databases, caches, and any stateful service where downtime has a real cost.
4. **Lifecycle blocks are inherited from the parent resource.** You do not need to repeat them on every sub-resource (e.g. `aws_s3_bucket_versioning`) unless you want different behaviour.
5. **State stores the lifecycle meta-arguments.** Run `terraform show` to inspect them — they are part of the resource definition, not the provider.
6. **`prevent_destroy` + `create_before_destroy` together** give you maximum safety: Terraform will refuse to destroy the resource, but if you explicitly remove it from code, it will create the replacement before deleting the old one.

---

## Cleanup

```bash
# Before destroying, set prevent_destroy = false on aws_s3_bucket.guarded
# Otherwise terraform destroy will fail. Edit main.tf and apply:

# Step 1: Remove or set prevent_destroy = false, then apply
terraform apply

# Step 2: Now destroy all resources
terraform destroy
# Type 'yes' when prompted
# Expected: Destroy complete! Resources: 4 destroyed
```