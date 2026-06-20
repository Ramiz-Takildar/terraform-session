# Session 15 — Terraform Cloud & Remote Management

## What You Will Learn

When teams collaborate on infrastructure, sharing state files becomes critical. **Remote backends** store Terraform state in a shared location (like S3), enabling team members to work on the same infrastructure without overwriting each other's changes. Combined with **state locking** via DynamoDB, remote backends prevent race conditions where two engineers run `terraform apply` simultaneously and corrupt the state.

This session demonstrates the S3 backend configuration, workspace concepts, and how to validate your Terraform code locally before connecting to a real remote backend.

---

## Prerequisites

- An existing S3 bucket for state storage (created in Session 05 or pre-provisioned)
- A DynamoDB table named `terraform-locks` with a `LockID` primary key (created in Session 05 or pre-provisioned)
- AWS credentials configured with permissions to access both resources
- Terraform >= 1.5 installed locally

---

## The Big Picture

```
Local State (Problematic)                   Remote State (Production-Ready)
───────────────────────────                 ─────────────────────────────────────
┌─────────────┐                            ┌───────────┐  ┌───────────┐  ┌───────────┐
│ Engineer A  │                            │ Engineer  │  │ Engineer  │  │ Engineer  │
│ terraform   │                            │     A     │  │     B     │  │     C     │
│ apply       │                            └─────┬─────┘  └─────┬─────┘  └─────┬─────┘
└─────────────┘                                  │             │             │
                                               ▼             ▼             ▼
┌─────────────┐                            ┌─────────────────────────────────────────┐
│ Engineer B  │      CONFLICT!             │         S3 Bucket (Remote Backend)       │
│ terraform   │ ◄── Race Condition         │         terraform.tfstate                │
│ apply       │                            │         (encrypted, versioned)           │
└─────────────┘                            └─────────────────────────────────────────┘
                                               ┌─────────────────────────────────────────┐
                                               │   DynamoDB Table (State Locking)        │
                                               │   LockID: "terraform-lock"              │
                                               │   Prevents concurrent applies           │
                                               └─────────────────────────────────────────┘
```

**Without remote state and locking**, team members can corrupt infrastructure by applying changes simultaneously. With remote backends, Terraform locks the state during each operation.

---

## Core Concepts

- **Shared state vs. local state** — Local state lives on a single machine and cannot be shared; remote state lives in S3 and is accessible to the entire team
- **State locking with DynamoDB** — When one engineer runs `terraform apply`, DynamoDB holds a lock; other engineers must wait until it releases, preventing race conditions
- **`terraform remote config` / backend block** — The `backend "s3"` block tells Terraform where to store state and whether to use locking
- **Encryption at rest** — The `encrypt = true` setting enables S3 server-side encryption (AES-256), protecting sensitive data in state files
- **Workspace separation** — Remote backends support Terraform workspaces (dev, staging, prod) as separate state files in the same bucket, keyed by path
- **State file sensitivity** — State files can contain secrets (passwords, tokens); never commit them to version control and restrict access to the S3 bucket
- **Validation with `-backend=false`** — For learning, you can initialize with a local backend disabled to test your `.tf` code without requiring the real S3 bucket
- **Remote backend prerequisites** — The S3 bucket and DynamoDB table must exist before `terraform init` can configure the backend; Terraform cannot create its own backend infrastructure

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

  # Demonstrate a remote backend configuration
  backend "s3" {
    bucket         = "my-terraform-state-bucket"
    key            = "remote-mgmt/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
```

### backend "s3" Block Fields

| Field | Purpose |
|-------|---------|
| `bucket` | Name of the S3 bucket where state files are stored |
| `key` | Path within the bucket (unique per project or environment) |
| `region` | AWS region where the S3 bucket resides |
| `dynamodb_table` | Name of the DynamoDB table for state locking |
| `encrypt` | Enables S3 server-side encryption (AES-256) for state files |

### variables.tf

```hcl
variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "dev"
}
```

### main.tf

```hcl
resource "aws_s3_bucket" "remote_bucket" {
  bucket_prefix = "remote-mgmt-${var.environment}-"

  tags = {
    Environment = var.environment
  }
}

output "bucket_name" {
  description = "Name of the created S3 bucket"
  value       = aws_s3_bucket.remote_bucket.id
}
```

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/15-remote-mgmt

# 2. For local validation (no S3 bucket required):
# The -backend=false flag disables remote backend initialization
# allowing you to test your .tf code with local state
terraform init -backend=false

# 3. Validate the configuration syntax
terraform validate

# 4. Plan the changes (uses local state for validation)
terraform plan

# 5. Apply to create resources (local state)
terraform apply

# 6. To use the real remote backend (requires pre-existing S3 bucket):
# terraform init
# This will prompt to migrate state from local to S3

# 7. Inspect the local state file (when using -backend=false)
cat terraform.tfstate

# 8. Clean up resources
terraform destroy
```

> **Note:** With `-backend=false`, Terraform uses a local state file for validation purposes. The real remote backend requires running `terraform init` with an existing S3 bucket and DynamoDB table.

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform init -backend=false` | Configuration loads without requiring S3 backend |
| `terraform validate` | HCL syntax and variable types are valid |
| `terraform plan` | Resources planned without errors |
| `terraform apply` | Resources created successfully |
| `terraform output bucket_name` | Output value is correctly populated |
| `terraform destroy` | Resources are cleanly destroyed |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Backend initialization failed: bucket does not exist` | The S3 bucket referenced in `backend "s3"` was not created | Create the S3 bucket first (e.g., `aws s3 mb s3://my-terraform-state-bucket`), then run `terraform init` |
| `Error acquiring state lock: DynamoDB table not found` | The DynamoDB table `terraform-locks` does not exist | Create the table with `LockID` as a string primary key: `aws dynamodb create-table --table-name terraform-locks --attribute-definitions AttributeName=LockID,AttributeType=S --key-schema AttributeName=LockID,KeyType=HASH --billing-mode PAY_PER_REQUEST` |
| `Error: Backend bucket doesn't exist` | Mismatched bucket name or region | Verify the bucket exists in the specified region: `aws s3 ls --region us-east-1` |
| `State file is locked` | Another `terraform apply` is running | Wait for the running operation to complete, or use `terraform force-unlock <LOCK_ID>` if the lock is stuck |

---

## Key Takeaways

1. **Remote backends enable team collaboration** — S3 provides shared, versioned state storage accessible to all engineers
2. **State locking prevents corruption** — DynamoDB ensures only one `terraform apply` runs at a time per state file
3. **Validation before commitment** — Use `terraform init -backend=false` and `terraform validate` to test code locally
4. **Encryption protects sensitive data** — State files can contain secrets; always use `encrypt = true` in the backend block
5. **Prerequisites must exist first** — Terraform cannot create the S3 bucket or DynamoDB table it depends on
6. **Workspaces provide environment isolation** — The same bucket can hold separate state files for dev, staging, and prod via different `key` paths

---

## Cleanup

```bash
# Destroy all resources created in this session
terraform destroy

# Remove local state file (if using -backend=false)
rm -f terraform.tfstate
rm -f terraform.tfstate.backup
```