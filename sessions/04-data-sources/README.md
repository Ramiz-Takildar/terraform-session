# Session 04 — Data Sources

## What You Will Learn

Not everything in your Terraform code is something you create. Often you need to **read** existing infrastructure — your current AWS account ID, available availability zones, or the latest AMI — to make decisions about what to create. **Data sources** are Terraform's read-only query mechanism.

In this session you will learn:
- The difference between resources (managed) and data sources (read-only)
- How to query AWS for dynamic data like AMI IDs and AZ lists
- Why data sources make your code portable across regions and accounts
- How data source outputs feed into resource configuration
- Common patterns: AMI lookups, AZ filtering, account metadata

---

## The Big Picture

```
              ┌──────────────────────┐
              │    Your Terraform    │
              │      .tf Files       │
              └──────────┬───────────┘
                         │
         ┌───────────────┴───────────────┐
         ▼                               ▼
┌──────────────────┐            ┌──────────────────┐
│     Resource     │            │   Data Source    │
│  (creates/manages│            │   (read-only)    │
│   infrastructure)│            │   (query only)   │
└────────┬─────────┘            └────────┬─────────┘
         │                               │
         ▼                               ▼
   Creates/Updates                   Returns Data
         │                               │
         ▼                               ▼
   ┌──────────┐                   ┌──────────┐
   │  AWS API │                   │  AWS API │
   └──────────┘                   └──────────┘
```

**Resources** create or modify infrastructure. **Data sources** only read from it.

---

## Core Concepts

### Resource vs Data Source

```hcl
# A RESOURCE creates something
resource "aws_s3_bucket" "demo" {
  bucket = "my-bucket"
}

# A DATA SOURCE only reads something
data "aws_availability_zones" "available" {
  state = "available"
}
```

| Aspect | Resource | Data Source |
|--------|----------|-------------|
| Action | Create / Update / Destroy | Read only |
| State tracking | Yes — stored in `terraform.tfstate` | Yes — cached in state |
| `terraform plan` | Shows changes to create/update | Shows no changes (read-only) |
| `terraform destroy` | Destroys the resource | Does nothing |

### Why Data Sources Matter

1. **Portability** — `data.aws_availability_zones.available.names[0]` works in any region without hardcoding `"us-east-1a"`.
2. **Dynamic AMI selection** — Always get the latest Amazon Linux AMI without updating your code.
3. **Cross-account queries** — Read VPC IDs, subnets, or security groups from another account.
4. **Reduced duplication** — Query existing resources instead of recreating them.

---

## .tf Walkthrough

### data.tf

```hcl
data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}
```

| Data Source | Purpose | Example Output |
|-------------|---------|----------------|
| `aws_region` | Current region name | `"us-east-1"` |
| `aws_caller_identity` | Current account ID | `"123456789012"` |
| `aws_availability_zones` | List of usable AZs in the region | `["us-east-1a", "us-east-1b", ...]` |
| `aws_ami` | Latest AMI matching filters | `"ami-0abcdef1234567890"` |

### outputs.tf

```hcl
output "current_region" {
  description = "The current AWS region"
  value       = data.aws_region.current.name
}

output "account_id" {
  description = "The current AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "availability_zones" {
  description = "List of available AZs in the region"
  value       = data.aws_availability_zones.available.names
}

output "amazon_linux_ami_id" {
  description = "The AMI ID for the latest Amazon Linux 2023"
  value       = data.aws_ami.amazon_linux.id
}
```

### main.tf and variables.tf

These configure the provider in the region specified by `var.region`.

---

## How AMI Filtering Works

AWS releases new AMIs regularly. Hardcoding an AMI ID means your code breaks when that AMI is deprecated. The `aws_ami` data source solves this:

```hcl
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]   # Match Amazon Linux 2023 x86_64
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}
```

On every `terraform plan`, Terraform queries the AWS API for the latest AMI matching these filters. Your EC2 instance always launches with an up-to-date image.

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/04-data-sources

# 2. Initialize Terraform
terraform init

# 3. Read all data sources without creating resources
terraform plan
# Expected: No changes — data sources are read-only

# 4. View the data source values
terraform apply
# Data sources are refreshed automatically; no resources created

# 5. Inspect the outputs
terraform output
# Expected:
#   current_region = "us-east-1"
#   account_id = "123456789012"
#   availability_zones = ["us-east-1a", "us-east-1b", ...]
#   amazon_linux_ami_id = "ami-0xxxxx"

# 6. Query a specific output
terraform output amazon_linux_ami_id
# Expected: ami-xxxxxxxxxxxxxxxxx

# 7. Verify the AMI exists in AWS Console
# EC2 → AMIs → search for the AMI ID
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | No resources to create — data sources are read-only |
| `terraform apply` | Data sources refresh and outputs populate |
| `terraform output` | All data source values are exposed |
| `terraform output -json` | Machine-readable output for scripting |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `no AMI found` | AMI name pattern changed | Update the `values` filter in `data.tf` |
| Empty AZ list | Region not enabled for your account | Enable the region in AWS Console or switch regions |
| Wrong AMI architecture | Filter matches ARM instead of x86 | Add `x86_64` to the name filter |

---

## Key Takeaways

1. **Data sources read; resources manage.** They are the yin and yang of Terraform.
2. **AMI filtering keeps code maintainable.** No more updating hardcoded AMI IDs.
3. **Data source outputs are used exactly like variables:** `data.aws_region.current.name`
4. **Data sources are cached in state.** Terraform only refreshes them on `plan`/`apply`, not on every command.

---

## Best Practices

- Always use `most_recent = true` when querying AMIs
- Add architecture filters (`x86_64` vs `arm64`) to avoid wrong-instance-type mismatches
- Use `data` sources for VPC CIDRs, subnet IDs, and security group IDs when integrating with existing infrastructure
- Don't over-query — each data source adds a small delay to `terraform plan`

---

## What's Next?

Session 05 explains **state management** — how Terraform remembers what you've created and why local state is dangerous for teams.
