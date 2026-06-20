# Session 08 — Workspaces

## What You Will Learn

Most applications need to run in multiple environments: **development**, **staging**, and **production**. Each environment has different settings — region, instance sizes, feature flags. Terraform **workspaces** let you use a single codebase for multiple environments by maintaining separate state files per environment.

In this session you will learn:
- What Terraform workspaces are and how they isolate state
- How `terraform.workspace` acts as a built-in variable
- How to configure environment-specific settings using a lookup map
- Workspace naming conventions and common patterns
- When to use workspaces vs separate directories vs separate repositories
- The lifecycle of creating, switching, and deleting workspaces

---

## The Big Picture

```
              Single Codebase
              (sessions/08-workspaces/)
                     │
         ┌───────────┼───────────┐
         ▼           ▼           ▼
    ┌────────┐  ┌────────┐  ┌────────┐
    │  dev   │  │staging │  │  prod  │
    │workspace│  │workspace│  │workspace│
    │        │  │        │  │        │
    │ dev.tf │  │staging.tf│  │ prod.tf│
    │ state  │  │ state  │  │ state  │
    └────────┘  └────────┘  └────────┘
```

**One code, multiple states.** Workspaces keep environments isolated without duplicating code.

---

## Core Concepts

### Workspace = Isolated State File

Each workspace gets its own state file. When you create a new workspace, Terraform starts with an empty state. When you switch to the `dev` workspace, Terraform reads `terraform.tfstate.d/dev/terraform.tfstate` instead of the default `terraform.tfstate`.

### `terraform.workspace` Built-in Variable

Terraform provides a built-in variable holding the current workspace name:

```hcl
locals {
  env_config = {
    dev = {
      bucket_prefix     = "dev-terraform-lab"
      enable_versioning = false
    }
    staging = {
      bucket_prefix     = "staging-terraform-lab"
      enable_versioning = true
    }
  }

  current_env = lookup(local.env_config, terraform.workspace, local.env_config["dev"])
}
```

This pattern is powerful:
1. Define a map of environment configurations
2. Look up the config for the current workspace
3. Use `local.current_env.*` throughout your resources

### Workspaces vs Directories vs Repos

| Strategy | Best For | Trade-off |
|----------|----------|-----------|
| **Workspaces** | Simple environment separation (dev/staging/prod) | Same code for all envs; cannot vary backend config |
| **Separate directories** | Different backends per environment | Code duplication unless you use modules |
| **Separate repos** | Fully independent teams/projects | Maximum isolation; harder to share modules |

For most teams, **workspaces + modules** is the sweet spot.

### Workspace State Storage

Workspace state files are stored in a dedicated subdirectory: `terraform.tfstate.d/<workspace_name>/terraform.tfstate`. This isolation is physical — the default workspace uses `terraform.tfstate` in the root, while every other workspace gets its own folder. When you switch workspaces, Terraform automatically loads the correct state file, so there is no risk of cross-environment contamination. This directory structure is managed entirely by Terraform; you should never modify these files manually.

### Workspace Selection and Safety

Always verify your current workspace before running `terraform apply` or `terraform destroy`. The command `terraform workspace show` prints the active workspace. Combine this with resource tagging (`Environment = terraform.workspace`) so you can visually confirm in the AWS Console which environment a resource belongs to. Never run destructive commands from the `default` workspace in production — treat `default` as a development-only workspace, and create named workspaces for every environment you manage.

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

locals {
  env_config = {
    default = {
      bucket_prefix     = "dev-terraform-lab"
      enable_versioning = false
    }
    dev = {
      bucket_prefix     = "dev-terraform-lab"
      enable_versioning = false
    }
    staging = {
      bucket_prefix     = "staging-terraform-lab"
      enable_versioning = true
    }
    prod = {
      bucket_prefix     = "prod-terraform-lab"
      enable_versioning = true
    }
  }

  current_env = lookup(local.env_config, terraform.workspace, local.env_config["default"])
}

resource "aws_s3_bucket" "demo" {
  bucket_prefix = local.current_env.bucket_prefix

  tags = merge(var.tags, {
    Environment = terraform.workspace
  })
}

resource "aws_s3_bucket_versioning" "demo" {
  bucket = aws_s3_bucket.demo.id

  versioning_configuration {
    status = local.current_env.enable_versioning ? "Enabled" : "Disabled"
  }
}
```

| Concept | Meaning |
|---------|---------|
| `terraform.workspace` | Built-in variable holding current workspace name |
| `lookup(map, key, default)` | Retrieves a value from a map with fallback |
| `merge(map1, map2)` | Combines two maps; overlapping keys take the second map's value |
| `local.current_env.bucket_prefix` | Environment-specific value from the lookup map |
| `tags = merge(..., { Environment = terraform.workspace })` | Dynamically tags resources with the workspace name |

### variables.tf and outputs.tf

Declare `region` and `tags` inputs, and expose `bucket_id`, `bucket_arn`, and `current_workspace` outputs.

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/08-workspaces

# 2. Initialize Terraform
terraform init

# 3. See available workspaces
terraform workspace list
# Expected: * default

# 4. Create a dev workspace
terraform workspace new dev
# Expected: Created and switched to workspace "dev"

# 5. Plan and apply in dev
terraform plan
terraform apply
# Expected: Bucket with prefix "dev-terraform-lab", versioning disabled

# 6. Create a staging workspace
terraform workspace new staging

# 7. Plan and apply in staging
terraform plan
terraform apply
# Expected: Bucket with prefix "staging-terraform-lab", versioning enabled

# 8. Switch back to dev and verify separate state
terraform workspace select dev
terraform state list
# Expected: Shows only dev workspace resources

# 9. List all workspaces
terraform workspace list
# Expected: default, dev, staging
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform workspace list` | All workspaces exist |
| `terraform workspace show` | Current workspace name |
| `terraform state list` | State is isolated per workspace |
| `terraform plan` | Environment-specific config is applied |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Workspace already exists` | Using `new` on an existing workspace | Use `terraform workspace select <name>` |
| `terraform workspace delete` fails | Workspace still has resources | Run `terraform destroy` in that workspace first |
| `default workspace` resources mixed | Accidentally applied to default | Always `select` workspace before `apply` |
| `backend config cannot differ` | Different S3 buckets per workspace | Workspaces share backend config; use separate directories instead |

---

## Key Takeaways

1. **Workspaces isolate state.** Each workspace has its own `.tfstate` file.
2. **`terraform.workspace` enables dynamic config.** Use it with `lookup()` for environment-specific settings.
3. **Workspaces are lightweight.** Ideal for dev/staging/prod separation.
4. **Backend config is shared.** If you need different S3 buckets per environment, use separate directories, not workspaces.
5. **Tag every resource with the workspace name.** This creates an immediate visual audit trail in the AWS Console and helps quickly identify which environment a resource belongs to.

---

## Best Practices

- Always `terraform workspace show` before `apply` to confirm you're in the right environment
- Include `Environment = terraform.workspace` in all resource tags for visibility
- Use `terraform workspace new <name>` only once; `select` afterward
- For production, consider using separate directories with backend config per environment
- Never use workspaces for cross-region deployments — use separate configurations instead

---

## What's Next?

Session 09 is the **Full Project** — you'll combine everything (VPC, EC2, security groups, data sources, locals, variables, outputs) into a complete real-world deployment.
