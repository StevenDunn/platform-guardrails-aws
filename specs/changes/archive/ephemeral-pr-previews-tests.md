# Change Plan: Automated Contract & Unit Tests for ADR-0012 Ephemeral PR Previews

## Objective
Add offline contract and unit tests in `tests/test_ephemeral_preview_contract.py` validating `infra/envs/preview-bootstrap`, `infra/envs/preview`, `.github/workflows/preview-environment.yml`, `.github/workflows/preview-janitor.yml`, `scripts/ci/render_preview_comment.py`, and `scripts/ci/preview_janitor.py`.

## Target Files
- `specs/changes/ephemeral-pr-previews-tests.md` (this plan)
- `tests/test_ephemeral_preview_contract.py` (new test suite)

## Invariants
- All tests run offline in milliseconds with zero network or AWS dependencies.
- Least-privilege IAM boundaries (`previews/*`, `role/preview-pr-*`, `iam:PassRole` conditioned on `ecs-tasks.amazonaws.com`, zero `iam:AttachRolePolicy`) and workflow safety invariants (no `pull_request_target`, no `-auto-approve`, no `upload-artifact`, `environment: preview`, lock-safe concurrency) are verified fail-closed.

## Rollback Steps
- Revert this test commit; no infrastructure or runtime behavior is modified.
