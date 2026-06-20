# Session 02 — Variables

## What You Will Learn

Hardcoding values like region names and bucket prefixes directly into your `.tf` files makes your code brittle and hard to reuse. **Variables** solve this by letting you parameterize your Terraform configurations so the same codebase can deploy to development, staging, and production without modification.

In this session you will learn:
- How to declare input variables with types, descriptions, and defaults
- The 5 variable types: `string`, `number`, `bool`, `list`, `map`
- How to supply variable values: CLI flags, `.tfvars` files, environment variables, defaults
- Variable precedence: which value wins when multiple sources define the same variable
- When to use each input method

---

## The Big Picture

```
┌──────────────────┐
│  Input Sources   │
│  (pick one)      │
├──────────────────┤
│ 1. CLI -var flag │
│ 2. .tfvars file  │
│ 3. TF_VAR_* env  │
│ 4. default value │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│  Terraform Core  │
│  (merges values) │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│   Your .tf Code  │
│   (uses var.*)   │
└──────────────────┘
```

Variables decouple **configuration** (what you want) from **code** (how to create it).

---

## Core Concepts

### Variable Declaration

Every variable needs a block. The best practice is to put all variables in a dedicated `variables.tf` file:

```hcl
variable "region" {
  description = "AWS region to deploy resources in"
  type        = string
  default     = "us-east-1"
}
```

| Argument | Purpose |
|----------|---------|
| `description` | Explains what the variable is for (self-documenting code) |
| `type` | Enforces the data type — Terraform errors if you pass a number when a string is expected |
| `default` | Fallback value if nothing else is provided |

### The 5 Primitive Types

```hcl
variable "name" {
  type    = string          # Text: "us-east-1"
}

variable "count" {
  type    = number          # Numeric: 3 or 3.5
}

variable "enabled" {
  type    = bool            # true or false
}

variable "zones" {
  type    = list(string)    # ["a", "b", "c"]
}

variable "tags" {
  type    = map(string)     # { Name = "my-app", Env = "dev" }
}
```

### Variable Precedence (Highest to Lowest)

When the same variable is defined in multiple places, Terraform uses this priority:

1. `terraform apply -var="name=value"`
2. `terraform apply -var-file="custom.tfvars"`
3. `TF_VAR_name` environment variable
4. `terraform.tfvars` or `terraform.tfvars.json`
5. `default` value

**Rule:** Explicit CLI overrides beat files. Files beat defaults.

### Variable Validation

You can enforce business rules with `validation` blocks:

```hcl
variable "region" {
  type        = string
  description = "AWS region"

  validation {
    condition     = can(regex("^(us|eu|ap)-[a-z]+-[0-9]+$", var.region))
    error_message = "Must be a valid AWS region."
  }
}
```

Validation runs during `terraform plan`, catching bad input before any API calls are made.

### Sensitive Variables

Mark variables that hold secrets to prevent them from appearing in plan output:

```hcl
variable "db_password" {
  type      = string
  sensitive = true
}
```

A sensitive variable is still stored in plain text in state. Encryption at rest remains essential.

---

## .tf Walkthrough

### variables.tf

```hcl
variable "bucket_prefix" {
  description = "A unique prefix for the S3 bucket name"
  type        = string
  default     = "my-terraform-lab"
}

variable "region" {
  description = "AWS region to deploy resources in"
  type        = string
  default     = "us-east-1"
}

variable "enable_versioning" {
  description = "Whether to enable versioning on the S3 bucket"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default = {
    Project   = "terraform-session"
    ManagedBy = "Terraform"
  }
}
```

### terraform.tfvars

This file overrides defaults automatically when present:

```hcl
bucket_prefix     = "my-terraform-lab"
region            = "us-east-1"
enable_versioning = true
tags = {
  Project   = "terraform-session"
  ManagedBy = "Terraform"
  Owner     = "instructor"
}
```

> **Security Note:** Never commit files containing secrets. `terraform.tfvars` should only hold non-sensitive values. For secrets, use environment variables or a secrets manager.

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
```

Notice `var.region`: this is how you reference a variable's value inside your code.

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/02-variables

# 2. Initialize Terraform
terraform init

# 3. Inspect the loaded variables
terraform plan
# Expected: Shows variable values from terraform.tfvars; no resources to create

# 4. Override a variable via CLI flag
terraform plan -var="enable_versioning=false"
# Expected: Plan shows the overridden value

# 5. List all declared variables
terraform console
> var.bucket_prefix
# Expected: "my-terraform-lab"
> exit

# 6. Try an environment variable override
export TF_VAR_region="us-west-2"
terraform plan
# Expected: Plan shows region as us-west-2
unset TF_VAR_region
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | Variables are loaded and substituted |
| `terraform plan -var="x=y"` | CLI override works |
| `terraform console` + `var.x` | Interactive variable inspection |
| `export TF_VAR_*` + `terraform plan` | Environment variable overrides work |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Invalid value for input variable` | Value type doesn't match declared type | Check `type = bool` vs actual `"true"` string |
| `No value for required variable` | Variable has no default and no override | Add a `default` or pass `-var` / `.tfvars` |
| `Unexpected attribute` | Typo in terraform.tfvars | Check spelling matches variable name exactly |

---

## Key Takeaways

1. **Variables make code reusable.** One codebase can deploy to any region with one flag change.
2. **Types catch errors early.** Passing `"yes"` to a `bool` variable fails at `terraform plan`, not at runtime.
3. **`.tfvars` is the idiomatic default.** Use it for project-wide settings that don't change per run.
4. **Never hardcode credentials in `.tfvars`.** Use `TF_VAR_*` environment variables or a vault.
5. **Validation blocks enforce constraints.** They turn `terraform plan` into a fast feedback loop for bad input.

---

## Best Practices

- Always add `description` — your future self will thank you
- Always add `type` — catches bugs before they reach AWS
- Put variables in `variables.tf` and values in `terraform.tfvars`
- Use `sensitive = true` for variables holding passwords or tokens
- For complex objects, use `type = object({ ... })` for strong typing

---

## What's Next?

Session 03 introduces **resources** — you'll use these variables to actually create infrastructure on AWS.
