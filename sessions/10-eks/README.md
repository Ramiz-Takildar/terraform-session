# Session 10 — Amazon EKS

## What You Will Learn

**Amazon EKS (Elastic Kubernetes Service)** is AWS's managed Kubernetes offering. It handles the control plane (the Kubernetes master nodes) while you manage the worker nodes. This session is the culmination of everything you've learned: you'll build a complete VPC, IAM roles, security policies, an EKS cluster, and a managed node group using Terraform.

In this session you will learn:
- What EKS is and how it differs from self-managed Kubernetes
- How to provision an EKS cluster with Terraform
- How to set up the required IAM roles and policies for EKS
- How to create a managed node group for worker capacity
- What VPC and subnet requirements EKS imposes
- How to tag subnets so Kubernetes can discover them automatically
- How `depends_on` ensures correct resource ordering

---

## The Big Picture

```
┌─────────────────────────────────────────────────────────────┐
│                     AWS Cloud                               │
│                                                             │
│  ┌──────────────┐     ┌──────────────┐                     │
│  │   VPC        │     │   EKS        │                     │
│  │  10.0.0.0/16 │────▶│   Cluster    │                     │
│  │              │     │  (managed)   │                     │
│  │  ┌────────┐  │     └──────┬───────┘                     │
│  │  │Subnet 1│  │            │                             │
│  │  │Subnet 2│  │     ┌──────▼───────┐                     │
│  │  └────────┘  │     │Managed Node  │                     │
│  └──────────────┘     │  Group       │                     │
│                       │ (t3.micro)   │                     │
│                       └──────────────┘                     │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

**EKS manages the Kubernetes control plane for you.** You only bring the worker nodes.

---

## Core Concepts

### 1. EKS Architecture

Amazon EKS consists of two main parts:

| Component | Who Manages It | What It Does |
|-----------|----------------|--------------|
| **Control Plane** | AWS | Kubernetes API server, etcd, scheduler. AWS handles upgrades, patches, HA. |
| **Worker Nodes** | You (or managed node groups) | Runs your pods. You choose instance types, scaling, AMIs. |

### 2. IAM Roles

EKS requires two distinct IAM roles:

| Role | Purpose | Required Policies |
|------|---------|-------------------|
| **Cluster Role** | EKS control plane | `AmazonEKSClusterPolicy` |
| **Node Role** | EC2 instances (worker nodes) | `AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly` |

These roles give EKS permission to manage resources on your behalf.

### 3. VPC Requirements

EKS needs:
- A VPC with DNS hostnames and DNS support enabled
- **At least 2 subnets** in different AZs
- Tags on subnets so Kubernetes can discover load balancer targets:
  - `"kubernetes.io/cluster/<name>" = "shared"`
  - `"kubernetes.io/role/elb" = "1"` (for public subnets)

### 4. Managed Node Groups

AWS Managed Node Groups automatically handle:
- Node registration to the cluster
- Node AMI updates
- Auto-scaling (based on your `min_size`, `max_size`, `desired_size`)
- Draining nodes before termination

### 5. Cluster Authentication and Access

EKS uses IAM for authentication, but Kubernetes itself uses RBAC for authorization. By default, the IAM user or role that created the cluster has `system:masters` access. Other users must be mapped in the `aws-auth` ConfigMap. For kubectl to connect, you run:

```bash
aws eks update-kubeconfig --region <region> --name <cluster>
```

This writes a kubeconfig entry that uses the AWS CLI to fetch a temporary token. The `certificate_authority` data from the `aws_eks_cluster` resource ensures your connection is encrypted and trusted. Understanding this dual-layer security model — IAM for identity, RBAC for permissions — is essential for managing production clusters.

---

## .tf Walkthrough

### vpc.tf — Networking Foundation

```hcl
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

resource "aws_vpc" "eks" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(var.tags, {
    Name                                        = "${var.cluster_name}-vpc"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  })
}

resource "aws_subnet" "public" {
  count                   = length(local.azs)
  vpc_id                  = aws_vpc.eks.id
  cidr_block              = cidrsubnet(aws_vpc.eks.cidr_block, 8, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = merge(var.tags, {
    Name                                        = "${var.cluster_name}-public-${count.index + 1}"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
    "kubernetes.io/role/elb"                    = "1"
  })
}

resource "aws_internet_gateway" "eks" {
  vpc_id = aws_vpc.eks.id
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.eks.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.eks.id
  }
}

resource "aws_route_table_association" "public" {
  count          = length(aws_subnet.public)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}
```

Key points:
- `count = length(local.azs)` creates 2 subnets dynamically
- `slice(..., 0, 2)` takes only the first 2 AZs
- `cidrsubnet(aws_vpc.eks.cidr_block, 8, count.index)` generates `10.0.0.0/24` and `10.0.1.0/24`
- Subnet tags are **required** — EKS uses them to identify your subnets

### iam.tf — Roles and Policies

```hcl
data "aws_iam_policy_document" "cluster_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cluster" {
  name               = "${var.cluster_name}-cluster-role"
  assume_role_policy = data.aws_iam_policy_document.cluster_assume_role.json
}

resource "aws_iam_role_policy_attachment" "cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.cluster.name
}
```

The `assume_role_policy` says: "The EKS service is allowed to assume this role." Without it, AWS cannot create your cluster.

### eks.tf — Cluster and Nodes

```hcl
resource "aws_eks_cluster" "this" {
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids = aws_subnet.public[*].id
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster_policy,
  ]
}

