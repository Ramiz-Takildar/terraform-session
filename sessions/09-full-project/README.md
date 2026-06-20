# Session 09 — Full Project

## What You Will Learn

This session ties together every concept from Sessions 01-08 into a **complete, production-pattern deployment**. You will build a VPC with a public subnet, an internet gateway, a security group, and an EC2 instance — all wired together correctly. This is the kind of code you would write in a real project.

In this session you will learn:
- How to decompose a Terraform project into multiple `.tf` files by concern
- How `locals` reduce repetition and centralize naming conventions
- How to combine data sources, variables, and resources in one project
- How security groups act as firewalls between the internet and your instances
- How `user_data` bootstraps an EC2 instance on launch
- How to verify a complete deployment end-to-end

---

## The Big Picture

```
Internet
    │
    ▼
┌──────────────────┐
│ Internet Gateway │
│    (igw)         │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│   Public Route   │
│   Table          │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│  Public Subnet   │
│  (10.0.1.0/24)   │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐     ┌──────────────────┐
│  Security Group  │────▶│   EC2 Instance   │
│   Port 80 open   │     │   (t2.micro)     │
│   Port 22 open   │     │  Apache running  │
└──────────────────┘     └──────────────────┘
```

This is a minimal but complete web server architecture. Traffic flows from the internet, through the IGW, into the public subnet, through the security group, to the EC2 instance.

---

## Core Concepts

### File Organization by Concern

In real projects, you organize `.tf` files by purpose rather than putting everything in `main.tf`:

| File | Responsibility |
|------|----------------|
| `providers.tf` | Terraform and provider versions |
| `variables.tf` | All configurable inputs |
| `locals.tf` | Computed values and naming conventions |
| `data.tf` | Data sources (AMIs, AZs) |
| `vpc.tf` | Networking (VPC, subnet, IGW, routes) |
| `security-group.tf` | Firewall rules |
| `ec2.tf` | Compute resources |
| `outputs.tf` | Exported values |

This makes the codebase navigable and maintainable.

### `locals` = DRY Naming

```hcl
locals {
  common_tags = merge(var.tags, {
    Environment = var.environment
    Name        = var.project_name
  })

  name_prefix = "${var.project_name}-${var.environment}"
}
```

Instead of writing `"${var.project_name}-${var.environment}-vpc"` everywhere, you write `"${local.name_prefix}-vpc"`. Change the naming convention in one place.

### Security Groups = Stateful Firewalls

Unlike traditional firewalls, security groups are **stateful**:
- If you allow inbound TCP on port 80, the return traffic is automatically allowed
- You don't need a reciprocal egress rule for responses
- But you **do** need explicit egress rules for outbound-initiated traffic

### `user_data` = Bootstrapping

The `user_data` script runs **once** when the instance first launches:

```hcl
user_data = <<-EOF
  #!/bin/bash
  yum update -y
  yum install -y httpd
  systemctl start httpd
  systemctl enable httpd
  echo "<h1>Hello from Session 09</h1>" > /var/www/html/index.html
EOF
```

This automates server setup without manual SSH access.

### Data Sources for Dynamic Lookups

Data sources query AWS at plan time to discover existing resources. In this session, `aws_availability_zones` and `aws_ami` are used to find the first available AZ and the latest Amazon Linux 2 AMI. This makes your configuration portable across regions — you do not need to hard-code AMI IDs or AZ names. Data sources are read-only and never modify infrastructure; they bridge the gap between static configuration and the dynamic reality of the cloud.

---

## .tf Walkthrough

### providers.tf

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

### variables.tf

```hcl
variable "region" {
  description = "AWS region to deploy resources in"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix for all resources in this project"
  type        = string
  default     = "terraform-lab"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t2.micro"
}

variable "enable_monitoring" {
  description = "Enable detailed monitoring for the EC2 instance"
  type        = bool
  default     = false
}

variable "allowed_ssh_cidr" {
  description = "CIDR block allowed to SSH into the instance"
  type        = string
  default     = "0.0.0.0/0"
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

### locals.tf

```hcl
locals {
  common_tags = merge(var.tags, {
    Environment = var.environment
    Name        = var.project_name
  })

  name_prefix = "${var.project_name}-${var.environment}"
}
```

### data.tf

```hcl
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

