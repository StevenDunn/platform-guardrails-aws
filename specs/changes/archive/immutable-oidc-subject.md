# Change Plan: Immutable GitHub OIDC Subject Support

## Goal
Extend `infra/modules/github-oidc-role` and `infra/envs/dev` to support GitHub's immutable OIDC subject claims (`repo:<org>@<org_id>/<repo>@<repo_id>:<claim>`) via optional `github_org_id` and `github_repo_id` variables, per `ADR-0002`.

## Target Files
- `docs/adr/ADR-0002-immutable-oidc-subjects.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0002)
- `specs/changes/immutable-oidc-subject.md` (add — this change plan)
- `infra/modules/github-oidc-role/variables.tf` (edit — add validated optional `github_org_id` and `github_repo_id`; scope `allowed_subs` validation to `local.repo_sub_prefix`)
- `infra/modules/github-oidc-role/main.tf` (edit — compute `local.repo_sub_prefix` and build `default_subs` from it)
- `infra/envs/dev/variables.tf` (edit — add optional `github_org_id` and `github_repo_id` variables)
- `infra/envs/dev/main.tf` (edit — pass `github_org_id` and `github_repo_id` into `module.github_oidc_role`)

## Invariants
- `github_org_id` and `github_repo_id` must either both be empty/null or both be numeric strings (`^[0-9]+$`).
- When both IDs are set, `default_subs` emits `repo:<org>@<org_id>/<repo>@<repo_id>:ref:refs/heads/main` and `...:pull_request`.
- When both IDs are omitted, behavior is identical to classic `repo:<org>/<repo>:...`.
- No numeric owner/repo IDs or AWS account IDs are hardcoded in tracked files.
- `python3 scripts/verify.py` (secret scan, JSON check, ADR index, `terraform fmt -check`, `terraform init`, `terraform validate`, `checkov`) passes cleanly.

## Rollback Steps
1. Revert the commit or close the draft pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `feat/immutable-oidc-subject`.
