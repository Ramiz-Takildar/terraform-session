# Session 12 — Loops & Conditionals

## What You Will Learn

Terraform has two primary looping constructs — `for_each` and `count` — and a conditional expression `? :` that lets your configuration adapt to variable values. This session walks through each one by building multiple S3 buckets in a single `main.tf`, and shows why `for_each` is the preferred choice for resources with stable identities like named buckets.

---

## The Big Picture

```
for_each (set/map)                        count (integer)
─────────────────────                     ───────────────────
aws_s3_bucket.dynamic[                   aws_s3_bucket.logging[
  "alpha"   → bucket "alpha"               0   → bucket "tf-session-12-logging"
  "beta"    → bucket "beta"                       ]
  "gamma"   → bucket "gamma"           ]
]

Identity: the string "alpha"         Identity: integer index 0
- stable across list reorders        - SHIFTS if list order changes
- safe to reference by name          - use only for anonymous/ordinal resources
```

---

## Core Concepts

- **`for_each` with `toset()`** — Iterates over a set of strings, giving each resource instance a stable string-based identity (e.g. `"alpha"`, `"beta"`). Changing the list order does not change which resource is which.
- **`count`** — Creates an integer-indexed list of resource instances. The index is ordinal: if the list `["a", "b", "c"]` becomes `["b", "c"]`, index `0` now refers to `"b"` — a volatile identity problem.
- **`toset()`** — Converts a `list(string)` into a `set(string)`, deduplicating values and making the collection hashable so `for_each` can use it.
- **Conditional expression `? :`** — `condition ? value_if_true : value_if_false`. Used inline in resource fields and as the right-hand side of `count`.
- **`locals`** — Named expressions evaluated once per apply. Useful for composing values from loop results, such as `join(", ", toset(var.bucket_names))`.
- **Why `for_each` for named resources** — Bucket names are meaningful strings; using `for_each` lets you reference `aws_s3_bucket.dynamic["alpha"].id` directly. Using `count` would give `aws_s3_bucket.dynamic[0].id` which is fragile if the input list reorders.
- **`tomap({})` trick** — `var.enable_logging ? aws_s3_bucket.dynamic : tomap({})` converts a conditional result to an empty map so `for_each` always has a valid collection type, even when empty.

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

| Field | Meaning |
|-------|---------|
| `required_version` | Minimum Terraform CLI version required |
| `required_providers` | HashiCorp-maintained AWS provider pinned to `~> 5.0` |

### variables.tf

```hcl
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
```

| Field | Meaning |
|-------|---------|
| `bucket_names` | Input list; `toset()` converts this to a set for `for_each` |
| `enable_logging` | Boolean gate for the `count = var.enable_logging ? 1 : 0` expression |

### main.tf

```hcl
locals {
  all_buckets        = join(", ", toset(var.bucket_names))
  dynamic_bucket_count = length(var.bucket_names)
}

resource "aws_s3_bucket" "dynamic" {
  for_each = toset(var.bucket_names)

  bucket = each.value

  tags = {
    Name        = each.value
    Environment = "lab"
    CreatedWith = "terraform"
  }
}

resource "aws_s3_bucket_versioning" "dynamic" {
  for_each = aws_s3_bucket.dynamic

  bucket = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = "tf-session-12-logging"

  tags = {
    Name        = "tf-session-12-logging"
    Purpose     = "access-logging"
    Environment = "lab"
  }
}

resource "aws_s3_bucket_logging" "dynamic" {
  for_each = var.enable_logging ? aws_s3_bucket.dynamic : tomap({})

  bucket        = each.value.id
  target_bucket = aws_s3_bucket.logging[0].id
  target_prefix = "logs/${each.value.bucket}/"
}
```

