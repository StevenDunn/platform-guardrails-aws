# ADR-0008: Guarded 3-Tier VPC (`guarded-vpc`) & Fail-Closed Security Group (`guarded-security-group`) Modules

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Steven Dunn

## Context
Every isolated workload environment (`dev`, `staging`, `prod`, and ephemeral `preview`) requires a hardened AWS networking foundation that enforces CIS AWS Foundations Benchmark v3.0 networking controls (5.1–5.4) while remaining **$0.00/month** at rest and providing clean, refactor-free seams for downstream projects:

- **ECS Fargate & Canary ALB workloads (Project 1.2):** Need public subnets (for future ALB weighted target groups) and private application subnets (for Fargate tasks with zero public IP).
- **Observability & microservices (Project 1.3):** Need security-group-to-security-group ingress rules (ALB → API → Worker, App → OTel Collector/Prometheus/Loki/Tempo) without wide CIDR allowances.
- **PostgreSQL Multi-AZ & Redis operations (Project 1.4):** Require isolated private data subnets spanning at least 2 AZs plus an `aws_db_subnet_group`, and strict blocking of public ingress on database/cache ports (`5432`, `6379`, `3306`, `27017`).

Conversely, traditional "enterprise VPC" templates provision always-on NAT Gateways (~$32.85/month each) and Interface VPC Endpoints (~$7.30/endpoint/AZ/month), which would violate our hard `$0.00/month` idle cost guardrail across 3–4 environments.

## Decision
Implement two composable, reusable networking modules under `infra/modules/` pinned to Terraform `~> 1.9` and `hashicorp/aws ~> 5.0`:

1. **Reusable `infra/modules/guarded-vpc/` Module (3-Tier Multi-AZ, `$0.00/month` Default):**
   - **3-Tier Subnet Layout (≥ 2 AZs):**
     - `public` subnets (for future ALB/NAT when opted in), `private_app` subnets (for Fargate/compute), and `private_data` subnets (isolated DB/cache tier with zero internet route).
     - Hardcode `map_public_ip_on_launch = false` on **all** subnets (including `public` subnets; satisfies `CKV_AWS_130` — ALBs allocate their own ENI IPs).
     - Optionally create `aws_db_subnet_group` across `private_data` subnets (`create_db_subnet_group = true` by default; `$0.00/month`) so future RDS Multi-AZ deployments plug straight into the VPC without re-IPing.
   - **CIS 5.4 — Locked-Down Default Security Group:**
     - Adopt `aws_default_security_group.default` with **zero** ingress and **zero** egress rules (`CKV2_AWS_12`), preventing accidental use of AWS's permissive default SG.
   - **Free Gateway VPC Endpoints (`$0.00/month`):**
     - Enable `s3` (`enable_s3_gateway_endpoint = true`) and `dynamodb` (`enable_dynamodb_gateway_endpoint = true`) Gateway VPC Endpoints attached to `private_app` and `private_data` route tables for private AWS storage/API routing at `$0.00/month`.
   - **Cost-Guarded Paid Networking Toggles (ALL off by default for `$0.00/month` idle cost; verified both on and off in offline `terraform test`):**
     - `enable_nat_gateway = false` (avoids $32.85+/mo idle NAT Gateway; supports `single_nat_gateway = true` or per-AZ HA NAT when enabled).
     - `interface_endpoints = []` (avoids ~$7.30/endpoint/AZ/mo; accepts service short names such as `["ecr.api", "ecr.dkr", "logs", "sts"]` and provisions private-DNS Interface Endpoints in `private_app` subnets with a VPC-CIDR-scoped HTTPS-443 security group when populated).
     - `enable_flow_logs = false` (supports opt-in `s3` or `cloud-watch-logs` VPC Flow Logs via `flow_log_destination_arn` when enabled; carries a narrow `ADR-0008` Checkov skip for `CKV2_AWS_11` only if Checkov cannot resolve the conditional toggle statically).
   - **Standardized Foundation Outputs:** `vpc_id`, `vpc_cidr_block`, `public_subnet_ids`, `private_app_subnet_ids`, `private_data_subnet_ids`, `public_route_table_id`, `private_app_route_table_ids`, `private_data_route_table_id`, `db_subnet_group_name`, `s3_gateway_endpoint_id`, `dynamodb_gateway_endpoint_id`, and `interface_endpoint_ids`.
   - **Environment CIDR Convention (for Phase 7a & Phase 8):** Non-overlapping `/16` blocks per account: `dev` (`10.10.0.0/16`), `staging` (`10.20.0.0/16`), `prod` (`10.30.0.0/16`), and `preview` (`10.40.0.0/16`).

2. **Reusable `infra/modules/guarded-security-group/` Module (Fail-Closed Standalone Rules):**
   - Use modern standalone `aws_vpc_security_group_ingress_rule` and `aws_vpc_security_group_egress_rule` resources (`for_each` keyed by rule name) with `revoke_rules_on_delete = true` rather than inline `ingress`/`egress` blocks.
   - **First-Class SG-to-SG & Prefix-List Support:** Every ingress/egress rule requires a non-empty `description` (`CKV_AWS_23`) and exactly one source/destination (`cidr_ipv4`, `cidr_ipv6`, `referenced_security_group_id`, or `prefix_list_id`).
   - **Fail-Closed Public Ingress Guardrail (CIS 5.1–5.3):**
     - By default (`allow_public_web_ingress = false`), **zero** ingress rules may specify `0.0.0.0/0` or `::/0` on **any** port.
     - Even when a caller explicitly opts in with `allow_public_web_ingress = true` (e.g. for a future public ALB), public CIDRs (`0.0.0.0/0` / `::/0`) are permitted **exclusively** on TCP ports `80` and `443`—and are **always** rejected on `ip_protocol = "-1"` or any port range overlapping restricted management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`).
   - **Explicit Egress Only:** Never attach an implicit allow-all `0.0.0.0/0` egress rule; callers declare explicit egress rules.

## Consequences
- **Positive:**
  - True `$0.00/month` idle networking foundation across all accounts while still validating and unit-testing NAT Gateways, Interface VPC Endpoints, and VPC Flow Logs offline.
  - 3-tier subnets + DB subnet group + SG-to-SG rules make Projects 1.2 (ALB/Fargate), 1.3 (OTel), and 1.4 (RDS Multi-AZ) plug-and-play without re-architecting VPCs.
  - Compile-time / plan-time Terraform validations block public SSH, RDP, Postgres, Redis, MySQL, and MongoDB exposure before any plan can even succeed.
- **Negative:**
  - Private subnets do not have outbound internet access while `enable_nat_gateway = false` (private AWS S3/DynamoDB access works via free Gateway Endpoints; workloads needing outbound internet or private ECR/Logs APIs will explicitly toggle NAT or Interface Endpoints during active tests/previews).
- **Alternatives Rejected:**
  - *Using community `terraform-aws-modules/vpc/aws`:* Large third-party wrapper obscures pedagogical learning of AWS VPC primitives, weakens direct Checkov/unit-test control, and drifts outside our opinionated `AGENTS.md` contract.
  - *2-tier VPC (public + private only):* Forces mixing compute and database subnets or rebuilding the VPC later for Project 1.4's isolated RDS Multi-AZ subnet group.
  - *Inline `ingress`/`egress` blocks inside `aws_security_group`:* Deprecated pattern in Terraform AWS provider v5 that causes rule clobbering and harder per-rule validation.
