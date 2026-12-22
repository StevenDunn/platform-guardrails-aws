#!/usr/bin/env python3
"""Deterministic auditor for `terraform show -json <tfplan>` outputs (ADR-0013)."""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any

SEVERITY_RANK = {"CRITICAL": 3, "HIGH": 2, "MEDIUM": 1}

CRITICAL_DESTRUCTIVE_TYPES = frozenset(
    {
        "aws_cloudtrail",
        "aws_db_instance",
        "aws_ecr_repository",
        "aws_iam_openid_connect_provider",
        "aws_kms_key",
        "aws_organizations_account",
        "aws_organizations_organization",
        "aws_rds_cluster",
        "aws_s3_bucket",
        "aws_vpc",
    }
)

PUBLIC_CIDRS = frozenset({"0.0.0.0/0", "::/0"})
SENSITIVE_PORTS = (22, 3389, 5432, 6379, 3306, 27017)
WEB_PORTS = frozenset({80, 443})

IAM_POLICY_TYPES = frozenset(
    {
        "aws_iam_group_policy",
        "aws_iam_policy",
        "aws_iam_role_policy",
        "aws_iam_user_policy",
        "aws_s3_bucket_policy",
    }
)

PAID_RESOURCE_TYPES: dict[str, str] = {
    "aws_alb": "Application/Network Load Balancer incurs hourly LCU/instance charges",
    "aws_config_configuration_recorder": "AWS Config incurs per-item configuration recording charges",
    "aws_db_instance": "Amazon RDS DB instance incurs hourly compute and storage charges",
    "aws_eks_cluster": "Amazon EKS control plane incurs hourly cluster charges (~$73/mo)",
    "aws_kms_key": "Customer-managed KMS key incurs $1.00/mo per key",
    "aws_lb": "Elastic Load Balancer incurs hourly charges (~$16+/mo)",
    "aws_nat_gateway": "NAT Gateway incurs hourly and per-GB charges (~$32+/mo per AZ)",
    "aws_rds_cluster": "Amazon Aurora/RDS cluster incurs hourly compute and storage charges",
    "aws_securityhub_account": "AWS Security Hub incurs per-check compliance charges",
}


@dataclass(frozen=True)
class AuditFinding:
    rule_id: str
    severity: str
    address: str
    resource_type: str
    action: str
    message: str
    remediation: str


def _classify_action(actions: list[str]) -> str:
    if "create" in actions and "delete" in actions:
        return "replace"
    if actions == ["create"]:
        return "create"
    if actions == ["update"]:
        return "update"
    if actions == ["delete"]:
        return "delete"
    return "no-op"


def _as_list(value: Any) -> list[Any]:
    if value is None:
        return []
    if isinstance(value, list):
        return value
    return [value]


def _to_int(value: Any) -> int | None:
    if value is None or isinstance(value, bool):
        return None
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def _parse_policy_doc(raw: Any) -> dict[str, Any] | None:
    if isinstance(raw, dict):
        return raw
    if isinstance(raw, str) and raw.strip():
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError:
            return None
        return parsed if isinstance(parsed, dict) else None
    return None


def _has_wildcard_principal(principal: Any) -> bool:
    if principal == "*":
        return True
    if isinstance(principal, dict):
        for val in principal.values():
            if val == "*" or (isinstance(val, list) and "*" in val):
                return True
    return False


def _port_range_contains_sensitive(from_port: int | None, to_port: int | None) -> list[int]:
    if from_port is None or to_port is None:
        return []
    return [p for p in SENSITIVE_PORTS if from_port <= p <= to_port]


