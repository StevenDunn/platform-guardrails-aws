# ADR-0002: Support Immutable GitHub OIDC Subject Claims

- **Status:** Accepted
- **Date:** 2026-12-17
- **Deciders:** Steven Dunn

## Context
GitHub Actions supports immutable OIDC subject claims (`use_immutable_subject: true`), which embed the numeric owner ID and repository ID into the JWT `sub` claim (`repo:<org>@<org_id>/<repo>@<repo_id>:<claim>`) instead of using mutable owner/repo names alone (`repo:<org>/<repo>:<claim>`). When enabled on a repository, AWS IAM role trust policies expecting the classic `repo:<org>/<repo>:*` format reject `sts:AssumeRoleWithWebIdentity`.

## Decision
1. Extend `infra/modules/github-oidc-role` with optional `github_org_id` and `github_repo_id` variables (validated as numeric strings that must be provided together or both omitted).
2. When both IDs are provided, construct the trust-policy subject prefix as `repo:<github_org>@<github_org_id>/<github_repo>@<github_repo_id>:` for both `default_subs` and `allowed_subs` validation.
3. When both IDs are omitted, retain backward compatibility with the classic `repo:<github_org>/<github_repo>:` prefix.

## Consequences
- **Positive:** Protects AWS IAM roles against repository/organization rename or transfer ("repo-jacking") attacks while remaining compatible with repositories that still use classic OIDC subject claims.
- **Negative:** Callers using immutable OIDC subjects must supply their numeric GitHub owner and repository IDs in `.tfvars` (never hardcoded in the repository).
- **Alternatives Rejected:**
  - *Disabling `use_immutable_subject` on GitHub:* Weakens trust-policy security against org/repo rename attacks.
  - *Matching `repo:<org>*/<repo>*:...` with wildcards:* Overly broad and undermines the least-privilege intent of immutable subject pinning.
