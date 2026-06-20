# Terraform Practical Training Sessions

A set of progressive, hands-on Terraform sessions designed for instructor-led delivery. Each session covers one core concept with working `.tf` files, detailed walkthroughs, and verification commands.

## Prerequisites

- Terraform CLI >= 1.5 installed
- An AWS account with programmatic access (Access Key ID + Secret Access Key)
- AWS CLI configured or environment variables set (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`)
- Basic familiarity with command-line tools

> **Cost Warning:** Sessions 01-09 use AWS free-tier-eligible resources (S3, EC2 `t2.micro`, VPC). Session 10 (EKS) incurs a $0.10/hour control-plane fee (~$73/month) plus EC2 node costs. Sessions 16 (ALB) and 17 (RDS) incur minor hourly fees. Session 18 (CI/CD) does not create resources directly. Running `terraform apply` may incur minor costs if you exceed free-tier limits. Always run `terraform destroy` when finished.

> **Tip for Instructors:** Verify learners have AWS credentials configured before starting Session 01.

---

## Session Overview

| Session | Concept | Files | Description |
|---------|---------|-------|-------------|
| 01 | **Provider Setup** | `versions.tf`, `providers.tf` | Configure Terraform and the AWS provider |
| 02 | **Variables** | `variables.tf`, `terraform.tfvars`, `main.tf` | Input variables, types, defaults, and validation |
| 03 | **Resources** | `main.tf`, `variables.tf` | Create real AWS infrastructure (S3 bucket) |
| 04 | **Data Sources** | `data.tf`, `main.tf`, `outputs.tf` | Read existing data from AWS |
| 05 | **State Management** | `main.tf`, `variables.tf` | Remote state backends with S3 and DynamoDB |
| 06 | **Modules** | `modules/s3-bucket/*.tf`, `main.tf`, `outputs.tf` | Build and consume reusable modules |
| 07 | **Outputs** | `main.tf`, `outputs.tf`, `variables.tf` | Expose resource attributes and computed values |
| 08 | **Workspaces** | `main.tf`, `variables.tf`, `outputs.tf` | Environment-specific configuration |
| 09 | **Full Project** | `providers.tf`, `variables.tf`, `locals.tf`, `data.tf`, `vpc.tf`, `security-group.tf`, `ec2.tf`, `outputs.tf` | Complete VPC + EC2 real-world deployment |
| 10 | **EKS** | `providers.tf`, `variables.tf`, `vpc.tf`, `iam.tf`, `eks.tf`, `outputs.tf` | Managed Kubernetes cluster with node group |
| 11 | **Lifecycle & Meta-Arguments** | `versions.tf`, `variables.tf`, `main.tf` | Protect resources with prevent_destroy, ignore_changes, create_before_destroy |
| 12 | **Loops & Conditionals** | `versions.tf`, `variables.tf`, `main.tf` | for_each, count, and conditional resource creation |
| 13 | **Built-in Functions** | `versions.tf`, `variables.tf`, `locals.tf`, `main.tf` | String, collection, and type conversion functions |
| 14 | **Terraform Import** | `versions.tf`, `variables.tf`, `main.tf` | Bring existing AWS resources under Terraform management |
| 15 | **Terraform Cloud & Remote Management** | `versions.tf`, `variables.tf`, `main.tf` | Remote state backends, locking, and team workflows |
| 16 | **ALB & Auto Scaling** | `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf` | Load balancing with ALB and auto-scaling groups |
| 17 | **RDS & Managed Databases** | `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf` | PostgreSQL RDS instance with VPC networking |
| 18 | **CI/CD with GitHub Actions** | `.github/workflows/terraform.yml`, `versions.tf`, `variables.tf`, `main.tf` | Terraform plan and apply via GitHub Actions workflows |

## How to Use This Guide

Each session has its own detailed `README.md` inside its folder. Start there for the full concept explanation, deep dive, and walkthrough.

**Quick workflow for any session:**

```bash
cd sessions/XX-<name>

# Read the session guide
cat README.md

# Initialize Terraform
terraform init

# Review the planned changes
terraform plan

# Apply the changes (creates real resources)
terraform apply

# Follow the verification steps in the session README
# ...

# Clean up when done
terraform destroy
```

---

## Full Reset

To clean up everything across all sessions, destroy resources in each session directory where `terraform apply` was run:

```bash
# Session 09
cd sessions/09-full-project && terraform destroy -auto-approve && cd ../..

# Session 18 (CI/CD — destroy the simple S3 bucket)
cd sessions/18-cicd && terraform destroy -auto-approve && cd ../..

# Session 17 (RDS — moderate cost)
cd sessions/17-rds && terraform destroy -auto-approve && cd ../..

# Session 16 (ALB — moderate cost)
cd sessions/16-alb && terraform destroy -auto-approve && cd ../..

# Session 15 (Remote Mgmt — simple S3 bucket)
cd sessions/15-remote-mgmt && terraform destroy -auto-approve && cd ../..

# Session 14 (Import — simple S3 bucket)
cd sessions/14-import && terraform destroy -auto-approve && cd ../..

# Session 11 (Lifecycle — S3 buckets)
cd sessions/11-lifecycle && terraform destroy -auto-approve && cd ../..

# Session 10 (EKS — highest cost, destroy before ALB/RDS)
cd sessions/10-eks && terraform destroy -auto-approve && cd ../..

# Session 08 (all workspaces)
cd sessions/08-workspaces
for ws in dev staging; do
  terraform workspace select $ws
  terraform destroy -auto-approve
done
terraform workspace select default
terraform workspace delete dev
terraform workspace delete staging
terraform destroy -auto-approve
cd ../..

# Session 07
cd sessions/07-outputs && terraform destroy -auto-approve && cd ../..

# Session 06
cd sessions/06-modules && terraform destroy -auto-approve && cd ../..

# Session 05
cd sessions/05-state && terraform destroy -auto-approve && cd ../..

# Session 03
cd sessions/03-resources && terraform destroy -auto-approve && cd ../..
```

> **Note:** Sessions 01, 02, and 04 only run `terraform plan` and `terraform apply` (for data sources), so no manual cleanup is needed there. For Session 04, no resources are created.

---

## Instructor Checklist

Before delivering sessions, run this validation:

```bash
# 1. Verify all directories exist
for i in 01-provider-setup 02-variables 03-resources 04-data-sources \
         05-state 06-modules 07-outputs 08-workspaces 09-full-project 10-eks \
         11-lifecycle 12-loops 13-functions 14-import 15-remote-mgmt \
         16-alb 17-rds 18-cicd; do
  test -d "sessions/$i" && echo "OK: $i" || echo "MISSING: $i"
done

# 2. Count total .tf files
find sessions -name '*.tf' | wc -l
# Expected: 66

# 3. Verify each .tf file has basic syntax markers
for f in $(find sessions -name '*.tf'); do
  grep -qE '^(terraform|provider|variable|resource|data|output|module|locals|#)' "$f" || echo "CHECK: $f"
done
# Expected: no output (empty = all files have valid block types)

# 4. Verify per-session READMEs exist
for i in 01-provider-setup 02-variables 03-resources 04-data-sources \
         05-state 06-modules 07-outputs 08-workspaces 09-full-project 10-eks \
         11-lifecycle 12-loops 13-functions 14-import 15-remote-mgmt \
         16-alb 17-rds 18-cicd; do
  test -f "sessions/$i/README.md" && echo "OK: $i/README.md" || echo "MISSING: $i/README.md"
done
```

---

## Quick Reference: Terraform Commands

| Command | Purpose |
|---------|---------|
| `terraform init` | Initialize working directory and download providers |
| `terraform plan` | Preview changes without applying |
| `terraform apply` | Apply changes and create/update resources |
| `terraform apply -auto-approve` | Apply without confirmation prompt |
| `terraform destroy` | Destroy all managed resources |
| `terraform validate` | Validate configuration syntax |
| `terraform fmt` | Format .tf files to canonical style |
| `terraform show` | Display state or plan details |
| `terraform state list` | List all resources in state |
| `terraform state show <address>` | Show details of a specific resource |
| `terraform output` | Display all outputs |
| `terraform output <name>` | Display a single output |
| `terraform output -json` | Display outputs in JSON format |
| `terraform workspace list` | List all workspaces |
| `terraform workspace new <name>` | Create and switch to a new workspace |
| `terraform workspace select <name>` | Switch to an existing workspace |
| `terraform workspace delete <name>` | Delete a workspace |
| `terraform console` | Interactive expression evaluator |
