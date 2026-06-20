# Session 16 — ALB & Auto Scaling

## What You Will Learn

This session combines an **Application Load Balancer (ALB)** with an **Auto Scaling Group (ASG)** to create a resilient, self-scaling web infrastructure. You will learn how the ALB distributes traffic across multiple instances in different Availability Zones, and how the ASG automatically adjusts capacity based on demand — the foundation of highly available architectures.

In this session you will learn:
- How an ALB routes traffic to a Target Group of healthy instances
- How a Launch Template defines the instance configuration used by an ASG
- How an ASG maintains desired capacity across multiple AZs
- How `aws_autoscaling_attachment` links an ASG to an ALB Target Group

---

## Prerequisites

- **VPC and Subnet basics** (Sessions 09 and 01) — understanding of CIDR blocks and subnet placement
- Basic familiarity with EC2 instances and security groups

---

## Cost Warning

⚠️ **Cost Alert**: Running this infrastructure incurs charges:

- **ALB**: ~$0.022/hour (~$16/month if run continuously)
- **EC2 t3.micro**: Covered by Free Tier (750 hours/month for first 12 months)
- **Data transfer**: Standard AWS data transfer rates apply

**Recommendation**: Run `terraform destroy` as soon as you finish the verification steps.

---

## The Big Picture

```
Internet
    │
    ▼
┌─────────────────────────────────────────────────────────┐
│              Application Load Balancer                  │
│                  (session-16-alb)                       │
│              Port 80, External (Internet-facing)        │
└────────────────────────┬────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────┐
│                  Target Group                           │
│              (session-16-tg) Port 80                    │
│         Health Check: HTTP /, Expected: 200             │
└───────────┬─────────────────────────────┬───────────────┘
            │                             │
            ▼                             ▼
┌───────────────────────┐     ┌───────────────────────┐
│    ASG (min=1,max=3)  │     │    ASG (min=1,max=3)  │
│  subnet-a (us-east-1a)│     │  subnet-b (us-east-1b)│
│   t3.micro × desired  │     │   t3.micro × desired  │
└───────────┬───────────┘     └───────────┬───────────┘
            │                             │
            ▼                             ▼
┌───────────────────────┐     ┌───────────────────────┐
│   EC2 + Nginx         │     │   EC2 + Nginx         │
│  (Launch Template)    │     │  (Launch Template)    │
└───────────────────────┘     └───────────────────────┘
```

Traffic enters via the ALB, which performs health checks and routes requests only to healthy instances in the Target Group. The ASG manages instance count across AZs.

---

## Core Concepts

- **Launch Template** vs **Launch Configuration**: Launch Templates support versioning, multiple instance types, and are the modern recommended approach. Launch Configurations are immutable and being deprecated.

- **Auto Scaling Group (ASG)** manages instance count: It maintains `desired_capacity` instances, scaling between `min_size` and `max_size` based on policies or health.

- **Target Group** is the ALB's backend pool: Instances register with the Target Group, and the ALB routes traffic to healthy targets based on health checks.

- **ALB distributes traffic across AZs**: By placing subnets in multiple AZs, the ALB routes to instances in any healthy AZ, eliminating single-AZ failures.

- **Health Checks**: The Target Group performs HTTP health checks on `/`. Instances failing 2 consecutive checks are marked unhealthy and traffic stops routing to them.

- **`aws_autoscaling_attachment`**: Links the ASG to the Target Group so instances automatically register/deregister as they launch and terminate.

- **Launch Template `user_data`**: Runs once at instance boot to install and start nginx.

- **Multi-AZ Resilience**: With subnets in 2 AZs and `min_size=1`, at least one instance survives an AZ failure.

---

## .tf Walkthrough

### versions.tf

| Field | Value | Purpose |
|-------|-------|---------|
| `required_version` | `>= 1.5` | Terraform version requirement |
| `aws` source | `hashicorp/aws` | Official AWS provider |
| `aws` version | `~> 5.0` | Provider version constraint |

### variables.tf

| Variable | Default | Purpose |
|----------|---------|---------|
| `instance_type` | `t3.micro` | EC2 instance type for ASG instances |
| `desired_capacity` | `2` | Target number of instances to run |

### main.tf

#### aws_vpc

| Field | Value | Purpose |
|-------|-------|---------|
| `cidr_block` | `10.0.0.0/16` | VPC address space |
| `tags` | `Name=session-16-vpc` | Identification |

#### aws_subnet (×2)

| Field | Subnet A | Subnet B | Purpose |
|-------|----------|----------|---------|
| `vpc_id` | `aws_vpc.main.id` | `aws_vpc.main.id` | Parent VPC |
| `cidr_block` | `cidrsubnet(..., 8, 1)` → 10.0.1.0/24 | `cidrsubnet(..., 8, 2)` → 10.0.2.0/24 | Subnet range |
| `availability_zone` | `data.aws_availability_zones.available.names[0]` | `data.aws_availability_zones.available.names[1]` | Different AZs |
| `map_public_ip_on_launch` | `true` | `true` | Instances get public IPs |

#### aws_security_group (alb)

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `session-16-alb-sg` | ALB security group |
| `vpc_id` | `aws_vpc.main.id` | Parent VPC |
| `ingress` | Port 80, 0.0.0.0/0 | Allow HTTP from internet |
| `egress` | Port 0, -1, 0.0.0.0/0 | Allow all outbound |

#### aws_security_group (instances)

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `session-16-instance-sg` | Instance security group |
| `ingress` | Port 80, 0.0.0.0/0 | Allow HTTP from ALB |

