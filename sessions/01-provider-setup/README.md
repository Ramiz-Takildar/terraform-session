# Session 01 — Provider Setup

## What You Will Learn

Terraform is a **multi-cloud, multi-provider** infrastructure-as-code tool. Before it can create, modify, or destroy any resource, it must know **which cloud platform** to talk to and **how to authenticate**. That is the role of the **provider**.

In this session you will learn:
- What a Terraform provider is and why it matters
- How to pin Terraform and provider versions safely
- Where providers come from (the Terraform Registry)
- How provider configuration maps to cloud credentials
- Why version constraints prevent breaking changes in production

---

## The Big Picture

```
┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│  Your .tf    │────▶│  Terraform   │────▶│   AWS API    │
│  files       │     │  + Provider  │     │              │
└──────────────┘     └──────────────┘     └──────────────┘
```

Terraform reads your `.tf` files, translates them into API calls via the **provider**, and talks to the cloud. No provider = no infrastructure.

---

## Core Concepts

### 1. Provider = Bridge to a Cloud Platform

A provider is a plugin that implements a set of resource types. The AWS provider contains the code that knows how to create an S3 bucket, an EC2 instance, a VPC, etc. Without it, Terraform has no idea what `aws_s3_bucket` means.

### 2. Version Pinning = Safety

Cloud providers release new features constantly. If you don't pin versions, your code might break when HashiCorp releases a new provider version that changes behavior. The `~> 5.0` constraint means:
- Accept `5.0`, `5.1`, `5.2` ... up to `5.x`
- Reject `6.0` (major version bumps may have breaking changes)

### 3. The Terraform Registry

Providers are downloaded from `registry.terraform.io`. When you run `terraform init`, Terraform reads the `required_providers` block, resolves the version constraint, and downloads the matching provider binary into `.terraform/providers/`.

### 4. Provider Plugin Lifecycle

A provider moves through three phases in your project:
1. **Declaration** — You write the `required_providers` block
2. **Download** — `terraform init` fetches the binary and writes `.terraform.lock.hcl`
3. **Execution** — `terraform plan` and `apply` use the binary to translate HCL into AWS API calls

The `.terraform.lock.hcl` file pins the exact provider version and its cryptographic hash. Commit this file to version control so every team member uses identical binaries.

### 5. The `.terraform.lock.hcl` File

This lock file is Terraform's guarantee of reproducibility. It records:
- The exact provider version resolved
- The platform-specific binary hash
- Every dependency's source URL

After upgrading a provider, run `terraform init -upgrade` to refresh the lock file. Without it, CI pipelines might download a different patch version and behave unexpectedly.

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
| `required_version` | Minimum Terraform CLI version. Prevents someone using Terraform 0.12 from running your code. |
| `required_providers` | Declares every provider your code needs |
| `source = "hashicorp/aws"` | Downloads from `registry.terraform.io/hashicorp/aws` |
| `version = "~> 5.0"` | Allows `5.x` but blocks `6.0` |

### providers.tf

```hcl
provider "aws" {
  region = "us-east-1"
}
```

| Field | Meaning |
|-------|---------|
| `provider "aws"` | Instantiates the AWS provider with settings |
| `region` | Default AWS region. All resources without an explicit region go here. |

You can declare **multiple provider instances** for multi-region deployments:

```hcl
provider "aws" {
  alias  = "west"
  region = "us-west-2"
}
```

And then reference it in a resource:

```hcl
resource "aws_s3_bucket" "backup" {
  provider = aws.west
  # ...
}
```

This is advanced — we cover it in later sessions.

---

## Authentication Methods

Terraform does not ask for credentials interactively. It reads them from the environment in this order:

1. **Environment variables**: `AWS_ACCESS_KEY_ID` + `AWS_SECRET_ACCESS_KEY`
2. **Shared credentials file**: `~/.aws/credentials` (from `aws configure`)
3. **IAM role**: If running on an EC2 instance or Lambda with an IAM role

For this training, ensure one of the first two methods is configured before continuing.

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/01-provider-setup

# 2. Initialize Terraform (downloads the provider)
terraform init
# Expected: Provider "hashicorp/aws" downloaded, .terraform/ created

# 3. Verify provider is installed
terraform providers
# Expected: Shows hashicorp/aws ~> 5.0

# 4. Run a plan (no resources yet, so nothing to create)
terraform plan
# Expected: No changes. Your infrastructure matches the configuration.
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform -version` | Your Terraform CLI version is >= 1.5 |
| `terraform init` | The provider downloads successfully |
| `terraform providers` | The exact provider version is locked |
| `ls .terraform/providers/` | The provider binary exists on disk |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `terraform init` fails with "no suitable version" | Version constraint too strict | Relax `version = "~> 5.0"` or check available versions |
| Provider download hangs | Network issue | Check internet connectivity to `registry.terraform.io` |
| `No valid credential sources found` | AWS credentials missing | Run `aws configure` or export `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` |
| `terraform plan` says nothing to do | Correct — this session has no resources | Move to Session 02 |

---

## Key Takeaways

1. **Always pin versions.** `~> 5.0` is safe; no constraint is dangerous.
2. **`terraform init` is mandatory.** Every new directory or provider change requires it.
3. **Providers are plugins.** They live in `.terraform/providers/` and are not committed to Git.
4. **Authentication is external.** Terraform relies on your environment for AWS credentials.
5. **Commit `.terraform.lock.hcl`.** It ensures reproducible builds across laptops and CI runners.

---

## Best Practices

- Separate `versions.tf` and `providers.tf` for clarity
- Use `required_version` to prevent team members from using outdated Terraform
- Commit `.terraform.lock.hcl` to version control so everyone uses the same provider version
- Never commit the `.terraform/` directory — add it to `.gitignore`

---

## What's Next?

Session 02 will build on this foundation by introducing **variables** so you can make your code reusable instead of hardcoding values.
