# Session 18 — CI/CD with GitHub Actions

## What You Will Learn

Continuous Integration and Continuous Deployment (CI/CD) pipelines bring automation to infrastructure changes — every push or pull request triggers a predictable sequence of validation steps before anything reaches AWS. In this session you will learn how to wire a GitHub Actions workflow that runs `terraform fmt`, `terraform init`, `terraform validate`, and `terraform plan` on every change, with `terraform apply` gated behind a successful plan on merges to main.

---

## Prerequisites

- A GitHub repository (create one at [github.com](https://github.com))
- AWS credentials configured as GitHub Secrets:
  - `AWS_ACCESS_KEY_ID`
  - `AWS_SECRET_ACCESS_KEY`
- AWS IAM user with permissions to create S3 buckets
- Terraform >= 1.5 installed locally (for manual validation)

---

## The Big Picture

```
Push / PR
   │
   ▼
┌─────────────────────────────────────┐
│       GitHub Actions                │
│  ┌────────────────────────────────┐ │
│  │  terraform fmt -check          │ │
│  │  terraform init                │ │
│  │  terraform validate            │ │
│  │  terraform plan                │ │
│  │  (terraform apply on main)     │ │
│  └────────────────────────────────┘ │
└─────────────────┬───────────────────┘
                  │
                  ▼
┌─────────────────────────────────────┐
│              AWS                    │
│  (S3 bucket created/updated)        │
└─────────────────────────────────────┘
```

---

## Core Concepts

- **GitHub Actions workflow** — A YAML file in `.github/workflows/` that defines automated steps triggered by GitHub events (push, pull_request).
- **Job vs. Step** — A workflow contains **jobs**, and each job contains **steps**. Steps are the individual commands that run sequentially.
- **`terraform fmt -check`** — Acts as a linter for Terraform code. Fails if any `.tf` file is not formatted according to the canonical style.
- **Plan on PR, Apply on main** — Pull requests trigger a read-only `terraform plan` so reviewers can inspect changes safely. Only pushes to `main` run `terraform apply`.
- **OIDC vs. long-lived credentials** — This session uses long-lived AWS access keys stored as GitHub Secrets. In production, prefer [AWS OIDC](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services) to avoid storing secrets.
- **State locking in CI/CD** — Terraform Cloud and S3 backends support state locking, preventing concurrent applies from conflicting. For this session, `terraform init -backend=false` is used to keep state local.
- **Idempotency** — Running `terraform apply` multiple times produces the same result as running it once, which is essential for CI/CD pipelines.
- **Auto-approve** — `terraform apply -auto-approve` skips the interactive confirmation prompt, making it suitable for automated pipelines.

---

## YAML Walkthrough

### `.github/workflows/terraform.yml`

| Field | Value | Purpose |
|-------|-------|---------|
| `name` | `Terraform CI/CD` | Displayed in the GitHub Actions tab |
| `on.push.branches` | `[main]` | Triggers on push to main |
| `on.pull_request` | (empty object) | Triggers on any PR |
| `permissions.contents` | `read` | Minimal permission for checkout |
| `jobs.terraform.runs-on` | `ubuntu-latest` | GitHub-hosted runner |
| `steps[].uses` | `actions/checkout@v4` | Checks out repo code |
| `steps[].uses` | `hashicorp/setup-terraform@v3` | Installs Terraform CLI |
| `steps[].with.terraform_version` | `1.5.0` | Pin Terraform version |
| `steps[].with` (AWS) | `secrets.AWS_*` | Pass credentials to AWS CLI |
| `steps[].id` | `fmt`, `init`, `validate`, `plan` | Labels for `if` conditions |
| `steps[].if` | `github.event_name == 'pull_request'` | Run step only on PRs |
| `steps[].if` | `github.event_name == 'push'` | Run step only on push to main |

---

## Step-by-Step Implementation

1. **Create a GitHub repo** (or use an existing one)
   ```bash
   # Create a new repo at github.com, then:
   git init
   git remote add origin https://github.com/YOUR_USERNAME/YOUR_REPO.git
   ```

2. **Add AWS secrets to GitHub repo settings**
   - Navigate to `Settings → Secrets and variables → Actions`
   - Add `AWS_ACCESS_KEY_ID` with your IAM access key ID
   - Add `AWS_SECRET_ACCESS_KEY` with your IAM secret access key

3. **Push this directory to the repo**
   ```bash
   cd sessions/18-cicd
   git add .
   git commit -m "Add CI/CD session"
   git push -u origin main
   ```

4. **Open a PR, observe `terraform plan` in Actions tab**
   ```bash
   git checkout -b add-cicd
   git push -u origin add-cicd
   # Open a PR on GitHub
   # Watch the Actions tab for the plan output
   ```

5. **Merge PR, observe `terraform apply`**
   - Merge the PR on GitHub
   - Watch the Actions tab — `terraform apply` runs automatically after the plan succeeds

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform init -backend=false` | Terraform initializes provider and module downloads |
| `terraform validate` | Configuration is syntactically valid |
| `terraform fmt -check -recursive` | All `.tf` files conform to canonical formatting |
| `terraform plan` | Plan succeeds without errors (run locally first) |
| `terraform output` | After apply, outputs bucket ID and ARN |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `AWS credentials not found` | GitHub Secrets not configured or named incorrectly | Verify secrets exist in `Settings → Secrets and variables → Actions` with exact names `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` |
| `state file locked by previous run` | Terraform state is locked by a concurrent run | Wait for the other run to complete, or manually unlock with `terraform force-unlock LOCK_ID` if the other run is stuck |
| `apply failing due to unreviewed changes` | Plan was not reviewed before merge | Always review `terraform plan` output in the PR before merging |
| `terraform fmt check failed` | `.tf` files not formatted | Run `terraform fmt -recursive` locally and commit the formatted files |
| `provider version mismatch` | AWS provider version constraint not satisfied | Ensure `versions.tf` has a compatible version constraint and run `terraform init -upgrade` |

---

## Key Takeaways

1. **Every IaC change should flow through CI/CD** — manual `terraform apply` on your laptop is error-prone and hard to audit.
2. **`terraform plan` on PRs is a safety gate** — reviewers see exactly what will change before anything is applied.
3. **`terraform fmt -check` catches style issues early** — it runs automatically in CI, preventing bikeshedding in code review.
4. **GitHub Actions makes CI/CD free for open source** — `hashicorp/setup-terraform@v3` handles Terraform installation on every run.
5. **Secrets management matters** — Long-lived AWS keys in GitHub Secrets work for demos, but OIDC is the production standard.
6. **State management in CI requires a backend** — For multi-run consistency, use a remote backend (S3 + DynamoDB) instead of `-backend=false`.

---

## Cleanup

```bash
# Destroy resources created by Terraform
cd sessions/18-cicd
terraform destroy

# Optionally delete GitHub Actions artifacts and workflow runs
# (Go to Actions tab → click a run → "Delete workflow run")
```

---

## What's Next?

Session 19 explores **remote state backends** — storing Terraform state in S3 with DynamoDB state locking for team collaboration.