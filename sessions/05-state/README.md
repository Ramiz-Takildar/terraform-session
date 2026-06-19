# Session 05 — State Management

## What You Will Learn

Every time you run `terraform apply`, Terraform writes the details of created resources to a **state file**. By default, this file is local (`terraform.tfstate`). For solo learning that's fine, but in production, local state is a single point of failure. This session teaches you how to move state to a shared, encrypted, versioned remote backend.

In this session you will learn:
- What Terraform state is and why it exists
- The dangers of local state in a team environment
- How to configure an S3 backend for remote state storage
- How DynamoDB provides state locking to prevent concurrent modifications
- State file security and encryption practices
- How to migrate existing local state to a remote backend

---

## The Big Picture

```
Scenario 1: Local State (Solo)              Scenario 2: Remote State (Team)
───────────────────────────                 ─────────────────────────────────
Your Laptop                                 Team of 3 Engineers
┌─────────────┐                            ┌──────────┐  ┌──────────┐  ┌──────────┐
│ terraform.tf│                            │ Engineer │  │ Engineer │  │ Engineer │
│ state       │                            │    A     │  │    B     │  │    C     │
│ (single     │                            └────┬─────┘  └────┬─────┘  └────┬─────┘
│  point of   │                                 │             │             │
│  failure)   │                                 ▼             ▼             ▼
└─────────────┐                            ┌────────────────────────────────────┐
                                           │        S3 Bucket (encrypted)       │
                                           │       terraform.tfstate files      │
                                           └────────────────────────────────────┘
                                           ┌────────────────────────────────────┐
                                           │     DynamoDB Table (locking)       │
                                           │         Prevents conflicts         │
                                           └────────────────────────────────────┘
```

**Without remote state + locking**, two engineers running `terraform apply` simultaneously can corrupt infrastructure.

---

## Core Concepts

### What Is State?

Terraform state is a JSON file that maps your code to real-world resources:

```json
{
  "version": 4,
  "terraform_version": "1.5.0",
  "resources": [
    {
      "type": "aws_s3_bucket",
      "name": "state_example",
      "instances": [{
        "attributes": {
          "id": "state-demo-20241231",
          "arn": "arn:aws:s3:::state-demo-20241231"
        }
      }]
    }
  ]
}
```

Terraform uses this to:
- Track which resources it manages
- Store resource attributes that aren't in your code (like generated IDs)
- Build the dependency graph
- Detect drift when someone changes infrastructure outside Terraform

### Why Remote State?

| Risk | Local State | Remote State |
|------|-------------|--------------|
| Laptop dies | State lost forever | Safe in S3 |
| Team member deletes file | Infrastructure orphans | Versioned in S3 |
| Two people apply at once | State corruption | DynamoDB lock prevents this |
| Secret leaking | File in Git by accident | Encrypted at rest in S3 |

### The Backend Block

```hcl
terraform {
  backend "s3" {
    bucket         = "my-terraform-state-bucket"
    key            = "sessions/05-state/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks"
  }
}
```

| Argument | Purpose |
|----------|---------|
| `bucket` | S3 bucket storing state files |
| `key` | File path within the bucket (one per project/environment) |
| `encrypt` | Enables server-side encryption (AES-256 by default) |
| `dynamodb_table` | Lock table — prevents concurrent `apply` operations |

> **Important:** The S3 bucket and DynamoDB table must exist **before** you configure the backend. Terraform cannot create its own backend resources.

---

## .tf Walkthrough

### main.tf

```hcl
terraform {
  required_version = ">= 1.5"

  backend "s3" {
    bucket         = "my-terraform-state-bucket"
    key            = "sessions/05-state/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks"
  }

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

resource "aws_s3_bucket" "state_example" {
  bucket_prefix = "state-demo-"

  tags = var.tags
}
```

### variables.tf

Declares `region` and `tags` variables used by the provider and resource.

---

## State Security

The state file can contain **sensitive data** — database passwords, secrets, tokens. Protect it:

1. **Enable encryption** — `encrypt = true` in the backend block
2. **Use a dedicated S3 bucket** — don't mix state files with other data
3. **Restrict bucket policy** — Only allow Terraform IAM roles to access it
4. **Enable versioning** — Recover from accidental deletion
5. **Enable MFA delete** — Prevent malicious deletion

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/05-state

# 2. IMPORTANT: For this demo, use local backend first
# Rename or comment out the backend block in main.tf if you don't have
# the S3 bucket and DynamoDB table already created.

# 3. Initialize Terraform
terraform init

# 4. Plan and apply (creates a demo bucket)
terraform plan
terraform apply

# 5. Inspect the local state file
ls terraform.tfstate
# Expected: A JSON file exists

# 6. View state contents (careful — may contain sensitive data)
cat terraform.tfstate

# 7. To migrate to S3 backend (optional, requires pre-existing bucket):
# terraform init -migrate-state
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform state list` | Lists all managed resources |
| `terraform state show aws_s3_bucket.state_example` | Details of a specific resource |
| `terraform plan` | No changes after apply = clean state |
| `ls terraform.tfstate` | Local state file exists |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Backend initialization failed` | S3 bucket doesn't exist | Create the bucket first, then re-init |
| `Error acquiring state lock` | Another process holds the lock | Wait, or `terraform force-unlock <ID>` |
| `State file is corrupted` | Concurrent writes or manual editing | Restore from S3 versioning, or import resources |
| `terraform.tfstate not found` | In wrong directory or never applied | Run `terraform apply` or check `pwd` |

---

## Key Takeaways

1. **State is Terraform's memory.** Without it, Terraform is blind.
2. **Local state is for learning only.** Teams must use remote backends.
3. **Locking prevents disasters.** DynamoDB ensures only one person applies at a time.
4. **State files contain secrets.** Treat them like password files — encrypt, restrict access, never commit to Git.

---

## Best Practices

- Create one S3 bucket per organization, one key path per project
- Name the DynamoDB table `terraform-locks` with a `LockID` string primary key
- Enable S3 versioning on the state bucket
- Use separate state files (different `key` values) for different environments
- Consider state backends like Terraform Cloud for advanced use cases

---

## What's Next?

Session 06 introduces **modules** — you'll learn how to write reusable packages of Terraform code that can be shared across projects.