def _audit_sg_ingress(
    *,
    address: str,
    resource_type: str,
    action: str,
    cidrs: list[str],
    protocol: str,
    from_port: int | None,
    to_port: int | None,
) -> list[AuditFinding]:
    public_hits = [c for c in cidrs if c in PUBLIC_CIDRS]
    if not public_hits:
        return []

    proto_norm = protocol.strip().lower()
    cidr_str = ", ".join(sorted(set(public_hits)))

    if proto_norm in ("-1", "all"):
        return [
            AuditFinding(
                rule_id="TPA-003",
                severity="CRITICAL",
                address=address,
                resource_type=resource_type,
                action=action,
                message=f"Public ingress ({cidr_str}) allows all protocols/ports (protocol={protocol!r}).",
                remediation="Restrict ingress to specific private VPC CIDRs or source security group IDs.",
            )
        ]

    sensitive_hits = _port_range_contains_sensitive(from_port, to_port)
    if sensitive_hits:
        ports_str = ", ".join(str(p) for p in sensitive_hits)
        return [
            AuditFinding(
                rule_id="TPA-003",
                severity="CRITICAL",
                address=address,
                resource_type=resource_type,
                action=action,
                message=f"Public ingress ({cidr_str}) exposes sensitive management/data port(s): {ports_str}.",
                remediation="Remove public CIDR ingress and restrict access to VPC CIDRs, security groups, or SSM Session Manager.",
            )
        ]

    if from_port not in WEB_PORTS or to_port not in WEB_PORTS or from_port != to_port:
        return [
            AuditFinding(
                rule_id="TPA-004",
                severity="HIGH",
                address=address,
                resource_type=resource_type,
                action=action,
                message=f"Public ingress ({cidr_str}) exposes non-web port range {from_port}-{to_port} ({proto_norm}).",
                remediation="Scope ingress to private VPC CIDRs or security groups unless intentionally serving public HTTP/HTTPS (80/443).",
            )
        ]
    return []


def _audit_sg_egress(
    *,
    address: str,
    resource_type: str,
    action: str,
    cidrs: list[str],
    protocol: str,
) -> list[AuditFinding]:
    public_hits = [c for c in cidrs if c in PUBLIC_CIDRS]
    if public_hits and protocol.strip().lower() in ("-1", "all"):
        cidr_str = ", ".join(sorted(set(public_hits)))
        return [
            AuditFinding(
                rule_id="TPA-004",
                severity="MEDIUM",
                address=address,
                resource_type=resource_type,
                action=action,
                message=f"Unrestricted all-protocol egress to {cidr_str}.",
                remediation="Restrict egress to required ports (e.g., TCP 443) and destination CIDRs or prefix lists.",
            )
        ]
    return []


def _audit_iam_policy_document(
    *,
    address: str,
    resource_type: str,
    action: str,
    doc: dict[str, Any],
    is_trust_policy: bool = False,
) -> list[AuditFinding]:
    findings: list[AuditFinding] = []
    for stmt in _as_list(doc.get("Statement")):
        if not isinstance(stmt, dict):
            continue
        effect = str(stmt.get("Effect") or "").strip().lower()
        if effect != "allow":
            # Explicit Deny guardrails (e.g., DenyInsecureTransport s3:*) are security controls, not escalations.
            continue

        sid = str(stmt.get("Sid") or "<unnamed>")

        if is_trust_policy:
            if _has_wildcard_principal(stmt.get("Principal")):
                findings.append(
                    AuditFinding(
                        rule_id="TPA-005",
                        severity="CRITICAL",
                        address=address,
                        resource_type=resource_type,
                        action=action,
                        message=f"IAM trust policy statement {sid!r} allows wildcard Principal '*'.",
                        remediation="Pin trust policy principals to exact OIDC provider or AWS service/account ARNs with strict conditions.",
                    )
                )
            continue

        actions = [str(a).strip() for a in _as_list(stmt.get("Action"))]
        critical_wildcards = [a for a in actions if a == "*" or a.lower() in ("iam:*", "sts:*")]
        service_wildcards = [
            a for a in actions if a.endswith(":*") and a.lower() not in ("iam:*", "sts:*")
        ]

        if critical_wildcards:
            findings.append(
                AuditFinding(
                    rule_id="TPA-005",
                    severity="CRITICAL",
                    address=address,
                    resource_type=resource_type,
                    action=action,
                    message=f"IAM Allow statement {sid!r} grants broad privilege action(s): {', '.join(sorted(set(critical_wildcards)))}.",
                    remediation="Replace wildcard actions with minimal explicit least-privilege actions.",
                )
            )
        elif service_wildcards:
            findings.append(
                AuditFinding(
                    rule_id="TPA-006",
                    severity="HIGH",
                    address=address,
                    resource_type=resource_type,
                    action=action,
                    message=f"IAM Allow statement {sid!r} grants service-level wildcard action(s): {', '.join(sorted(set(service_wildcards)))}.",
                    remediation="Enumerate explicit least-privilege actions instead of `<service>:*`.",
                )
            )
    return findings


