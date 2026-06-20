# Session 13 — Built-in Functions

## What You Will Learn

Terraform ships with dozens of **built-in functions** that transform, combine, and analyze values without writing custom code. Functions keep your configurations DRY (Don't Repeat Yourself) by letting you compute names, merge maps, convert types, and make decisions based on collections.

In this session you will learn:
- How to use string functions (`format`, `lower`, `join`) to build dynamic resource names
- How to use collection functions (`merge`, `lookup`, `toset`, `contains`, `length`) to manipulate maps and lists
- How to use type conversion functions (`tostring`) to ensure type safety
- Why functions make configurations more maintainable and reusable

---

## The Big Picture

```
Input Values                    Functions                        Output
────────────                    ────────                         ──────
var.environment ──────────► lower() ─────────────────────► "dev"
var.environment ──► format("%s-bucket-%s", ..., ...) ──► "dev-bucket-a1b2c3"
var.tags ───────► merge(..., {Environment = ...}) ──────► {Project, Owner, Environment}
lookup map ──► lookup({dev = "sandbox", ...}, env, ...) ──► "sandbox"
list ─────────► toset() ─────────────────────────────────► unique items
list ─────────► length() ────────────────────────────────► count
list ─────────► contains(["prod"], var.env) ─────────────► true/false
```

Functions transform raw inputs into computed values used in resource configurations.

---

## Core Concepts

### What Are Built-in Functions?

Terraform's HCL language ships with over 100 built-in functions that transform, inspect, and synthesize values at plan time. Think of them as a standard library: they accept zero or more arguments, perform a computation, and return a single value. Functions are pure — they have no side effects, cannot modify state, and always produce the same output for the same input. You can use them anywhere a literal value is expected: resource arguments, local values, variable defaults, module inputs, and output expressions.

### String Functions

String functions are the bread and butter of dynamic naming. Most AWS resources require globally unique names, and names often embed environment identifiers, random suffixes, or timestamps. Rather than concatenating values with interpolation alone, string functions give you precise control over case, formatting, and joining.

| Function | Purpose | Example |
|----------|---------|---------|
| `format()` | Format a string using placeholders | `format("%s-bucket-%s", "dev", "abc")` → `"dev-bucket-abc"` |
| `lower()` | Convert string to lowercase | `lower("PROD")` → `"prod"` |
| `join()` | Join list elements with separator | `join("-", ["a", "b", "c"])` → `"a-b-c"` |

**When to use them:** Use `format()` when you need a predictable naming template (e.g., `<env>-<service>-<suffix>`). Use `lower()` to normalize user-provided environment names so `PROD` and `prod` are treated identically. Use `join()` to collapse a list of tags or segments into a single delimiter-separated string.

### Collection Functions

Real-world configurations are driven by maps and lists: tags, subnets, availability zones, IAM policy actions. Collection functions let you merge, query, deduplicate, and inspect these structures without hard-coding every permutation.

| Function | Purpose | Example |
|----------|---------|---------|
| `merge()` | Combine multiple maps | `merge({a=1}, {b=2})` → `{a=1, b=2}` |
| `lookup()` | Get value from map by key | `lookup({dev="s"}, "dev", "x")` → `"s"` |
| `toset()` | Convert list to set (unique) | `toset(["a","b","a"])` → `["a","b"]` |
| `contains()` | Check if value in list | `contains(["a","b"], "a")` → `true` |
| `length()` | Count items in collection | `length(["a","b"])` → `2` |

**When to use them:** Use `merge()` to layer default tags with environment-specific overrides. Use `lookup()` to map an environment name to a region, AMI ID, or instance class without a ternary chain. Use `toset()` to remove duplicates when deriving unique values from a larger list. Use `contains()` to implement feature flags or environment allow-lists.

### Type Conversion Functions

HCL is strongly typed: a variable declared as `string` cannot accept a `number` without explicit conversion. Type conversion functions bridge mismatches that arise when reading external data or combining values from different sources. They prevent cryptic errors and make your intent explicit.

| Function | Purpose | Example |
|----------|---------|---------|
| `tostring()` | Convert to string | `tostring(123)` → `"123"` |
| `tobool()` | Convert to boolean | `tobool("true")` → `true` |

**When to use them:** Use `tostring()` when an AWS API field expects a string but you computed the value as a number (for example, a timestamp). Use `tobool()` when normalizing string-based feature toggles from environment variables. Explicit conversion is safer than implicit coercion because it documents your intent and fails loudly if the shape of the data changes.

### Function Composition and Nesting

Functions become powerful when you nest them. The result of one function becomes an argument to another, letting you build complex expressions from simple primitives.

```hcl
locals {
  bucket_name = format("%s-bucket-%s", lower(var.environment), random_id.suffix.hex)
  unique_envs = length(toset(["dev", "staging", "prod", "dev"]))  # Evaluates to 3
}
```

Here `lower()` feeds into `format()`, and `toset()` feeds into `length()`. Nesting keeps your configuration compact while preserving readability. As a rule of thumb, nest no more than two or three levels deep; beyond that, extract intermediate results into `locals` so the logic remains self-documenting.

### Why Functions Keep Configs DRY

Instead of repeating values:
```hcl
# Without functions — repetitive and error-prone
bucket = "dev-bucket-${random_id.suffix.hex}"
tags   = { Project = "Demo", Owner = "Admin", Environment = "dev" }

# With functions — dynamic and maintainable
bucket = format("%s-bucket-%s", lower(var.environment), random_id.suffix.hex)
tags   = merge(var.tags, { Environment = var.environment })
```

By computing values once and reusing them, you reduce the surface area for copy-paste mistakes. When the naming convention or tag schema changes, you update a single function call rather than hunting through every hard-coded string.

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
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}
```

| Block | Meaning |
|-------|---------|
| `required_version` | Minimum Terraform version required |
| `required_providers` | Declares AWS and Random providers with versions |
| `random` provider | Needed for `random_id` resource |

### variables.tf

| Variable | Type | Default | Purpose |
|----------|------|---------|---------|
| `environment` | string | `"dev"` | Environment name for naming resources |
| `tags` | map(string) | `{Project="Demo", Owner="Admin"}` | Common tags merged into all resources |

### locals.tf

```hcl
locals {
  formatted_name = format("%s-bucket-%s", lower(var.environment), random_id.suffix.hex)
  merged_tags    = merge(var.tags, { Environment = var.environment })
  env_prefix     = lookup({ dev = "d", staging = "s", prod = "p" }, var.environment, "x")
  bucket_label   = lookup({ dev = "sandbox" }, var.environment, "other")
  unique_environments = toset(["dev", "staging", "prod", "dev"])
  env_count           = length(local.unique_environments)
  is_production = contains(["prod", "production"], var.environment)
  bucket_suffix = tostring(random_id.suffix.dec)
}
```

| Local | Function Used | Result |
|-------|---------------|--------|
| `formatted_name` | `format()` + `lower()` | `"dev-bucket-a1b2c3"` |
| `merged_tags` | `merge()` | Combined tag map |
| `env_prefix` | `lookup()` | Environment abbreviation |
| `bucket_label` | `lookup()` | Environment description |
| `unique_environments` | `toset()` | Unique env list |
| `env_count` | `length()` | Count of unique envs |
| `is_production` | `contains()` | Boolean check |
| `bucket_suffix` | `tostring()` | String from integer |

### main.tf

```hcl
resource "random_id" "suffix" {
  byte_length = 8
}

