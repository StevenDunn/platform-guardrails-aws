# Change Plan: `guarded-vpc` & `guarded-security-group` Automated Tests

## Goal
Add offline native Terraform `mock_provider "aws"` unit tests for both `infra/modules/guarded-vpc/` (8 tests) and `infra/modules/guarded-security-group/` (10 tests), plus a Python contract test suite (`tests/test_guarded_networking_contract.py`) enforcing all `ADR-0008` and CIS 5.1–5.4 invariants—bridged automatically into `scripts/verify.py` via `pytest`.

## Target Files
- `specs/changes/guarded-vpc-and-sg-tests.md` (add — this change plan)
- `infra/modules/guarded-vpc/tests/guarded_vpc.tftest.hcl` (add — 8 offline native Terraform unit tests covering `$0` defaults, single-NAT + Interface Endpoints + S3 Flow Logs, HA per-AZ NAT, and 5 validation failure cases)
- `infra/modules/guarded-security-group/tests/guarded_security_group.tftest.hcl` (add — 10 offline native Terraform unit tests covering SG-to-SG + prefix-list egress, explicit web opt-in, and 8 fail-closed validation rejection cases)
- `tests/test_guarded_networking_contract.py` (add — static guardrail assertions, `ADR-0008` & `SECURITY_CONTROLS.md` checks, and `terraform test` bridges for both modules)
- `infra/modules/guarded-security-group/variables.tf` (fix — use short-circuiting ternary guards before port comparisons and `contains()` when `from_port`/`to_port` are `null`, caught by `rejects_public_all_protocols`)

## Invariants
- `guarded-vpc` hardcodes `map_public_ip_on_launch = false`, locks down `aws_default_security_group.default`, defaults paid toggles (`enable_nat_gateway`, `interface_endpoints`, `enable_flow_logs`) to `false` / `[]`, and validates multi-AZ/CIDR/flow-log inputs.
- `guarded-security-group` enforces fail-closed public ingress defaults, blocks `0.0.0.0/0` and `::/0` on management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`) and `-1`, and omits implicit allow-all egress.
- Both `.tftest.hcl` suites execute 100% offline via `mock_provider "aws"` with zero AWS API calls.
- `python3 scripts/verify.py` passes cleanly without modifying Copier-managed harness files.

## Rollback Steps
1. Delete the test files and `specs/changes/guarded-vpc-and-sg-tests.md` (or close the draft PR without merging).
2. Locally, switch back to `main` (`git checkout main`) and delete `test/guarded-vpc-and-sg-tests`.
