# Change Plan: Reusable `guarded-vpc` & `guarded-security-group` Modules (Phase 6a)

## Goal
Implement two reusable, `$0.00/month`-idle AWS networking guardrail modules—`infra/modules/guarded-vpc/` (3-tier multi-AZ VPC, locked-down default SG, free S3/DynamoDB Gateway Endpoints, DB subnet group, and off-by-default NAT/Interface-Endpoint/Flow-Log toggles) and `infra/modules/guarded-security-group/` (standalone rules with SG-to-SG support and plan-time blocking of public ingress on management/data ports)—per `ADR-0008`, and update `docs/SECURITY_CONTROLS.md` with CIS 5.1–5.4 mappings.

*(This PR delivers ADR-0008 and this change plan only. Module `.tf` files, `SECURITY_CONTROLS.md` updates, capability baseline docs, and automated unit/contract tests will follow in subsequent PRs.)*

## Target Files

### This PR (ADR + Change Plan)
- `docs/adr/ADR-0008-guarded-vpc-and-security-group.md` (add — architectural decision record)
- `docs/adr/INDEX.md` (edit — register ADR-0008)
- `specs/changes/guarded-vpc-and-security-group.md` (add — this change plan)

### Planned Implementation PR
- `infra/modules/guarded-vpc/{versions,variables,main,outputs}.tf` (planned — 3-tier subnets, IGW, route tables, locked-down default SG, optional DB subnet group, free S3/DynamoDB Gateway Endpoints, off-by-default NAT Gateways, Interface Endpoints, and VPC Flow Logs)
- `infra/modules/guarded-security-group/{versions,variables,main,outputs}.tf` (planned — standalone ingress/egress rules, strict CIDR/port validation, SG-to-SG & prefix-list support, `revoke_rules_on_delete = true`)
- `docs/SECURITY_CONTROLS.md` (planned edit — move CIS 5.1–5.4 from planned to implemented)

