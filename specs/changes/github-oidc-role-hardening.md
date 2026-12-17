# Change Plan: `github-oidc-role` & `dev` Validation and Guardrail Fixes

## Goal
Fix plan-time validation and null-handling bugs in `infra/modules/github-oidc-role`, align provider constraints and `default_tags` with `skills/terraform-guardrails/SKILL.md`, enforce `allowed_subs` scoping validation for `StringLike`, and clean up minor module hygiene issues.

## Target Files
- `specs/changes/github-oidc-role-hardening.md` (add — this change plan)
- `infra/modules/github-oidc-role/versions.tf` (edit — pin AWS provider with pessimistic constraint `~> 5.0`)
- `infra/modules/github-oidc-role/variables.tf` (edit — fix `max_session_duration >= 3600`, add `nullable = false` on `existing_oidc_provider_arn`, `allowed_subs`, and `inline_policy_json`, type/describe `tags`, add `allowed_subs` scoping validation, fix `least-privilege` typo, and move `locals` block to `main.tf`)
- `infra/modules/github-oidc-role/main.tf` (edit — place moved `locals` block at top of file)
- `infra/envs/dev/versions.tf` (edit — add standard `default_tags` on `provider "aws"` while preserving pessimistic version constraints)
- `infra/envs/dev/variables.tf` (edit — add `owner` variable with sensible default for `default_tags`)

## Invariants
- `max_session_duration` accepts the AWS minimum of `3600` seconds through `43200` seconds.
- Passing `null` from root environments (`infra/envs/dev`) for `existing_oidc_provider_arn`, `allowed_subs`, or `inline_policy_json` cleanly falls back to module defaults (`""` / `[]`) without runtime `length(null)` errors.
- `allowed_subs` rejects bare wildcards (`*`, `:*`) and claims outside `repo:<github_org>/<github_repo>:`.
- Both module and `dev` environment use pessimistic constraints (`~>`) matching `skills/terraform-guardrails/SKILL.md` (no changes needed to `SKILL.md`).
- `python3 scripts/verify.py` (secret scan, JSON config validation, ADR check, `terraform fmt -check`, `terraform init -backend=false`, `terraform validate`, and `checkov`) passes cleanly.

## Rollback Steps
1. Revert the commit or close the draft pull request without merging.
2. Locally, switch back to `main` (`git checkout main`) and delete `fix/github-oidc-role-hardening`.
