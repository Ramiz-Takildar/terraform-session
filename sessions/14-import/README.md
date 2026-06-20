# Session 14 — Terraform Import

## What You Will Learn

Importing brings **existing cloud resources** under Terraform management without destroying or recreating them. This is essential when working with brownfield infrastructure — resources that already exist in your AWS account but were never managed by Terraform. In this session you will learn how to import a CLI-created S3 bucket, connect it to Terraform state, and verify that your HCL configuration matches the real-world resource.

---

## The Big Picture

```
AWS CLI                           Terraform State                     HCL Config
─────────                         ───────────────                     ──────────
aws s3 mb                         aws_s3_bucket.imported {            resource "aws_s3_bucket"
s3://imported-demo-bucket           id = "imported-demo-bucket"          "imported" {
  (bucket created                     region = "us-east-1"               bucket = var.bucket_name
   outside Terraform)               }                                    tags = {...}
                                                                  }
                          terraform import                          }
                          wires real resource
                          to state
```

Terraform import bridges the gap between resources created by other means and Terraform's state file. After import, `terraform plan` shows zero changes when your `.tf` configuration matches reality.

---

## Core Concepts

- **Import is essential for brownfield projects.** Most real AWS environments were not born in Terraform. Import lets you adopt Terraform incrementally without rebuilding infrastructure.

- **`.tf` config must match the real resource before import.** Terraform compares your HCL to the actual resource during planning. If the config does not match, Terraform will propose destructive changes to make reality match your code.

- **`terraform plan` shows zero changes after a correct import.** This is the proof that import succeeded — the state now reflects the real resource, and your HCL matches it exactly.

- **`terraform import <resource_address> <resource_id>`** is the basic syntax. The resource address is `<type>.<name>` from your `.tf` file. The resource ID is the AWS identifier (for S3, this is just the bucket name).

- **Import blocks (Terraform 1.5+)** offer a declarative alternative to the CLI command. They declare intent in HCL and run during `terraform plan`.

- **Import does not write HCL for you.** It only populates the state file. You must write the `.tf` resource block to match the real resource before `terraform plan` produces a clean result.

- **Import is one-directional.** It flows from real infrastructure into Terraform state. It never reads your `.tf` file to modify AWS.

---

## .tf Walkthrough

### main.tf

```hcl
resource "aws_s3_bucket" "imported" {
  bucket = var.bucket_name

  tags = {
    ManagedBy = "Terraform"
    Session   = "14-import"
  }
}

resource "aws_s3_bucket_versioning" "imported" {
  bucket = aws_s3_bucket.imported.id

  versioning_configuration {
    status = "Enabled"
  }
}
```

| Field | Meaning |
|-------|---------|
| `bucket` | The S3 bucket name — must match exactly what exists in AWS |
| `tags` | Metadata to attach to the bucket |
| `aws_s3_bucket_versioning` | Separate resource for S3 versioning (AWS API separates this) |
| `versioning_configuration.status` | `"Enabled"` or `"Disabled"` — must match the bucket's actual state |

### variables.tf

| Variable | Type | Default | Purpose |
|----------|------|---------|---------|
| `bucket_name` | string | `"imported-demo-bucket"` | The name of the bucket to import |

---

## Step-by-Step Implementation

```bash
# 1. Create a unique bucket via AWS CLI
# Choose a globally unique name — add your initials or a random suffix
aws s3 mb s3://imported-demo-bucket

# 2. Enable versioning on the bucket (to match main.tf)
aws s3api put-bucket-versioning \
  --bucket imported-demo-bucket \
  --versioning-configuration Status=Enabled

# 3. Verify the bucket exists
aws s3 ls | grep imported

# 4. Initialize Terraform
terraform init -backend=false

# 5. Import the bucket into Terraform state
terraform import aws_s3_bucket.imported imported-demo-bucket

# 6. Import the versioning resource
terraform import aws_s3_bucket_versioning.imported imported-demo-bucket

# 7. Inspect the state to confirm import succeeded
terraform state list
terraform state show aws_s3_bucket.imported

# 8. Write HCL matching the real resource (already done in main.tf)

# 9. Run terraform plan — expect 0 changes
terraform plan
# If you see changes, your HCL does not match the real resource.
# Adjust main.tf until plan shows nothing to do.

# 10. Optional: add a new tag and re-plan to see drift management
# Add  Environment = "staging"  to the tags block and run plan again.
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `aws s3 ls` | Bucket exists in AWS before import |
| `terraform import aws_s3_bucket.imported <name>` | Bucket wired into Terraform state |
| `terraform state list` | Resource appears in state after import |
| `terraform state show aws_s3_bucket.imported` | Full resource details in state |
| `terraform plan` | Zero changes = HCL matches real resource |
| `terraform show` | Human-readable state output |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Import verification failed` | `.tf` resource config does not match the real resource | Edit `main.tf` so every field matches what actually exists in AWS, then re-import or edit state directly |
| `Resource already managed` | The resource is already tracked in Terraform state | Run `terraform state list` to see what's tracked; use `terraform state rm` to remove stale entries before re-importing |
| `terraform plan` shows changes after import | Config/real resource mismatch | Common causes: tags not matching, versioning status wrong, bucket name off by a character. Add fields to `main.tf` until plan is clean |
| `No such bucket` | Bucket does not exist in AWS | Create the bucket with `aws s3 mb` before running `terraform import` |

---

## Key Takeaways

1. **Import bridges CLI-created or console-created resources into Terraform state.** It does not create or modify the actual AWS resource.

2. **State first, then HCL.** You must write the `.tf` resource block to match the real resource — import does not generate HCL.

3. **Zero changes is the goal.** `terraform plan` after a correct import produces no planned changes. This is how you know everything lines up.

4. **Import is safe and non-destructive.** It only reads AWS and writes to the local state file. It never changes the real infrastructure.

5. **Brownfield adoption starts with import.** You do not need to rebuild existing infrastructure to manage it with Terraform.

6. **Import blocks (Terraform 1.5+) offer a declarative alternative.** They express import intent in HCL alongside resource definitions, though the CLI command is still widely used.

---

## Cleanup

```bash
# Destroy resources managed by Terraform
terraform destroy

# Optionally delete the bucket via AWS CLI (Terraform's destroy also does this)
aws s3 rb s3://imported-demo-bucket --force
```

---

## What's Next?

Session 15 covers **remote state** — storing your Terraform state in S3 so your team can collaborate safely and state is not lost on a single machine.