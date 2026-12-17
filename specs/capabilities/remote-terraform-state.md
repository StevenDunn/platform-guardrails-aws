# Capability Baseline: Remote Terraform State Backend (`infra/envs/bootstrap` & S3 Locking)

- **Status:** Active (live in AWS for `bootstrap` and `dev`; merged on `main`)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0003](../../docs/adr/ADR-0003-guarded-s3-bucket.md), [ADR-0004](../../docs/adr/ADR-0004-remote-terraform-state.md)
- **Implementation:**
  - Bootstrap root stack: `infra/envs/bootstrap/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `terraform.tfvars.example`, `backend.tfbackend.example`)
  - Dev backend config: `infra/envs/dev/versions.tf`, `infra/envs/dev/backend.tfbackend.example`
  - Git exclusions: `.gitignore` (`*.tfbackend`, `*.tfstate`, `*.tfstate.*`, `*.tfvars`)

## Purpose
Provide durable, encrypted, concurrency-locked remote Terraform state storage in Amazon S3 using Terraform `1.10+` native S3 lockfiles (`use_lockfile = true`) with zero DynamoDB infrastructure, isolating each environment under its own state key and eliminating single-workstation state loss.

## Architecture & State Key Layout

| Root Stack | S3 State Key | Lockfile Key | Terraform Pin | Provider `default_tags` Environment |
| :--- | :--- | :--- | :--- | :--- |
| `infra/envs/bootstrap` | `bootstrap/terraform.tfstate` | `bootstrap/terraform.tfstate.tflock` | `~> 1.10` | `bootstrap` |
| `infra/envs/dev` | `dev/terraform.tfstate` | `dev/terraform.tfstate.tflock` | `~> 1.10` | `dev` |

- **Bucket provisioning:** `infra/envs/bootstrap/main.tf` dogfoods `infra/modules/guarded-s3-bucket` via `module "tfstate_bucket"` with `enable_versioning = true` and `force_destroy = false`, inheriting all `ADR-0003` guardrails (Public Access Block hardcoded `true`, `BucketOwnerEnforced`, SSE-KMS + Bucket Keys, TLS-only `aws:SecureTransport` deny policy, and lifecycle hygiene).
- **Partial backend configuration:** Each root stack hard-enforces `key`, `encrypt = true`, and `use_lockfile = true` inside `versions.tf`, while globally unique `bucket` and `region` values are supplied at `terraform init` time via gitignored `backend.tfbackend` files locally (or `-backend-config` flags sourced from Actions variables in CI).
- **Harness auto-discovery:** Placing `bootstrap` under `infra/envs/bootstrap/` allows `scripts/verify.py` to automatically execute `terraform init -backend=false`, `terraform validate`, `terraform fmt -check`, and `checkov` with zero AWS credentials and no modifications to Copier-managed scripts.

## Bootstrap Interface (`infra/envs/bootstrap/`)

### Inputs (`variables.tf`)
| Variable | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `aws_region` | `string` | *(required)* | AWS region for the state bucket. |
| `state_bucket_name` | `string` | *(required)* | Globally unique S3 bucket name validated by `guarded-s3-bucket`. |
| `kms_key_arn` | `string` | `""` (`nullable = false`) | Optional CMK ARN; empty defaults to AWS-managed `aws/s3` with S3 Bucket Keys. |
| `noncurrent_version_expiration_days` | `number` | `90` (`nullable = false`) | Retention window in days for historical state versions (`0` disables expiration). |
| `owner` | `string` | `"platform-engineering"` (`nullable = false`) | Applied via provider `default_tags`. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional tags merged with provider `default_tags`. |

### Outputs (`outputs.tf`)
- `state_bucket_id` — Name/ID of the state bucket.
- `state_bucket_arn` — ARN of the state bucket (used to scope Phase 4 CI IAM policies).
- `state_bucket_regional_domain_name` — Regional S3 domain name of the state bucket.

## Security & Operational Invariants
1. **Encryption & native locking enforced in Git:** Every root stack under `infra/envs/` declares `backend "s3"` with `encrypt = true`, `use_lockfile = true`, and a unique per-environment `key`.
2. **No DynamoDB lock table:** `dynamodb_table` is intentionally unused per `ADR-0004`.
3. **State durability & deletion guardrails:** `module "tfstate_bucket"` hardcodes `enable_versioning = true` and `force_destroy = false`.
4. **No hardcoded real bucket names or account IDs:** `*.tfbackend` and `*.tfvars` are gitignored; only sanitized `*.example` templates are committed.
5. **Least-privilege CI readiness:** Per-environment state key prefixes (`bootstrap/` vs `dev/`) enable Phase 4 CI OIDC roles to receive S3 object permissions strictly scoped to `dev/terraform.tfstate` and `dev/terraform.tfstate.tflock`.

## Local Initialization Command
```bash
# After copying backend.tfbackend.example -> backend.tfbackend (gitignored)
terraform -chdir=infra/envs/<env> init -backend-config=backend.tfbackend
```