#### aws_launch_template

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `session-16-launch-template` | Template name |
| `instance_type` | `var.instance_type` | Instance size |
| `image_id_regex` | `^amzn-ami-.*-amazon-linux-2023` | AL2023 AMI lookup |
| `vpc_security_group_ids` | `[aws_security_group.instances.id]` | Instance SG |
| `user_data` | Base64 nginx install script | Bootstrap nginx |

#### aws_autoscaling_group

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `session-16-asg` | ASG name |
| `vpc_zone_identifier` | `[subnet_a.id, subnet_b.id]` | Subnets in 2 AZs |
| `desired_capacity` | `var.desired_capacity` | Target instance count |
| `min_size` | `1` | Floor for scaling |
| `max_size` | `3` | Ceiling for scaling |
| `launch_template` | Reference to `aws_launch_template.web` | Instance config |

#### aws_lb

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `session-16-alb` | ALB name |
| `internal` | `false` | Internet-facing |
| `load_balancer_type` | `application` | Layer 7 LB |
| `security_groups` | `[aws_security_group.alb.id]` | ALB SG |
| `subnets` | `[subnet_a.id, subnet_b.id]` | Public subnets in 2 AZs |

#### aws_lb_target_group

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `session-16-tg` | Target Group name |
| `port` | `80` | Backend port |
| `protocol` | `HTTP` | Layer 7 protocol |
| `vpc_id` | `aws_vpc.main.id` | Target VPC |
| `health_check.path` | `/` | Health check endpoint |
| `health_check.matcher` | `200` | Expected healthy status |

#### aws_lb_listener

| Field | Value | Purpose |
|-------|-------|---------|
| `load_balancer_arn` | `aws_lb.main.arn` | Parent ALB |
| `port` | `80` | Listen port |
| `protocol` | `HTTP` | Listen protocol |
| `default_action` | `forward` to `aws_lb_target_group.web` | Route to Target Group |

#### aws_autoscaling_attachment

| Field | Value | Purpose |
|-------|-------|---------|
| `autoscaling_group_name` | `aws_autoscaling_group.web.name` | ASG to attach |
| `lb_target_group_arn` | `aws_lb_target_group.web.arn` | Target Group to register with |

### outputs.tf

| Output | Value | Purpose |
|--------|-------|---------|
| `alb_dns_name` | `aws_lb.main.dns_name` | ALB endpoint for testing |
| `asg_name` | `aws_autoscaling_group.web.name` | ASG identifier |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/16-alb

# 2. Initialize Terraform (no backend, state local)
terraform init -backend=false

# 3. Review the execution plan
terraform plan
# Expected: 11 to add (VPC, 2 subnets, 2 SGs, LT, ASG, ALB, TG, listener, attachment)

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted
# Wait 3-5 minutes for instances to launch and nginx to start

# 5. Note the outputs
terraform output
# Expected: alb_dns_name, asg_name

# 6. Test the ALB endpoint
curl http://$(terraform output -raw alb_dns_name)
# Expected: <h1>Hello from Session 16 — ALB Auto Scaling</h1>

# 7. Verify instance health via AWS CLI
aws elbv2 describe-target-health --target-group-arn $(terraform output -raw asg_name)

# 8. Verify in AWS Console
# EC2 → Auto Scaling Groups → session-16-asg (should show 2 instances)
# EC2 → Instances → session-16-instance (should be running in different AZs)
# EC2 → Load Balancers → session-16-alb → verify health checks passing
# VPC → Subnets → session-16-subnet-a and session-16-subnet-b in different AZs
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform output alb_dns_name` | ALB has a DNS name |
| `curl http://<alb_dns>` | ALB routes to at least one healthy instance with nginx |
| `aws elbv2 describe-target-health --target-group-arn <tg_arn>` | Target Group shows instance status (healthy/unhealthy) |
| `aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names session-16-asg` | ASG desired=2, min=1, max=3 |
| `aws ec2 describe-instances --filters "Name=tag:Name,Values=session-16-instance"` | Instances launched in different AZs |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `curl` returns 503 | No healthy targets | Wait 30-60s for health checks to pass, check nginx started |
| Instances showing unhealthy | Health check failing | Verify nginx is running: `systemctl status nginx` on instance |
| ASG stuck at 0 instances | Launch Template failing | Check AMI regex or instance type compatibility |
| ALB not routing traffic | Security group blocking | Verify instance SG allows port 80 from 0.0.0.0/0 |
| `terraform apply` fails | Subnet AZs unavailable | Use `data.aws_availability_zones` to get available AZs dynamically |
| Target Group shows no registered targets | Attachment missing | Ensure `aws_autoscaling_attachment` was created |

---

## Key Takeaways

1. **ALB + ASG = self-healing infrastructure**: Instances fail health checks → ASG terminates and replaces them.
2. **Launch Templates are versioned**: You can update the template and ASG picks up new versions.
3. **Target Group health checks determine routing**: Only healthy instances receive traffic.
4. **Multi-AZ placement** is automatic when ASG uses subnets from multiple AZs.
5. **`aws_autoscaling_attachment`** registers ASG instances with the Target Group automatically.
6. **Cost awareness**: ALB charges per hour — always `terraform destroy` when done.

---

## Cleanup

```bash
# Destroy all resources
terraform destroy
# Type 'yes' when prompted

# Verify cleanup
terraform show
# Expected: No resources found
```

---

## What's Next?

Session 17 covers **Advanced ASG Policies** — scaling based on CPU, memory, or custom metrics, plus scheduled scaling and lifecycle hooks.