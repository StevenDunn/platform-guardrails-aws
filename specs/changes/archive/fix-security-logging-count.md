# Change Plan: Fix Unknown `count` on Fresh `infra/envs/security` Plan

## Goal
Pass the plan-known `var.access_logs_bucket_name` (instead of `aws_s3_bucket.central_access_logs.id`, which is unknown before initial apply) into `module.security_baseline.logging_target_bucket` in `infra/envs/security/main.tf` so `guarded-s3-bucket`'s `count = var.logging_target_bucket != "" ? 1 : 0` evaluates cleanly on a fresh `terraform plan` without `-target`.

## Target Files
- `specs/changes/fix-security-logging-count.md` (add — this change plan)
- `infra/envs/security/main.tf` (edit — use `var.access_logs_bucket_name` for `logging_target_bucket`; keep `depends_on = [aws_s3_bucket_policy.central_access_logs]`)

## Invariants
- `module.security_baseline` still depends on `aws_s3_bucket_policy.central_access_logs` (which depends on `aws_s3_bucket.central_access_logs`), preserving creation order.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Revert the commit or close the draft PR without merging.
2. Switch back to `main` and delete `fix/security-logging-count`.
