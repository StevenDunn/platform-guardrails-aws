# Change Plan: Living Architecture Map (`docs/ARCHITECTURE.md`) & Capability Index (`specs/capabilities/INDEX.md`)

- **Slug:** `architecture-and-capability-index`
- **ADR:** Conforms to [ADR-0001](../../docs/adr/ADR-0001-harness.md) and `AGENTS.md` Rule 8 (Phase 4 Living Baseline); no new repo-level ADR required.
- **Target Harness Version:** `agent-harness` `v0.12.0`

## Goal
Create the repository's living architecture map (`docs/ARCHITECTURE.md`) documenting system boundaries, AWS multi-account landing zone topology, Terraform environment/module layout, and CI/CD verification flows, together with `specs/capabilities/INDEX.md` indexing all living capability baselines under `specs/capabilities/`.

## Target Files by Phase
- **Phase 1 — Preamble:**
  - `specs/changes/architecture-and-capability-index.md`
- **Phase 2 — Implementation + File/Function-Scoped Tests:**
  - `docs/ARCHITECTURE.md` (living system architecture map covering multi-account AWS topology, Terraform root/module boundaries, CI/CD & verification pipelines, and security/FinOps guardrails)
  - `tests/test_architecture_and_capabilities.py` (unit contract test verifying `docs/ARCHITECTURE.md` exists with required sections and all internal relative Markdown links resolve to existing files)
- **Phase 3 — Higher-Scope Tests:**
  - **N/A** — Architecture map and capability index completeness are pure static structural documentation contracts verified deterministically in Phase 2. Explicit approval of this N/A is requested in Phase 1.
- **Phase 4 — Contracts & Living Baseline:**
  - `specs/capabilities/INDEX.md` (index linking every capability baseline in `specs/capabilities/`)
  - Archive `specs/changes/architecture-and-capability-index.md` -> `specs/changes/archive/architecture-and-capability-index.md`

## Invariants
1. `docs/ARCHITECTURE.md` accurately reflects the repository's actual `infra/envs/*` roots, `infra/modules/*` modules, and `.github/workflows/*` pipelines with zero hardcoded personal usernames, account IDs, or secrets.
2. Every Markdown link in `docs/ARCHITECTURE.md` and `specs/capabilities/INDEX.md` resolves to a real repository file.
3. Every capability document in `specs/capabilities/*.md` (excluding `INDEX.md`) is listed in `specs/capabilities/INDEX.md`.

## Rollback Steps
1. Revert the Phase 2–4 commits via `git revert <sha>`.
2. Run `python3 scripts/verify.py` to confirm all gates pass.
