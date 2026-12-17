# ADR-0004: Remote Terraform State Backend with Native S3 Locking

- **Status:** Accepted
- **Date:** 2026-12-17
- **Deciders:** Steven Dunn

## Context
Currently, `infra/envs/dev` stores its `terraform.tfstate` locally on a developer workstation. Local state creates three structural blockers for platform engineering and Phase 4 CI automation:

1. **No CI/CD Plan Visibility:** GitHub Actions runners cannot run `terraform plan` against live infrastructure without shared access to state.
2. **No Concurrency Locking:** Multiple engineers or CI jobs cannot safely operate on the same environment without risking state corruption.
3. **Single-Workstation Risk:** Losing the local `terraform.tfstate` file forces manual `terraform import` recovery of live AWS resources.

We now have our own hardened `infra/modules/guarded-s3-bucket` module (`ADR-0003`) and CI runs Terraform `~1.10`, which introduced native S3 state locking via S3 conditional writes (`use_lockfile = true`) and deprecated DynamoDB-based locking (`dynamodb_table`).

## Decision
Provision a dedicated, isolated remote state backend using S3 native locking and partial backend configuration:

1. **Dedicated Bootstrap Root Stack (`infra/envs/bootstrap/`):**
   - Manage the Terraform state bucket in a standalone root environment under `infra/envs/bootstrap/` rather than inside `infra/envs/dev/`. This prevents circular dependencies (destroying `dev` cannot destroy its own backend) and keeps bootstrap IAM boundaries separate from workload environments.
   - Placing it under `infra/envs/` ensures `scripts/verify.py` automatically discovers and runs `terraform init -backend=false`, `terraform validate`, `terraform fmt -check`, and `checkov` on it without modifying Copier-managed harness scripts.
2. **Dogfood `infra/modules/guarded-s3-bucket`:**
   - Provision the state bucket exclusively via `module "tfstate_bucket"` sourcing `../../modules/guarded-s3-bucket` with `enable_versioning = true` (required for point-in-time state recovery) and `force_destroy = false` (prevents accidental deletion of non-empty state).
   - Inherit all `ADR-0003` guardrails: all four Public Access Block flags hardcoded `true`, `BucketOwnerEnforced`, SSE-KMS (`aws:kms` + `bucket_key_enabled = true`), TLS-only `aws:SecureTransport` deny policy, and lifecycle hygiene (7-day multipart upload abort, configurable noncurrent version retention defaulting to 90 days).
3. **Native S3 State Locking (`use_lockfile = true`, No DynamoDB):**
   - Configure `backend "s3"` with `use_lockfile = true` and `encrypt = true`, avoiding a legacy DynamoDB lock table.
   - Bump root environment constraints (`infra/envs/bootstrap/versions.tf` and `infra/envs/dev/versions.tf`) to `required_version = "~> 1.10"` so Terraform enforces minimum support for `use_lockfile = true`. Reusable modules under `infra/modules/` remain at `~> 1.9` since they do not declare backends.
4. **Partial Backend Configuration (`*.tfbackend`):**
   - Hard-enforce security-sensitive backend settings (`key`, `encrypt = true`, `use_lockfile = true`) directly in each root stack's `versions.tf` so static contract tests and code review can verify them.
   - Externalize environment-specific / globally unique identifiers (`bucket`, `region`) into gitignored `backend.tfbackend` files (following HashiCorp's `.tfbackend` convention), documented via committed `backend.tfbackend.example` templates and ignored via `*.tfbackend` in `.gitignore`.
   - In Phase 4 CI, GitHub Actions will pass `bucket` and `region` via `-backend-config` flags sourced from repository/environment Actions variables (`vars.TF_STATE_BUCKET`, `vars.AWS_REGION`).
5. **Per-Environment State Key Isolation & Two-Step Bootstrap Migration:**
   - Isolate each root stack under its own prefix inside the shared state bucket:
     - `bootstrap/terraform.tfstate`
     - `dev/terraform.tfstate`
     - *(future)* `prod/terraform.tfstate`
   - Bootstrap executes in two steps: first apply `infra/envs/bootstrap` with local state to create the S3 bucket, then enable `backend "s3"` (`key = "bootstrap/terraform.tfstate"`) and migrate bootstrap's state into S3 via `terraform init -backend-config=backend.tfbackend -migrate-state`.
   - Finally, enable `backend "s3"` (`key = "dev/terraform.tfstate"`) in `infra/envs/dev` and migrate `dev`'s existing live local state into S3.
   - Key-level prefix isolation ensures Phase 4 CI OIDC roles can be granted least-privilege S3 access strictly to their own environment key (`dev/terraform.tfstate` and `dev/terraform.tfstate.tflock`) without ever reading or modifying `bootstrap` or `prod` state.

## Consequences
- **Positive:**
  - Zero DynamoDB infrastructure to pay for, tag, secure, or grant IAM permissions to.
  - No globally unique bucket names, account IDs, or environment secrets hardcoded in version control.
  - `terraform init -backend=false` in CI continues to validate all root stacks offline with zero AWS credentials.
  - Dogfoods `guarded-s3-bucket` immediately for the highest-sensitivity bucket in the platform.
  - Directly unlocks Phase 4 (OIDC-authenticated `terraform plan` in GitHub Actions PRs).
- **Negative:**
  - Developers and CI must run Terraform `>= 1.10` (`~> 1.10`) to use `use_lockfile = true`.
  - Requires a one-time two-step bootstrap sequence and careful local-to-remote `-migrate-state` execution for `infra/envs/dev`.
- **Alternatives Rejected:**
  - *DynamoDB lock table (`dynamodb_table`):* Deprecated in Terraform 1.10+; adds extra resource surface, IAM permissions, and Checkov/KMS maintenance with no functional advantage over S3 conditional-write lockfiles.
  - *Managing the state bucket inside `infra/envs/dev`:* Creates a circular dependency between `dev` and its own state storage and weakens blast-radius isolation.
  - *Hardcoding the S3 bucket name in `versions.tf`:* Leaks globally unique account/environment naming into a public template-style repository and prevents reusing the config cleanly across accounts.
  - *Keeping `bootstrap` permanently on local state:* Leaves the state bucket's Terraform state vulnerable to single-workstation loss and forces manual `terraform import` on recovery.