def audit_plan_dict(plan_data: dict[str, Any]) -> dict[str, Any]:
    findings: list[AuditFinding] = []
    resource_changes = plan_data.get("resource_changes") or []
    audited_count = 0

    for rc in resource_changes:
        if not isinstance(rc, dict):
            continue
        address = str(rc.get("address") or "<unknown>")
        rtype = str(rc.get("type") or "")
        change = rc.get("change") or {}
        actions = [str(a) for a in (change.get("actions") or [])]
        action = _classify_action(actions)
        if action == "no-op":
            continue

        audited_count += 1
        after = change.get("after") if isinstance(change.get("after"), dict) else {}

        # 1. Destructive replacements / deletions
        if action in ("delete", "replace"):
            if rtype in CRITICAL_DESTRUCTIVE_TYPES:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-001",
                        severity="CRITICAL",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message=f"Planned {action} of stateful/foundational resource ({rtype}).",
                        remediation="Verify intent; prefer `moved {}` blocks or staged migration to avoid data/outage loss.",
                    )
                )
            else:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-002",
                        severity="HIGH",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message=f"Planned {action} of resource ({rtype}).",
                        remediation="Confirm replacement/deletion is intentional and free of unintended downtime.",
                    )
                )

        # Skip attribute-level checks for pure deletions
        if action == "delete":
            continue

        # 2. Security group ingress / egress exposure
        if rtype == "aws_vpc_security_group_ingress_rule":
            cidrs = [c for c in (after.get("cidr_ipv4"), after.get("cidr_ipv6")) if isinstance(c, str) and c]
            findings.extend(
                _audit_sg_ingress(
                    address=address,
                    resource_type=rtype,
                    action=action,
                    cidrs=cidrs,
                    protocol=str(after.get("ip_protocol") or ""),
                    from_port=_to_int(after.get("from_port")),
                    to_port=_to_int(after.get("to_port")),
                )
            )
        elif rtype == "aws_vpc_security_group_egress_rule":
            cidrs = [c for c in (after.get("cidr_ipv4"), after.get("cidr_ipv6")) if isinstance(c, str) and c]
            findings.extend(
                _audit_sg_egress(
                    address=address,
                    resource_type=rtype,
                    action=action,
                    cidrs=cidrs,
                    protocol=str(after.get("ip_protocol") or ""),
                )
            )
        elif rtype == "aws_security_group_rule":
            cidrs = [str(c) for c in _as_list(after.get("cidr_blocks")) + _as_list(after.get("ipv6_cidr_blocks"))]
            rule_type = str(after.get("type") or "").lower()
            if rule_type == "ingress":
                findings.extend(
                    _audit_sg_ingress(
                        address=address,
                        resource_type=rtype,
                        action=action,
                        cidrs=cidrs,
                        protocol=str(after.get("protocol") or ""),
                        from_port=_to_int(after.get("from_port")),
                        to_port=_to_int(after.get("to_port")),
                    )
                )
            elif rule_type == "egress":
                findings.extend(
                    _audit_sg_egress(
                        address=address,
                        resource_type=rtype,
                        action=action,
                        cidrs=cidrs,
                        protocol=str(after.get("protocol") or ""),
                    )
                )
        elif rtype == "aws_security_group":
            for ing in _as_list(after.get("ingress")):
                if not isinstance(ing, dict):
                    continue
                cidrs = [str(c) for c in _as_list(ing.get("cidr_blocks")) + _as_list(ing.get("ipv6_cidr_blocks"))]
                findings.extend(
                    _audit_sg_ingress(
                        address=address,
                        resource_type=rtype,
                        action=action,
                        cidrs=cidrs,
                        protocol=str(ing.get("protocol") or ""),
                        from_port=_to_int(ing.get("from_port")),
                        to_port=_to_int(ing.get("to_port")),
                    )
                )
            for eg in _as_list(after.get("egress")):
                if not isinstance(eg, dict):
                    continue
                cidrs = [str(c) for c in _as_list(eg.get("cidr_blocks")) + _as_list(eg.get("ipv6_cidr_blocks"))]
                findings.extend(
                    _audit_sg_egress(
                        address=address,
                        resource_type=rtype,
                        action=action,
                        cidrs=cidrs,
                        protocol=str(eg.get("protocol") or ""),
                    )
                )

        # 3. IAM wildcards, trust policies, and static IAM keys
        if rtype == "aws_iam_access_key":
            findings.append(
                AuditFinding(
                    rule_id="TPA-007",
                    severity="CRITICAL",
                    address=address,
                    resource_type=rtype,
                    action=action,
                    message="Planned static AWS IAM access key creation violates OIDC-only credential policy.",
                    remediation="Remove `aws_iam_access_key` and authenticate via short-lived GitHub Actions OIDC (`github-oidc-role`).",
                )
            )
        if rtype == "aws_iam_role":
            trust_doc = _parse_policy_doc(after.get("assume_role_policy"))
            if trust_doc:
                findings.extend(
                    _audit_iam_policy_document(
                        address=address,
                        resource_type=rtype,
                        action=action,
                        doc=trust_doc,
                        is_trust_policy=True,
                    )
                )
        if rtype in IAM_POLICY_TYPES:
            policy_doc = _parse_policy_doc(after.get("policy"))
            if policy_doc:
                findings.extend(
                    _audit_iam_policy_document(
                        address=address,
                        resource_type=rtype,
                        action=action,
                        doc=policy_doc,
                        is_trust_policy=False,
                    )
                )

        # 4. S3 public access, KMS rotation, CloudTrail & EBS baselines
        if rtype in ("aws_s3_bucket_public_access_block", "aws_s3_account_public_access_block"):
            disabled_flags = [
                flag
                for flag in (
                    "block_public_acls",
                    "block_public_policy",
                    "ignore_public_acls",
                    "restrict_public_buckets",
                )
                if after.get(flag) is False
            ]
            if disabled_flags:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-008",
                        severity="CRITICAL",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message=f"S3 Public Access Block has disabled flag(s): {', '.join(disabled_flags)}.",
                        remediation="Set all four S3 Public Access Block flags to `true`.",
                    )
                )
        elif rtype == "aws_s3_bucket_acl":
            acl = str(after.get("acl") or "").strip().lower()
            if acl in ("public-read", "public-read-write", "authenticated-read"):
                findings.append(
                    AuditFinding(
                        rule_id="TPA-008",
                        severity="CRITICAL",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message=f"S3 bucket ACL set to public value {acl!r}.",
                        remediation="Enforce `BucketOwnerEnforced` ownership controls with private access only.",
                    )
                )
        elif rtype == "aws_kms_key":
            if after.get("enable_key_rotation") is False:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-009",
                        severity="HIGH",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message="KMS customer-managed key has automatic key rotation disabled.",
                        remediation="Set `enable_key_rotation = true` (use `guarded-kms-key`).",
                    )
                )
        elif rtype == "aws_cloudtrail":
            if after.get("enable_logging") is False or after.get("enable_log_file_validation") is False:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-009",
                        severity="HIGH",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message="CloudTrail has logging or log-file integrity validation disabled.",
                        remediation="Keep `enable_logging = true` and `enable_log_file_validation = true`.",
                    )
                )
        elif rtype == "aws_ebs_encryption_by_default":
            if after.get("enabled") is False:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-009",
                        severity="HIGH",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message="Account-level default EBS encryption is being disabled.",
                        remediation="Keep `enabled = true` on `aws_ebs_encryption_by_default`.",
                    )
                )

        # 5. FinOps idle cost-shock guardrails
        if action in ("create", "replace") and rtype in PAID_RESOURCE_TYPES:
            findings.append(
                AuditFinding(
                    rule_id="TPA-010",
                    severity="MEDIUM",
                    address=address,
                    resource_type=rtype,
                    action=action,
                    message=f"Recurring paid resource planned ({rtype}): {PAID_RESOURCE_TYPES[rtype]}.",
                    remediation="Confirm cost impact in Infracost and keep paid toggles off in idle environments.",
                )
            )
        elif rtype == "aws_vpc_endpoint" and action in ("create", "replace"):
            if str(after.get("vpc_endpoint_type") or "").strip().lower() == "interface":
                findings.append(
                    AuditFinding(
                        rule_id="TPA-010",
                        severity="MEDIUM",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message="Interface VPC Endpoint planned (~$7.20/mo per AZ per endpoint).",
                        remediation="Use free Gateway Endpoints for S3/DynamoDB or confirm budget approval for Interface Endpoints.",
                    )
                )
        elif rtype == "aws_guardduty_detector" and after.get("enable") is not False:
            if action in ("create", "replace") or after.get("enable") is True:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-010",
                        severity="MEDIUM",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message="GuardDuty detector enabled (incurs ongoing event/log analysis charges).",
                        remediation="Keep `enable_guardduty = false` in idle accounts unless explicitly budgeted.",
                    )
                )
        elif rtype == "aws_ecs_service":
            desired = _to_int(after.get("desired_count"))
            if desired is not None and desired > 0:
                findings.append(
                    AuditFinding(
                        rule_id="TPA-010",
                        severity="MEDIUM",
                        address=address,
                        resource_type=rtype,
                        action=action,
                        message=f"ECS Fargate service scales to `desired_count = {desired}` (incurs ongoing vCPU/RAM charges).",
                        remediation="Keep `desired_count = 0` for idle foundations unless intentionally deploying live workloads.",
                    )
                )

    findings.sort(key=lambda f: (-SEVERITY_RANK[f.severity], f.rule_id, f.address))
    counts = {"CRITICAL": 0, "HIGH": 0, "MEDIUM": 0}
    for f in findings:
        counts[f.severity] += 1

    return {
        "summary": {
            "total": len(findings),
            "critical": counts["CRITICAL"],
            "high": counts["HIGH"],
            "medium": counts["MEDIUM"],
            "resources_audited": audited_count,
        },
        "findings": [asdict(f) for f in findings],
    }