resource "aws_s3_bucket" "demo" {
  bucket = join("-", [lower(var.environment), "bucket", random_id.suffix.hex])
  tags   = local.merged_tags
}
```

| Field | Function Used | Purpose |
|-------|---------------|---------|
| `random_id.suffix` | Provider function | Generates random bytes for unique naming |
| `aws_s3_bucket.demo.bucket` | `join()` + `lower()` | Dynamic bucket name |
| `aws_s3_bucket.demo.tags` | `merge()` | Combines default + env tags |
| `aws_s3_bucket.regional_copy` | `contains()` | Conditional creation |

---

## Step-by-Step Implementation

```bash
# 1. Navigate to the session folder
cd sessions/13-functions

# 2. Initialize Terraform providers
terraform init -backend=false

# 3. Review the execution plan
terraform plan

# 4. Note the function results in the plan output:
#   - formatted_name_local = "dev-bucket-abc123"
#   - env_prefix_local = "d"
#   - bucket_label_local = "sandbox"
#   - env_count_local = 3
#   - is_production_local = false
#   - merged_tags_local = {...}

# 5. Apply the configuration
terraform apply
# Type 'yes' when prompted

# 6. Observe the output values showing function results
# These demonstrate how functions transformed the input variables

# 7. Verify bucket name matches the formatted pattern
aws s3 ls | grep dev-bucket

# 8. Clean up
terraform destroy -auto-approve
```

---

## Verification Commands

| Command | What It Proves |
|---------|----------------|
| `terraform validate` | Configuration is syntactically valid |
| `terraform plan` | Shows bucket creation with computed name |
| `terraform output` | Displays all output values including local function results |
| `terraform output formatted_name_local` | Shows result of `format()` + `lower()` |
| `terraform output merged_tags_local` | Shows result of `merge()` |
| `terraform output env_count_local` | Shows result of `length(toset())` |
| `terraform output is_production_local` | Shows result of `contains()` |

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Invalid function argument` | Wrong type passed to function | Check function signature — e.g., `toset()` requires a list |
| `lookup(): argument 1 must be map` | Non-map passed to lookup | Ensure first argument is a map literal |
| `The argument count is invalid` | Wrong number of arguments | Functions like `format()` need specific argument count |
| `Bucket name already exists` | Global uniqueness required | Change `environment` variable or use different suffix |

---

## Key Takeaways

1. **Functions are pure — no side effects.** They take inputs and return outputs without modifying state.
2. **String functions** (`format`, `lower`, `join`) build dynamic names from variables and computed values.
3. **Collection functions** (`merge`, `lookup`, `toset`, `contains`, `length`) manipulate maps and lists.
4. **Locals compute once, use many times.** Define once in `locals.tf`, reference everywhere.
5. **Type conversion prevents errors.** `tostring()` ensures values have the right type for concatenation.
6. **Functions enable DRY configs.** Instead of repeating values, compute them once and reuse.

---

## Cleanup

```bash
# Destroy all resources created by this session
terraform destroy -auto-approve

# Verify cleanup
aws s3 ls | grep dev-bucket
# Should return no results
```

---

## What's Next?

Session 14 covers **expressions and conditionals** — you'll learn how to use conditional expressions, dynamic blocks, and `for` expressions to create flexible, context-aware configurations.