### Planned Follow-up PRs (Docs & Automated Tests)
- `specs/capabilities/guarded-vpc-and-security-group.md` (planned — living capability baseline)
- `infra/modules/guarded-vpc/tests/guarded_vpc.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests covering `$0` defaults, NAT/Interface-Endpoints/Flow-Logs enabled, and validations)
- `infra/modules/guarded-security-group/tests/guarded_security_group.tftest.hcl` (planned — offline `mock_provider "aws"` unit tests covering SG-to-SG rules, prefix-list egress, explicit web opt-in, and rejection of `0.0.0.0/0` / `::/0` on `22`, `3389`, `5432`, `6379`, `3306`, `27017`, `-1`, and default-blocked web ports)
- `tests/test_guarded_networking_contract.py` (planned — static guardrail assertions, `ADR-0008` check, and `terraform test` bridges for both modules)

## Planned Interfaces

### Module 1: `infra/modules/guarded-vpc/`
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `name_prefix` | `string` | *(required)* | Lowercase alphanumeric/hyphen prefix (`3..37` chars). |
| `vpc_cidr` | `string` | *(required)* | Valid IPv4 CIDR block (`can(cidrhost(var.vpc_cidr, 0))`). |
| `availability_zones` | `list(string)` | *(required)* | At least 2 distinct AZs (`length >= 2`). |
| `public_subnet_cidrs` | `list(string)` | *(required)* | Valid CIDRs; length must equal `length(var.availability_zones)`. |
| `private_app_subnet_cidrs` | `list(string)` | *(required)* | Valid CIDRs; length must equal `length(var.availability_zones)`. |
| `private_data_subnet_cidrs` | `list(string)` | *(required)* | Valid CIDRs; length must equal `length(var.availability_zones)`. |
| `create_db_subnet_group` | `bool` | `true` (`nullable = false`) | Creates `$0` `aws_db_subnet_group` spanning `private_data` subnets for Multi-AZ relational databases. |
| `enable_s3_gateway_endpoint` | `bool` | `true` (`nullable = false`) | Creates `$0` S3 Gateway VPC Endpoint on private route tables. |
| `enable_dynamodb_gateway_endpoint` | `bool` | `true` (`nullable = false`) | Creates `$0` DynamoDB Gateway VPC Endpoint on private route tables. |
| `enable_nat_gateway` | `bool` | `false` (`nullable = false`) | Paid toggle (~$32.85/mo each): provisions EIP + NAT Gateway + private app default route when `true`. |
| `single_nat_gateway` | `bool` | `true` (`nullable = false`) | When `enable_nat_gateway = true`, provisions 1 NAT Gateway (cost-capped) vs 1 per AZ (HA). |
| `interface_endpoints` | `set(string)` | `[]` (`nullable = false`) | Paid toggle (~$7.30/endpoint/AZ/mo): service short names (e.g. `ecr.api`, `ecr.dkr`, `logs`, `sts`, `ssm`). |
| `enable_flow_logs` | `bool` | `false` (`nullable = false`) | Optional VPC Flow Logs toggle (requires `flow_log_destination_arn` when `true`). |
| `flow_log_destination_type` | `string` | `"s3"` (`nullable = false`) | `"s3"` or `"cloud-watch-logs"`. |
| `flow_log_destination_arn` | `string` | `""` (`nullable = false`) | Target S3 bucket ARN or CloudWatch Log Group ARN when `enable_flow_logs = true`. |
| `flow_log_iam_role_arn` | `string` | `""` (`nullable = false`) | Required IAM role ARN when `flow_log_destination_type = "cloud-watch-logs"` and `enable_flow_logs = true`. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

- **Outputs:** `vpc_id`, `vpc_cidr_block`, `public_subnet_ids`, `private_app_subnet_ids`, `private_data_subnet_ids`, `public_route_table_id`, `private_app_route_table_ids`, `private_data_route_table_id`, `db_subnet_group_name`, `s3_gateway_endpoint_id`, `dynamodb_gateway_endpoint_id`, `interface_endpoint_ids`.

### Module 2: `infra/modules/guarded-security-group/`
| Variable | Type | Default | Validation / Notes |
| :--- | :--- | :--- | :--- |
| `name` | `string` | *(required)* | Security group name (`3..64` chars). |
| `description` | `string` | *(required)* | Non-empty security group description (`CKV_AWS_23`). |
| `vpc_id` | `string` | *(required)* | Valid VPC ID (`^vpc-[0-9a-f]+$`). |
| `allow_public_web_ingress` | `bool` | `false` (`nullable = false`) | Fail-closed default: `false` forbids `0.0.0.0/0` and `::/0` on ALL ports; `true` permits them **only** on TCP `80` or `443`. |
| `ingress_rules` | `map(object({ description = string, ip_protocol = string, from_port = optional(number), to_port = optional(number), cidr_ipv4 = optional(string), cidr_ipv6 = optional(string), referenced_security_group_id = optional(string), prefix_list_id = optional(string) }))` | `{}` (`nullable = false`) | Validated: non-empty description, exactly one source, never `0.0.0.0/0` or `::/0` on `-1` or overlapping `[22, 3389, 5432, 6379, 3306, 27017]`, and public CIDRs allowed only on TCP `80`/`443` when `allow_public_web_ingress = true`. |
| `egress_rules` | `map(object({ description = string, ip_protocol = string, from_port = optional(number), to_port = optional(number), cidr_ipv4 = optional(string), cidr_ipv6 = optional(string), referenced_security_group_id = optional(string), prefix_list_id = optional(string) }))` | `{}` (`nullable = false`) | Validated: non-empty description and exactly one destination; no implicit allow-all egress. |
| `tags` | `map(string)` | `{}` (`nullable = false`) | Additional resource tags merged with provider `default_tags`. |

- **Outputs:** `security_group_id`, `security_group_arn`, `security_group_name`.

## Invariants
- All subnets in `guarded-vpc` hardcode `map_public_ip_on_launch = false`.
- `aws_default_security_group.default` restricts all ingress and egress traffic (CIS 5.4).
- All paid networking options (`enable_nat_gateway`, `interface_endpoints`, `enable_flow_logs`) default to `false` / `[]` for **$0.00/month** live idle cost.
- `guarded-security-group` blocks `0.0.0.0/0` and `::/0` on management/data ports (`22`, `3389`, `5432`, `6379`, `3306`, `27017`) and `ip_protocol = "-1"` unconditionally, and blocks all public ingress unless `allow_public_web_ingress = true` (which permits TCP `80`/`443` only).
- Both modules pin `required_version = "~> 1.9"` and `hashicorp/aws ~> 5.0` with `nullable = false` on all optional inputs with defaults.
- `python3 scripts/verify.py` passes cleanly offline with zero AWS credentials.

## Teardown & Rollback Steps
- **For this ADR + Plan PR:** Revert the commit or close the draft PR without merging; locally switch to `main` and delete `docs/guarded-vpc-and-sg-spec`.
- **For future AWS deployments (Phase 7a/8):** Destroy dependent workloads/SGs first, then destroy VPC endpoints, subnets, DB subnet group, route tables, and VPC via `terraform plan -destroy -out=destroy.tfplan`.