def render_markdown(report: dict[str, Any]) -> str:
    s = report["summary"]
    lines = [
        "## Terraform Plan Risk Audit",
        "",
        f"- **Resources audited:** `{s['resources_audited']}`",
        f"- **Findings:** `{s['total']}` total (`{s['critical']}` critical, `{s['high']}` high, `{s['medium']}` medium)",
        "",
    ]
    findings = report.get("findings") or []
    if not findings:
        lines.append("No plan-audit risks detected.")
        return "\n".join(lines) + "\n"

    lines.extend(
        [
            "| Rule | Severity | Action | Resource | Finding |",
            "| :--- | :--- | :--- | :--- | :--- |",
        ]
    )
    for item in findings:
        msg = str(item["message"]).replace("|", "\\|")
        lines.append(
            f"| `{item['rule_id']}` | **{item['severity']}** | `{item['action']}` | `{item['address']}` | {msg} |"
        )
    return "\n".join(lines) + "\n"


def render_text(report: dict[str, Any]) -> str:
    s = report["summary"]
    lines = [
        f"Plan Risk Audit: {s['total']} finding(s) "
        f"(critical={s['critical']}, high={s['high']}, medium={s['medium']}, audited={s['resources_audited']})"
    ]
    for item in report.get("findings") or []:
        lines.append(f"[{item['severity']}] {item['rule_id']} ({item['action']}) {item['address']}: {item['message']}")
    return "\n".join(lines) + "\n"


