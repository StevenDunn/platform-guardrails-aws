# Change Plan: Remote Terraform State Capability Baseline Spec

## Goal
Document the living capability baseline for the remote Terraform state backend (`infra/envs/bootstrap/` and `infra/envs/dev/` S3 backend configuration) in `specs/capabilities/remote-terraform-state.md`, capturing its bootstrap isolation model, native S3 locking (`use_lockfile = true`), partial backend configuration (`*.tfbackend`), key layout, security invariants, and operational recovery commands (`ADR-0004`).

## Target Files
- `specs/changes/remote-terraform-state-capability.md` (add — this change plan)
- `specs/capabilities/remote-terraform-state.md` (add — living capability baseline document)

## Invariants
- Capability baseline accurately reflects the merged configuration on `main` (`infra/envs/bootstrap/`, `infra/envs/dev/versions.tf`, `.gitignore`, and `ADR-0004`).
- No real AWS account IDs, live S3 bucket names, or credentials are recorded in the spec.
- `python3 scripts/verify.py` passes cleanly.

## Rollback Steps
1. Delete `specs/capabilities/remote-terraform-state.md` and `specs/changes/remote-terraform-state-capability.md` (or close the draft pull request without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `docs/remote-terraform-state-capability`.