### vpc.tf

```hcl
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-vpc"
  })
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1)
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-public-subnet"
  })
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-igw"
  })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-public-rt"
  })
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
```

### security-group.tf

```hcl
resource "aws_security_group" "web" {
  name        = "${local.name_prefix}-sg"
  description = "Security group for web server"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from allowed CIDR"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-sg"
  })
}
```

### ec2.tf

```hcl
resource "aws_instance" "web" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web.id]
  monitoring             = var.enable_monitoring

  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    yum install -y httpd
    systemctl start httpd
    systemctl enable httpd
    echo "<h1>Hello from Terraform Session 09 — Full Project</h1>" > /var/www/html/index.html
  EOF

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-web"
  })
}
```

### outputs.tf

```hcl
output "vpc_id" {
  description = "The ID of the VPC"
  value       = aws_vpc.main.id
}

output "subnet_id" {
  description = "The ID of the public subnet"
  value       = aws_subnet.public.id
}

output "security_group_id" {
  description = "The ID of the security group"
  value       = aws_security_group.web.id
}

output "instance_id" {
  description = "The ID of the EC2 instance"
  value       = aws_instance.web.id
}

output "instance_public_ip" {
  description = "The public IP address of the EC2 instance"
  value       = aws_instance.web.public_ip
}

output "instance_public_dns" {
  description = "The public DNS name of the EC2 instance"
  value       = aws_instance.web.public_dns
}
```

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/09-full-project

# 2. Initialize Terraform
terraform init

# 3. Review the full execution plan
terraform plan
# Expected: 7 to add (VPC, subnet, IGW, route table, route table association, SG, EC2)

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted

# 5. Wait for the instance to be ready (2-3 minutes)

# 6. Note the outputs
terraform output
# Expected: vpc_id, subnet_id, security_group_id, instance_id, instance_public_ip, instance_public_dns

# 7. Verify the web server is running
curl http://$(terraform output -raw instance_public_ip)
# Expected: <h1>Hello from Terraform Session 09 — Full Project</h1>

# 8. Verify in AWS Console
# EC2 → Instances → instance should be running
# VPC → Your VPC → CIDR should match var.vpc_cidr
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform output instance_public_ip` | Instance has a public IP |
| `curl http://<ip>` | Apache is serving the test page |
| `ssh ec2-user@<ip>` | SSH access works (if keypair configured) |
| `aws ec2 describe-instances --instance-ids <id>` | AWS confirms instance status |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| Instance won't start | AMI not available in region | Check the AMI filter or switch regions |
| Cannot connect via HTTP | Security group missing port 80 | Verify `aws_security_group.web` ingress rules |
| No public IP | `map_public_ip_on_launch = false` | Check subnet configuration |
| User data not running | Script may take 1-2 minutes | Wait and retry curl |
| SSH connection refused | `allowed_ssh_cidr` is wrong or keypair missing | Verify CIDR and EC2 keypair |

---

## Key Takeaways

1. **Real projects use multiple files.** Organize by concern (VPC, compute, security).
2. **`locals` reduce repetition.** Centralize naming and tagging conventions.
3. **`merge()` builds tag maps.** Combine common tags with resource-specific tags cleanly.
4. **Security groups are stateful firewalls.** Define both ingress (inbound) and egress (outbound).
5. **`user_data` bootstraps servers.** No manual SSH needed for basic setup.
6. **Always use `terraform plan`.** With 7+ resources, the plan is your safety net.

---

## Best Practices

- Use `local.name_prefix` for consistent resource naming
- Separate networking from compute resources into different files
- Always define egress rules — the default is no outbound traffic
- Use `cidrsubnet()` for automatic subnet CIDR calculation
- Tag everything for cost allocation and identification
- For production, use private subnets + NAT Gateway + ALB instead of public subnets

---

## What's Next?

Session 10 is the **EKS capstone** — you'll build a managed Kubernetes cluster, combining VPC, IAM, and managed node groups into the most advanced project in this course.