resource "aws_eks_node_group" "this" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${var.cluster_name}-nodes"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = aws_subnet.public[*].id

  instance_types = var.node_instance_types

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  depends_on = [
    aws_iam_role_policy_attachment.node_worker_policy,
    aws_iam_role_policy_attachment.node_cni_policy,
    aws_iam_role_policy_attachment.node_registry_policy,
  ]
}
```

| Block | Meaning |
|-------|---------|
| `aws_eks_cluster` | The managed Kubernetes control plane |
| `vpc_config { subnet_ids }` | Where the cluster should place ENIs (network interfaces) |
| `aws_eks_node_group` | Managed EC2 instances that join the cluster as workers |
| `scaling_config` | Auto-scaling boundaries for the node group |
| `depends_on` | Ensures IAM policies are attached before creating the cluster/nodes |

### outputs.tf — Cluster Access Information

```hcl
output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  value = aws_eks_cluster.this.certificate_authority[0].data
}
```

These outputs are everything you need to configure `kubectl` to connect to the cluster.

---

## Cost Warning

EKS incurs **multiple charges**:

| Component | Cost | Notes |
|-----------|------|-------|
| EKS Control Plane | $0.10/hour (~$73/month) | Per cluster, always-on |
| EC2 Worker Nodes | ~$0.0104/hour per t3.micro | $0.0104/hour × 2 nodes = ~$15/month |
| NAT Gateway (if private subnets) | $0.045/hour | **Not used in this lab** (public subnets only) |
| Data Transfer | Varies | Usually minimal for a lab |

**Estimated total: ~$88/month** if left running. **Always run `terraform destroy` when finished.**

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/10-eks

# 2. Initialize Terraform
terraform init

# 3. Review the plan (8+ resources)
terraform plan
# Expected: VPC, subnets, IGW, route table, IAM roles, IAM policy attachments,
#           EKS cluster, EKS node group

# 4. Apply the configuration
terraform apply
# Type 'yes' when prompted

# 5. Wait for the cluster to be ready (10-15 minutes)
# The EKS control plane creation is the slowest step

# 6. Verify outputs
terraform output
# Expected: cluster_name, cluster_endpoint, cluster_arn, etc.

# 7. Configure kubectl to connect to the cluster
aws eks update-kubeconfig --region $(terraform output -raw cluster_region) \
  --name $(terraform output -raw cluster_name)

# 8. Verify cluster access
kubectl get nodes
# Expected: 2 nodes should show Ready

# 9. Run a test pod
kubectl run nginx --image=nginx --restart=Never
kubectl get pods
# Expected: nginx pod shows Running

# 10. Clean up the test pod
kubectl delete pod nginx
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform output cluster_endpoint` | EKS API server is running |
| `kubectl get nodes` | Worker nodes joined the cluster |
| `kubectl get pods -A` | Core services are running |
| `aws eks describe-cluster --name <name>` | AWS confirms cluster status is ACTIVE |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `cluster creation timed out` | IAM policy attachment missing | Check `depends_on` in `aws_eks_cluster` |
| `nodes not joining` | Node IAM role missing policies | Ensure all 3 node policies are attached |
| `No nodes found` | kubectl not configured | Run `aws eks update-kubeconfig` |
| `CREATE_FAILED` on node group | Subnet tags missing | Verify `"kubernetes.io/cluster/<name>" = "shared"` tags |
| `AccessDenied` for kubectl | IAM user not in aws-auth ConfigMap | Map your IAM user/role to RBAC (see note below) |

> **Note:** For kubectl access, your IAM user/role must be mapped in the EKS `aws-auth` ConfigMap. In production, add it via Terraform or kubectl. For this lab, the cluster creator has automatic admin access.

---

## Key Takeaways

1. **EKS control plane is fully managed.** No master nodes to patch, upgrade, or monitor.
2. **IAM roles are the gatekeeper.** Both cluster and node groups require specific roles.
3. **Subnet tags are mandatory.** EKS discovery relies on them for load balancers and node placement.
4. **`depends_on` prevents race conditions.** IAM policies must exist before resources that use them.
5. **Managed node groups simplify operations.** Auto-scaling, AMI updates, and draining are handled by AWS.

---

## Best Practices

- Use **private subnets** for worker nodes in production (requires NAT Gateway)
- Enable **Cluster Autoscaler** to dynamically scale nodes based on pod demand
- Enable **IRSA (IAM Roles for Service Accounts)** instead of giving pods broad node permissions
- Use **Fargate** for serverless workloads if you want zero node management
- Enable **control plane logging** (API server, audit, authenticator) for security visibility
- Keep `desired_size = min_size` for dev clusters to minimize cost
- Use `t3.micro` or `t3.small` for dev labs; `t3.medium` or larger for real workloads

---

## What's Next?

You now have a working EKS cluster. From here you can:
- Deploy applications with `kubectl apply` or Helm
- Install the AWS Load Balancer Controller for Ingress
- Set up CI/CD pipelines (GitHub Actions, ArgoCD) to deploy to the cluster
- Explore Terraform Kubernetes provider for managing cluster resources with code
- Enable AWS managed add-ons (CoreDNS, kube-proxy, VPC CNI) via `aws_eks_addon`
