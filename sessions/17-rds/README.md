# Session 17 — RDS & Managed Databases

## What You Will Learn

Managed databases (RDS, Aurora, DynamoDB) remove the burden of running your own database server — AWS handles patching, backups, failover, and storage management. In this session you will provision a PostgreSQL RDS instance using Terraform, understand the **DB Subnet Group** requirement for multi-AZ deployment, and wire a **Security Group** to control access.

---

## Prerequisites

- Sessions 01–03 basics: `terraform init`, `terraform plan`, `terraform apply`, `terraform destroy`
- Understanding of VPCs, Subnets, and Security Groups (Sessions 06–08)
- AWS account with permissions to create RDS, VPC, and IAM resources

---

## Cost Warning

> **⚠️ Cost Alert:** `db.t3.micro` RDS instances cost approximately **$0.017 USD/hour**, which equates to roughly **$12/month** if run continuously. Always destroy resources with `terraform destroy` when done. Consider using `aws rds stop-db-instance` to pause billing between sessions.

---

## The Big Picture

```
┌─────────────────────────────────────────────────────────────────┐
│                           VPC (10.0.0.0/16)                     │
│                                                                 │
│   ┌──────────────────┐      ┌──────────────────┐               │
│   │  aws_subnet      │      │  aws_subnet      │               │
│   │  db_subnet_a     │      │  db_subnet_b     │               │
│   │  us-east-1a      │      │  us-east-1b      │               │
│   └────────┬─────────┘      └────────┬─────────┘               │
│            │                         │                          │
│            └─────────┬───────────────┘                          │
│                      │                                          │
│            ┌─────────▼─────────┐                               │
│            │ aws_db_subnet_group│                               │
│            │  (multi-AZ req.)   │                               │
│            └─────────┬─────────┘                               │
│                      │                                          │
│   ┌──────────────────▼──────────────────┐                      │
│   │       aws_db_instance (postgres)    │                      │
│   │         instance_class: db.t3.micro │                      │
│   │        allocated_storage: 20 GB     │                      │
│   └─────────────────────────────────────┘                      │
│                      ▲                                          │
│                      │                                          │
│            ┌─────────▼─────────┐                               │
│            │ aws_security_group │                              │
│            │   port 5432 from   │                              │
│            │   VPC CIDR only    │                              │
│            └───────────────────┘                               │
└─────────────────────────────────────────────────────────────────┘
```

---

## Core Concepts

- **DB Subnet Group** — A named collection of subnets that RDS uses to deploy your database. **Multi-AZ requires at least 2 subnets in different Availability Zones.** Terraform will error if you use only 1 subnet with `multi_az = true`.

- **Security Group + Ingress Rules** — RDS does not have a public IP. It lives inside your VPC and is accessed via the **Security Group** attached to it. The ingress rule here opens port `5432` (PostgreSQL) only from the VPC CIDR block.

- **`allocated_storage` vs `max_allocated_storage`** — `allocated_storage` sets the initial and minimum storage in GB. `max_allocated_storage` enables autoscaling: RDS will grow storage up to that limit automatically without downtime.

- **`db.t3.micro` Free Tier Eligibility** — The `db.t3.micro` instance class is eligible for AWS Free Tier (750 hours/month for the first 12 months on a new account). This session uses it to keep costs minimal.

- **`multi_az` for High Availability** — Setting `multi_az = true` creates a standby replica in a different AZ for automatic failover. It approximately doubles the cost. **This session sets it to `false` to stay within the cost budget**, but understand it is a critical production flag.

- **Parameter Groups** — RDS uses a DB Parameter Group to control database engine settings (`max_connections`, `timezone`, etc.). The default group works for this session; custom groups are created with `aws_db_parameter_group`.

- **Secrets vs Plain Variables** — The `db_password` variable is marked `sensitive = true`, which prevents Terraform from printing it in plan/apply output. For production, retrieve passwords from **AWS Secrets Manager** or **SSM Parameter Store (SecureString)** instead of a plain `.tfvars` file.

---

## .tf Walkthrough

### main.tf

| Block / Field | Meaning |
|---------------|---------|
| `aws_vpc.main` | VPC that contains the RDS subnets and security group |
| `cidrsubnet(var.vpc_cidr, 8, 1)` | Derives a `/24` subnet from the VPC CIDR (subnet index 1) |
| `map_public_ip_on_launch = false` | Subnets do not auto-assign public IPs — RDS should not be publicly accessible |
| `aws_db_subnet_group.main` | Groups the two subnets so RDS can deploy across them |
| `aws_security_group.rds_sg` | Allows TCP port 5432 (PostgreSQL) from the VPC CIDR |
| `aws_db_instance.main` | The RDS PostgreSQL instance itself |
| `engine = "postgres"` | Database engine type |
| `instance_class = "db.t3.micro"` | Instance size — low cost, suitable for dev/learn |
| `allocated_storage = 20` | Starting storage in GB |
| `skip_final_snapshot = true` | Skips the final DB snapshot on destroy (set `false` in production) |