def exceeds_threshold(report: dict[str, Any], fail_on: str) -> bool:
    if fail_on == "none":
        return False
    threshold = SEVERITY_RANK[fail_on.upper()]
    return any(SEVERITY_RANK.get(str(item.get("severity")), 0) >= threshold for item in report.get("findings") or [])


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan-json", type=Path, required=True, help="Path to `terraform show -json` output")
    parser.add_argument("--format", choices=("json", "markdown", "text"), default="text")
    parser.add_argument("--output", type=Path, default=None, help="Optional file path to write rendered output")
    parser.add_argument(
        "--fail-on",
        choices=("none", "critical", "high", "medium"),
        default="high",
        help="Minimum severity that exits with code 2 (default: high)",
    )
    args = parser.parse_args()

    if not args.plan_json.is_file():
        print(f"error: plan JSON not found: {args.plan_json}", file=sys.stderr)
        return 1

    try:
        plan_data = json.loads(args.plan_json.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"error: failed to parse plan JSON: {exc}", file=sys.stderr)
        return 1

    if not isinstance(plan_data, dict):
        print("error: plan JSON root must be a JSON object", file=sys.stderr)
        return 1

    report = audit_plan_dict(plan_data)
    if args.format == "json":
        rendered = json.dumps(report, indent=2) + "\n"
    elif args.format == "markdown":
        rendered = render_markdown(report)
    else:
        rendered = render_text(report)

    if args.output is not None:
        args.output.write_text(rendered, encoding="utf-8")
    else:
        sys.stdout.write(rendered)

    return 2 if exceeds_threshold(report, args.fail_on) else 0


if __name__ == "__main__":
    raise SystemExit(main())
