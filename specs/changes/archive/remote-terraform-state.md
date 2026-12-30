# Change Plan: Remote Terraform State Backend (`infra/envs/bootstrap` & `dev` Migration)

## Goal
Implement a secure, isolated remote Terraform state backend (per `ADR-0004`) by provisioning a dedicated state bucket via `infra/envs/bootstrap/` (dogfooding `infra/modules/guarded-s3-bucket`), configuring Terraform `1.10+` native S3 lockfiles (`use_lockfile = true`) with partial backend configs (`*.tfbackend`), and migrating both `bootstrap` and `infra/envs/dev` from local state to S3.

*(This PR delivers ADR-0004 and this change plan only. Implementation `.tf` files, `.gitignore` updates, capability baseline docs, and automated contract tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0004-remote-terraform-state.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0004)
- `specs/changes/remote-terraform-state.md` (add — this change plan)

### Planned Implementation PR (User-Authored Terraform)
- `.gitignore` (edit — add `*.tfbackend` so local backend configs containing real bucket names are never committed)
- `infra/envs/bootstrap/versions.tf` (planned — `required_version = "~> 1.10"`, `hashicorp/aws ~> 5.0`, provider `default_tags` with `Environment = "bootstrap"`, and `backend "s3"` after Step 1 bucket creation)
- `infra/envs/bootstrap/variables.tf` (planned — validated `aws_region`, `state_bucket_name`, `kms_key_arn`, `noncurrent_version_expiration_days`, `owner`, `tags`)
- `infra/envs/bootstrap/main.tf` (planned — calls `module "tfstate_bucket"` from `../../modules/guarded-s3-bucket` with `enable_versioning = true` and `force_destroy = false`)
- `infra/envs/bootstrap/outputs.tf` (planned — `state_bucket_id`, `state_bucket_arn`, `state_bucket_regional_domain_name`)
- `infra/envs/bootstrap/terraform.tfvars.example` (planned — sanitized placeholder example)
- `infra/envs/bootstrap/backend.tfbackend.example` (planned — sanitized partial backend config template)
- `infra/envs/dev/versions.tf` (planned edit — bump `required_version` to `"~> 1.10"` and add `backend "s3"` with `key = "dev/terraform.tfstate"`, `encrypt = true`, `use_lockfile = true`)
- `infra/envs/dev/backend.tfbackend.example` (planned — sanitized partial backend config template)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/remote-terraform-state.md` (planned — living capability baseline)
- `tests/test_remote_state_contract.py` (planned — static contract tests enforcing `use_lockfile = true`, `encrypt = true`, distinct keys, `~> 1.10`, `*.tfbackend` gitignore, `force_destroy = false`, `enable_versioning = true`, no hardcoded bucket names, and ADR-0004 indexing)

## Planned `infra/envs/bootstrap` Interface

### Inputs (`infra/envs/bootstrap/variables.tf`)
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `aws_region` | `string` | *(required)* | AWS region where the state bucket resides (e.g., `us-east-1`). |
| `state_bucket_name` | `string` | *(required)* | Globally unique S3 bucket name for Terraform state (validated by `guarded-s3-bucket`; avoid embedding raw account IDs in tracked files). |
| `kms_key_arn` | `string` | `""` (`nullable = false`) | Optional customer-managed KMS key ARN; empty defaults to AWS-managed `aws/s3` with S3 Bucket Keys. |
| `noncurrent_version_expiration_days` | `number` | `90` (`nullable = false`) | Retention window (in days) for historical state file versions (`>= 1` or `0` to retain indefinitely). |
| `owner` | `string` | `"platform-engineering"` (`nullable = false`) | Owner tag applied via provider `default_tags`. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional tags merged with provider `default_tags`. |

### Module Wiring (`infra/envs/bootstrap/main.tf`)
- Single module block `module "tfstate_bucket"` pointing to `source = "../../modules/guarded-s3-bucket"`:
  - `bucket_name = var.state_bucket_name`
  - `kms_key_arn = var.kms_key_arn`
  - `enable_versioning = true` *(hardcoded `true` — state recovery requires S3 versioning)*
  - `force_destroy = false` *(hardcoded `false` — prevents accidental deletion of active state)*
  - `abort_incomplete_multipart_upload_days = 7`
  - `noncurrent_version_expiration_days = var.noncurrent_version_expiration_days`
  - `tags = var.tags`

### Partial Backend Blocks (`versions.tf`)
- **`infra/envs/bootstrap/versions.tf`** *(uncommented/added in Step 2 of bootstrap)*:
  ```hcl
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
  ```
- **`infra/envs/dev/versions.tf`**:
  ```hcl
  backend "s3" {
    key          = "dev/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
  ```
- **Local gitignored `backend.tfbackend`** *(copied from `backend.tfbackend.example` in each env)*:
  ```hcl
  bucket = "<globally-unique-tfstate-bucket-name>"
  region = "us-east-1"
  ```

### Outputs (`infra/envs/bootstrap/outputs.tf`)
- `state_bucket_id` — Name/ID of the Terraform state S3 bucket.
- `state_bucket_arn` — ARN of the Terraform state S3 bucket (needed in Phase 4 for least-privilege CI IAM policy scoping).
- `state_bucket_regional_domain_name` — Regional domain name of the state bucket.

## Step-by-Step Bootstrap & Migration Runbook (Local Admin Workstation)

### Prerequisites
1. Verify `terraform version` is `>= 1.10.0` (`~> 1.10`).
2. Refresh AWS credentials in your shell:
   ```bash
   unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION
   aws sts get-caller-identity || aws login
   eval "$(aws configure export-credentials --format env)"
   ```

### Step 1: Create the State Bucket (`infra/envs/bootstrap` — Initial Local State)
1. Author `infra/envs/bootstrap/{versions,variables,main,outputs}.tf` **without** the `backend "s3"` block initially (so Terraform starts with local state).
2. Copy `terraform.tfvars.example` to `terraform.tfvars` (gitignored) and set `aws_region` and a globally unique `state_bucket_name`.
3. Run:
   ```bash
   terraform -chdir=infra/envs/bootstrap init
   terraform -chdir=infra/envs/bootstrap plan -out=bootstrap.tfplan
   terraform -chdir=infra/envs/bootstrap apply bootstrap.tfplan
   rm -f infra/envs/bootstrap/bootstrap.tfplan
   ```
4. Confirm outputs (`terraform -chdir=infra/envs/bootstrap output`) and verify the bucket exists in S3 with versioning, SSE-KMS, Public Access Block, and TLS-only policy active.

### Step 2: Migrate `bootstrap` State into S3 (`bootstrap/terraform.tfstate`)
1. Add the `backend "s3"` block (`key = "bootstrap/terraform.tfstate"`, `encrypt = true`, `use_lockfile = true`) to `infra/envs/bootstrap/versions.tf`.
2. Copy `backend.tfbackend.example` to `backend.tfbackend` (gitignored) with your new bucket name and region.
3. Back up local state before migrating, then migrate:
   ```bash
   cp infra/envs/bootstrap/terraform.tfstate /tmp/bootstrap.tfstate.pre-migration.bak
   terraform -chdir=infra/envs/bootstrap init -backend-config=backend.tfbackend -migrate-state
   ```
   Confirm `yes` when prompted to copy existing state to the new `s3` backend.
4. Verify zero drift and verify the state object in S3:
   ```bash
   terraform -chdir=infra/envs/bootstrap state list
   terraform -chdir=infra/envs/bootstrap plan
   aws s3 ls "s3://<your-state-bucket>/bootstrap/"
   ```
5. Once confirmed, securely remove local state copies (`infra/envs/bootstrap/terraform.tfstate*` and `/tmp/bootstrap.tfstate.pre-migration.bak`).

### Step 3: Migrate `dev` Live State into S3 (`dev/terraform.tfstate`)
1. Update `infra/envs/dev/versions.tf` (`required_version = "~> 1.10"` + `backend "s3"` with `key = "dev/terraform.tfstate"`, `encrypt = true`, `use_lockfile = true`).
2. Copy `infra/envs/dev/backend.tfbackend.example` to `infra/envs/dev/backend.tfbackend` (gitignored) with the same state bucket name and region.
3. Back up `dev`'s existing local state (tracking the live GitHub OIDC provider & IAM role), record current resource addresses, and migrate:
   ```bash
   terraform -chdir=infra/envs/dev state list
   cp infra/envs/dev/terraform.tfstate /tmp/dev.tfstate.pre-migration.bak
   terraform -chdir=infra/envs/dev init -backend-config=backend.tfbackend -migrate-state
   ```
4. Verify exact resource parity, zero drift, and S3 object presence:
   ```bash
   terraform -chdir=infra/envs/dev state list
   terraform -chdir=infra/envs/dev plan
   aws s3 ls "s3://<your-state-bucket>/dev/"
   ```
   Expected `plan` output: **`No changes. Your infrastructure matches the configuration.`**
5. Once confirmed, remove local `infra/envs/dev/terraform.tfstate*` and `/tmp/dev.tfstate.pre-migration.bak`.

## Invariants
- No hardcoded real S3 bucket names, AWS account IDs, or credentials in tracked files (`*.tfbackend` and `*.tfvars` are gitignored; only `*.example` templates with placeholders are committed).
- Both `infra/envs/bootstrap` and `infra/envs/dev` enforce `encrypt = true` and `use_lockfile = true` in `backend "s3"`, with distinct non-overlapping keys (`bootstrap/terraform.tfstate` vs `dev/terraform.tfstate`).
- No DynamoDB table is provisioned or referenced (`dynamodb_table` is not used).
- The state bucket is created exclusively through `infra/modules/guarded-s3-bucket` with `enable_versioning = true` and `force_destroy = false`.
- `infra/envs/bootstrap` and `infra/envs/dev` pin `required_version = "~> 1.10"` and `hashicorp/aws = "~> 5.0"`, and apply standard `default_tags` (`Project`, `Environment`, `ManagedBy = "terraform"`, `Owner`).
- `python3 scripts/verify.py` (including automatic discovery of `infra/envs/bootstrap` and `infra/envs/dev` via `terraform init -backend=false` + `terraform validate`, `terraform fmt -check`, `checkov`, `pytest`, secret scan, and ADR index check) passes cleanly with zero AWS credentials.

## Teardown & Rollback Steps
- **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/remote-terraform-state-spec`.
- **To roll back a state migration to local state (before deleting the S3 bucket):**
  1. Remove the `backend "s3"` block from the environment's `versions.tf`.
  2. Run `terraform -chdir=infra/envs/<env> init -migrate-state` and confirm copying remote state back to local `terraform.tfstate`.
  3. Verify `terraform -chdir=infra/envs/<env> state list` and `terraform -chdir=infra/envs/<env> plan` show `No changes`.
- **To tear down the state bucket itself:** Ensure all workload environments (`dev`, etc.) have migrated off S3 (or been destroyed), migrate `bootstrap` back to local state, empty all S3 object versions and delete markers (required because `force_destroy = false`), run `terraform -chdir=infra/envs/bootstrap plan -destroy -out=destroy.tfplan`, inspect, and apply.
