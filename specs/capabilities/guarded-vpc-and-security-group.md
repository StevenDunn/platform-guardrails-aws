# Capability Baseline: Guarded 3-Tier VPC (`guarded-vpc`) & Fail-Closed Security Group (`guarded-security-group`)

- **Status:** Active (merged on `main`; `$0.00/month` live idle cost with paid networking toggles off)
- **Related ADRs:** [ADR-0001](../../docs/adr/ADR-0001-harness.md), [ADR-0008](../../docs/adr/ADR-0008-guarded-vpc-and-security-group.md)
- **CIS Matrix:** [docs/SECURITY_CONTROLS.md](../../docs/SECURITY_CONTROLS.md) (CIS 5.1–5.4)
- **Implementation:**
  - Reusable VPC module: `infra/modules/guarded-vpc/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)
  - Reusable Security Group module: `infra/modules/guarded-security-group/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`)

## Purpose
Provide a reusable, CIS-aligned 3-tier AWS networking foundation (`public`, `private_app`, `private_data`) and fail-closed standalone Security Group module that eliminate public exposure on management/data ports and maintain a `$0.00/month` idle AWS footprint until paid egress/endpoint features are explicitly enabled.

## Module 1: `infra/modules/guarded-vpc/`

### Always-On `$0.00/month` Guardrails
- **3-Tier Multi-AZ Subnets (≥ 2 distinct AZs):** `public`, `private_app`, and `private_data`, all hardcoding `map_public_ip_on_launch = false` (`CKV_AWS_130`). `private_data` has zero internet or NAT route.
- **CIS 5.4 Default SG Lockdown:** Adopts `aws_default_security_group.default` with zero ingress and zero egress rules (`CKV2_AWS_12`).
- **DNS & Gateway VPC Endpoints:** Enables VPC DNS support/hostnames and attaches free S3 (`enable_s3_gateway_endpoint = true`) and DynamoDB (`enable_dynamodb_gateway_endpoint = true`) Gateway VPC Endpoints to all private route tables.
- **DB Subnet Group:** Optionally provisions a free `aws_db_subnet_group` (`create_db_subnet_group = true`) spanning `private_data` subnets for Multi-AZ relational databases.

### Paid Networking Toggles (ALL Off by Default for `$0.00/month` Idle Cost)
- `enable_nat_gateway = false` (supports `single_nat_gateway = true` cost-capped or `false` per-AZ HA when enabled)
- `interface_endpoints = []` (provisions private-DNS Interface VPC Endpoints in `private_app` subnets with a VPC-CIDR-scoped HTTPS-443 SG when populated)
- `enable_flow_logs = false` (supports `s3` or `cloud-watch-logs` destinations when enabled)

### Standardized Outputs
`vpc_id`, `vpc_cidr_block`, `public_subnet_ids`, `private_app_subnet_ids`, `private_data_subnet_ids`, `public_route_table_id`, `private_app_route_table_ids`, `private_data_route_table_id`, `db_subnet_group_name`, `s3_gateway_endpoint_id`, `dynamodb_gateway_endpoint_id`, and `interface_endpoint_ids`.

### Environment CIDR Convention
Non-overlapping `/16` allocations across isolated member accounts: `dev` (`10.10.0.0/16`), `staging` (`10.20.0.0/16`), `prod` (`10.30.0.0/16`), and `preview` (`10.40.0.0/16`).

## Module 2: `infra/modules/guarded-security-group/`
- Uses standalone `aws_vpc_security_group_ingress_rule` and `aws_vpc_security_group_egress_rule` resources (`for_each` keyed by rule name) with `revoke_rules_on_delete = true`.
- Supports CIDR (`cidr_ipv4`, `cidr_ipv6`), SG-to-SG (`referenced_security_group_id`), and AWS prefix-list (`prefix_list_id`) sources/destinations, requiring a non-empty `description` (`CKV_AWS_23`) and exactly one source/destination per rule.
- **Fail-Closed Public Ingress Validation (CIS 5.1–5.3):**
  - Default `allow_public_web_ingress = false` rejects `0.0.0.0/0` and `::/0` on **all** ports.
  - Even when `allow_public_web_ingress = true`, public CIDRs are permitted **exclusively** on TCP port `80` or `443` and are **unconditionally rejected** on `ip_protocol = "-1"` or any range overlapping management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`).
- **Explicit Egress Only:** Zero implicit allow-all egress rules.
- Carries one narrow inline skip (`CKV2_AWS_5`) on `aws_security_group.this` because attachment occurs in calling workload modules/environments.