### variables.tf

| Variable | Default | Sensitive | Purpose |
|----------|---------|-----------|---------|
| `db_username` | `"admin"` | No | Master username for the DB |
| `db_password` | `"changeme123"` | **Yes** | Master password — never commit real secrets |
| `vpc_cidr` | `"10.0.0.0/16"` | No | VPC CIDR used for VPC, subnets, and SG rule |

### outputs.tf

| Output | Value | Use |
|--------|-------|-----|
| `db_endpoint` | `aws_db_instance.main.endpoint` | Connect via psql or application |
| `db_name` | `aws_db_instance.main.db_name` | Name of the created database |
| `db_username` | `aws_db_instance.main.username` | Username for connection string |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session directory
cd sessions/17-rds

# 2. Initialize Terraform providers
terraform init -backend=false

# 3. Review the plan (expect: VPC, 2 subnets, subnet group, SG, RDS instance)
terraform plan

# 4. Apply the configuration
# WARNING: This creates billable AWS resources (~ $0.017/hr for db.t3.micro)
terraform apply
# Type 'yes' when prompted

# 5. Note the db_endpoint from the outputs
# Example: demodb.xxxxx.us-east-1.rds.amazonaws.com:5432

# 6. Verify the RDS instance exists via AWS CLI
aws rds describe-db-instances \
  --db-instance-identifier $(terraform output -raw db_name) \
  --query 'DBInstances[0].[DBInstanceStatus,DBInstanceClass,AllocatedStorage]'

# 7. (Optional) Attempt a psql connection from an EC2 instance in the VPC
# Install psql: brew install postgresql
# Connect:
#   psql -h <db_endpoint> -U admin -d demodb
#   Password: <from your variables or terraform output>
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform plan` | Shows 5 resources to add |
| `terraform apply` | VPC, subnets, subnet group, SG, and RDS instance created |
| `terraform show` | Displays full RDS endpoint, ARN, and instance details |
| `terraform output` | Prints `db_endpoint`, `db_name`, `db_username` |
| `aws rds describe-db-instances` | Confirms instance is in `available` state |
| `psql -h <endpoint> -U admin -d demodb` | Live connection test (requires network access) |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `DB Subnet Group doesn't meet multi-AZ requirement` | Only 1 subnet in the DB Subnet Group | Ensure at least 2 subnets in different AZs are in `aws_db_subnet_group` |
| `AuthorizationBlock: CIDR block x.x.x.x/x is not authorized` | Security group cannot be applied | Ensure your account has `rds:AuthorizeDBSecurityGroupIngress` permission |
| `password authentication failed` | Wrong `db_password` | Update `db_password` in `terraform.tfvars`, then `terraform apply` |
| `The account is not authorized to use this engine version` | Engine version not supported in region | Change `engine_version` or remove it to use the default |
| `RDS instance creation hangs` | Multi-AZ or storage provisioning delay | Wait up to 10 minutes; check AWS Console for status |
| `Cannot connect to RDS from local machine` | RDS has no public IP and SG blocks your IP | RDS is VPC-only by default; connect from an EC2 instance in the VPC |

---

## Key Takeaways

1. **RDS is a managed service** — AWS handles patching, backups, and failover, but you still manage instance size, storage, and security.
2. **DB Subnet Groups require 2+ subnets in different AZs** when `multi_az = true`. Single-AZ setups work with 1 subnet but lack HA.
3. **Security Groups are the firewall for RDS** — it has no public IP; you must allow access through an SG attached to the instance.
4. **`allocated_storage` is the floor; `max_allocated_storage` enables autoscaling.** Separating them gives you baseline cost control with elastic growth.
5. **`db.t3.micro` is free-tier eligible and ~$12/month** — always destroy with `terraform destroy` to avoid surprise bills.
6. **Store secrets in AWS Secrets Manager or SSM Parameter Store** rather than plain `.tfvars` files for production deployments.

---

## Cleanup

```bash
# Destroy all resources created in this session
# WARNING: This destroys the RDS instance and all data in it.
# RDS deletion may take 5-10 minutes as it waits for final snapshot.
terraform destroy
# Type 'yes' when prompted

# Verify all resources are gone
terraform plan
# Expected: No changes. Your infrastructure matches the configuration.
```

---

## What's Next?

Session 18 covers **ElastiCache (Redis/Memcached)** — managed in-memory caches that sit alongside RDS to reduce database load and improve latency.