| Block / Field | Meaning |
|---|---|
| `locals.all_buckets` | Joins bucket names into a human-readable string using the `for` expression inside `join()` |
| `for_each = toset(var.bucket_names)` | Creates one bucket per unique string in the list |
| `each.value` | The current string from the set (e.g. `"alpha"`) |
| `aws_s3_bucket_versioning` `for_each = aws_s3_bucket.dynamic` | Iterates over the *result* of the bucket resource — the map of bucket objects |
| `count = var.enable_logging ? 1 : 0` | Creates the logging bucket only when `enable_logging` is `true` |
| `aws_s3_bucket.logging[0]` | Safe indexing into a `count`-controlled resource (only valid when count > 0) |
| `tomap({})` | Converts a boolean-off branch to an empty map so `for_each` type is consistent |
| `target_prefix = "logs/${each.value.bucket}/"` | Interpolates the bucket name into the log prefix path |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/12-loops

# 2. Initialize Terraform providers
terraform init -backend=false

# 3. Review the execution plan
terraform plan
# Expected: 4 to add
#   - 3 x aws_s3_bucket.dynamic (alpha, beta, gamma)
#   - 1 x aws_s3_bucket.logging
#   - 3 x aws_s3_bucket_versioning.dynamic
#   - 3 x aws_s3_bucket_logging.dynamic

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted

# 5. List the dynamic buckets created
terraform state list | grep aws_s3_bucket.dynamic

# 6. Show one specific bucket's details
terraform state show 'aws_s3_bucket.dynamic["alpha"]'

# 7. Verify the logging bucket was NOT created when disabled
#    Run: terraform apply -var enable_logging=false
#    Then: terraform state list | grep logging
#    Expected: no logging bucket

# 8. Tear down
terraform destroy
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | Shows 10 resources: 3 buckets + versioning + logging configs |
| `terraform state list` | Shows `aws_s3_bucket.dynamic["alpha"]` etc. (set-keyed) |
| `terraform state show 'aws_s3_bucket.dynamic["beta"]'` | Full details of the "beta" bucket including ARN and tags |
| `terraform output dynamic_bucket_names` | Lists all three bucket names as a JSON array |
| `terraform output all_buckets_summary` | Shows the joined string from the local value |
| `terraform apply -var enable_logging=false -auto-approve` | Confirms count=0 hides the logging bucket |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `BucketAlreadyOwnedByYou` | Bucket name already exists in your account | Use unique names; Terraform will adopt the existing bucket |
| `for_each` argument must be a set or map | Passed a plain list to `for_each` | Wrap with `toset()` or `tomap()` |
| `The "logging" attribute: is not a valid attribute` | `aws_s3_bucket` has no `logging` field | Use separate `aws_s3_bucket_logging` resource |
| Index ever advances past the last element | Using `count` for a list that shrinks | Switch to `for_each` — integer indices shift when lists shrink |
| `Instance not found for *` during plan | A count-controlled resource was previously created | `terraform import` or `terraform state rm` stale entries |

---

## Key Takeaways

1. **`for_each` + `toset()`** is the idiomatic way to iterate over a list of names in Terraform — gives each instance a stable string identity.
2. **`count`** is appropriate for anonymous, ordinal resources (e.g. "give me 3 of X") but fragile for anything with a meaningful name.
3. **Conditional `? :`** works inline everywhere — in resource fields, in `count`, in `for_each` (via `tomap({})`).
4. **`each.value`** inside a `for_each` block gives you the current element; `each.key` gives you the set key.
5. **`locals`** let you derive new values from loop results without recomputing the set.
6. **`for_each` on a resource result** (e.g. `for_each = aws_s3_bucket.dynamic`) lets you chain dependency maps across resources.
7. **`tomap({})`** is the canonical escape hatch when a conditional branch needs to produce a valid empty collection for `for_each`.
8. **State uses resource-mode addresses**, not array indices — `aws_s3_bucket.dynamic["alpha"]` vs. `aws_s3_bucket.dynamic[0]`.

---

## Cleanup

```bash
# Destroy all resources created in this session
terraform destroy
```

---

## What's Next?

Session 13 introduces **output values and data sources** — you'll learn how to query Terraform state and AWS metadata to make configurations more dynamic.