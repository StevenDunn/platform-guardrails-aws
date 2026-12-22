#!/usr/bin/env python3
"""Render a unified sticky PR summary combining Terraform Plan, Checkov, and Infracost."""

from __future__ import annotations

import argparse
import json
from dataclasses import dataclass
from pathlib import Path
from typing import Any

MAX_PLAN_CHARS = 32_000
MAX_BODY_CHARS = 60_000
MAX_FAILED_CHECKS_DISPLAYED = 25
MAX_COST_RESOURCES_DISPLAYED = 15
MAX_AUDIT_FINDINGS_DISPLAYED = 25


@dataclass(frozen=True)
class PlanCounts:
    add: int = 0
    change: int = 0
    destroy: int = 0
    replace: int = 0
    destructive_addresses: tuple[str, ...] = ()

    @property
    def has_changes(self) -> bool:
        return (self.add + self.change + self.destroy + self.replace) > 0


@dataclass(frozen=True)
class CheckovSummary:
    passed: int
    failed: int
    skipped: int
    parsing_errors: int
    failed_checks: tuple[dict[str, Any], ...]


@dataclass(frozen=True)
class InfracostSummary:
    currency: str
    past_monthly: float
    planned_monthly: float
    diff_monthly: float
    changed_resources: tuple[tuple[str, float], ...]


@dataclass(frozen=True)
class PlanAuditSummary:
    total: int
    critical: int
    high: int
    medium: int
    resources_audited: int
    findings: tuple[dict[str, Any], ...]


def parse_plan_audit_json(audit_json_path: Path | None) -> PlanAuditSummary | None:
    if audit_json_path is None or not audit_json_path.is_file():
        return None
    try:
        data = json.loads(audit_json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(data, dict):
        return None
    summary = data.get("summary") or {}
    findings = tuple(item for item in (data.get("findings") or []) if isinstance(item, dict))
    return PlanAuditSummary(
        total=int(summary.get("total", len(findings))),
        critical=int(summary.get("critical", 0)),
        high=int(summary.get("high", 0)),
        medium=int(summary.get("medium", 0)),
        resources_audited=int(summary.get("resources_audited", 0)),
        findings=findings,
    )


def marker_for(environment: str) -> str:
    return f"<!-- platform-guardrails-pr-summary:{environment} -->"


def parse_plan_json(plan_json_path: Path | None) -> PlanCounts | None:
    if plan_json_path is None or not plan_json_path.is_file():
        return None
    try:
        data = json.loads(plan_json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(data, dict):
        return None

    add = change = destroy = replace = 0
    destructive: list[str] = []
    for rc in data.get("resource_changes") or []:
        if not isinstance(rc, dict):
            continue
        change_obj = rc.get("change") or {}
        actions = change_obj.get("actions") or []
        address = str(rc.get("address") or "<unknown>")
        if "create" in actions and "delete" in actions:
            replace += 1
            destructive.append(f"`{address}` (replace)")
        elif actions == ["create"]:
            add += 1
        elif actions == ["update"]:
            change += 1
        elif actions == ["delete"]:
            destroy += 1
            destructive.append(f"`{address}` (destroy)")

    return PlanCounts(
        add=add,
        change=change,
        destroy=destroy,
        replace=replace,
        destructive_addresses=tuple(destructive),
    )


def parse_checkov_json(checkov_json_path: Path | None) -> CheckovSummary | None:
    if checkov_json_path is None or not checkov_json_path.is_file():
        return None
    try:
        raw = json.loads(checkov_json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None

    reports = raw if isinstance(raw, list) else ([raw] if isinstance(raw, dict) else [])
    if not reports:
        return None

    passed = failed = skipped = parsing_errors = 0
    failed_checks: list[dict[str, Any]] = []
    for report in reports:
        if not isinstance(report, dict):
            continue
        summary = report.get("summary") or {}
        results = report.get("results") or {}
        passed += int(summary.get("passed", len(results.get("passed_checks") or [])))
        failed += int(summary.get("failed", len(results.get("failed_checks") or [])))
        skipped += int(summary.get("skipped", len(results.get("skipped_checks") or [])))
        parsing_errors += int(summary.get("parsing_errors", 0))
        for item in results.get("failed_checks") or []:
            if isinstance(item, dict):
                failed_checks.append(item)

    return CheckovSummary(
        passed=passed,
        failed=failed,
        skipped=skipped,
        parsing_errors=parsing_errors,
        failed_checks=tuple(failed_checks),
    )


def _to_float(value: Any) -> float:
    if value is None or value == "":
        return 0.0
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def parse_infracost_json(infracost_json_path: Path | None) -> InfracostSummary | None:
    if infracost_json_path is None or not infracost_json_path.is_file():
        return None
    try:
        data = json.loads(infracost_json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(data, dict):
        return None

    currency = str(data.get("currency") or "USD")
    planned_monthly = _to_float(data.get("totalMonthlyCost"))
    if "pastTotalMonthlyCost" in data:
        past_monthly = _to_float(data.get("pastTotalMonthlyCost"))
        diff_monthly = _to_float(data.get("diffTotalMonthlyCost"))
    else:
        past_monthly = planned_monthly
        diff_monthly = 0.0

    changed: list[tuple[str, float]] = []
    for project in data.get("projects") or []:
        if not isinstance(project, dict):
            continue
        diff_block = project.get("diff") or {}
        for resource in diff_block.get("resources") or []:
            if not isinstance(resource, dict):
                continue
            cost = _to_float(resource.get("monthlyCost"))
            if abs(cost) >= 0.005:
                changed.append((str(resource.get("name") or "<unknown>"), cost))

    return InfracostSummary(
        currency=currency,
        past_monthly=past_monthly,
        planned_monthly=planned_monthly,
        diff_monthly=diff_monthly,
        changed_resources=tuple(changed),
    )


def _format_money(amount: float, signed: bool = False) -> str:
    if signed:
        sign = "+" if amount > 0 else ("-" if amount < 0 else "")
        return f"{sign}${abs(amount):,.2f}/mo"
    return f"${amount:,.2f}/mo"


def _truncate(text: str, limit: int) -> str:
    if len(text) <= limit:
        return text
    suffix = "\n... (output truncated; inspect the GitHub Actions run logs for full details)"
    return text[: max(0, limit - len(suffix))].rstrip() + suffix


def _escape_cell(value: Any) -> str:
    return str(value).replace("|", "\\|").replace("\n", " ").strip()


def render_pr_summary(
    *,
    environment: str,
    plan_exit_code: int,
    plan_text: str,
    plan_counts: PlanCounts | None,
    checkov: CheckovSummary | None,
    infracost_status: str,
    infracost: InfracostSummary | None,
    plan_audit: PlanAuditSummary | None = None,
    run_url: str = "",
) -> str:
    lines: list[str] = [
        marker_for(environment),
        f"## Infrastructure Guardrails Summary (`infra/envs/{environment}`)",
        "",
    ]

    # Top-level status table
    if plan_exit_code == 0:
        if plan_counts is None:
            plan_status = "Pass (no changes)" if "No changes." in plan_text else "Pass"
        elif not plan_counts.has_changes:
            plan_status = "Pass (no changes)"
        else:
            plan_status = (
                f"Pass (`+{plan_counts.add}` add, `~{plan_counts.change}` change, "
                f"`-{plan_counts.destroy}` destroy, `±{plan_counts.replace}` replace)"
            )
    else:
        plan_status = f"Failed (exit code `{plan_exit_code}`)"

    if checkov is None:
        checkov_status = "Unavailable (no Checkov report produced)"
    elif checkov.failed == 0 and checkov.parsing_errors == 0:
        checkov_status = (
            f"Pass (`{checkov.passed}` passed, `0` failed, `{checkov.skipped}` skipped)"
        )
    else:
        checkov_status = (
            f"Failed (`{checkov.failed}` failed, `{checkov.parsing_errors}` parse errors, "
            f"`{checkov.passed}` passed, `{checkov.skipped}` skipped)"
        )

    if infracost_status == "skipped":
        cost_status = "Skipped (`INFRACOST_API_KEY` secret not configured)"
    elif infracost_status == "ok" and infracost is not None:
        cost_status = (
            f"{_format_money(infracost.planned_monthly)} total "
            f"({_format_money(infracost.diff_monthly, signed=True)} delta)"
        )
    else:
        cost_status = "Unavailable (see workflow logs)"

    if plan_audit is None:
        if plan_exit_code == 0 and (plan_counts is None or not plan_counts.has_changes):
            audit_status = "Pass (no planned changes to audit)"
        else:
            audit_status = "Skipped (plan JSON unavailable)"
    elif plan_audit.critical > 0:
        audit_status = (
            f"Failed (`{plan_audit.critical}` critical, `{plan_audit.high}` high, "
            f"`{plan_audit.medium}` medium)"
        )
    elif plan_audit.total > 0:
        audit_status = (
            f"Review (`0` critical, `{plan_audit.high}` high, `{plan_audit.medium}` medium)"
        )
    else:
        audit_status = f"Pass (`0` findings across `{plan_audit.resources_audited}` planned change(s))"

    lines.extend(
        [
            "| Gate | Status |",
            "| :--- | :--- |",
            f"| **Terraform Plan (`{environment}`)** | {plan_status} |",
            f"| **Checkov Policy (`infra/`)** | {checkov_status} |",
            f"| **Infracost Monthly Estimate** | {cost_status} |",
            f"| **Plan Risk Audit** | {audit_status} |",
            "",
        ]
    )

    if plan_audit is not None and plan_audit.findings:
        lines.extend(
            [
                "### Plan Risk Audit Findings",
                "",
                "| Rule | Severity | Action | Resource | Finding |",
                "| :--- | :--- | :--- | :--- | :--- |",
            ]
        )
        for item in plan_audit.findings[:MAX_AUDIT_FINDINGS_DISPLAYED]:
            rule_id = _escape_cell(item.get("rule_id", "TPA"))
            severity = _escape_cell(item.get("severity", "INFO"))
            action = _escape_cell(item.get("action", ""))
            address = _escape_cell(item.get("address", "<unknown>"))
            message = _escape_cell(item.get("message", ""))
            lines.append(f"| `{rule_id}` | **{severity}** | `{action}` | `{address}` | {message} |")
        if len(plan_audit.findings) > MAX_AUDIT_FINDINGS_DISPLAYED:
            remaining = len(plan_audit.findings) - MAX_AUDIT_FINDINGS_DISPLAYED
            lines.append(f"\n_Showing first {MAX_AUDIT_FINDINGS_DISPLAYED} findings ({remaining} more in workflow logs)._")
        lines.append("")

    if plan_counts and plan_counts.destructive_addresses:
        lines.append("### Destructive Changes Detected")
        lines.append("")
        for addr in plan_counts.destructive_addresses[:25]:
            lines.append(f"- {addr}")
        if len(plan_counts.destructive_addresses) > 25:
            remaining = len(plan_counts.destructive_addresses) - 25
            lines.append(f"- ... and `{remaining}` more destructive change(s)")
        lines.append("")

    if checkov is not None and checkov.failed_checks:
        lines.extend(
            [
                "### Checkov Policy Violations",
                "",
                "| Check ID | Resource | File | Description |",
                "| :--- | :--- | :--- | :--- |",
            ]
        )
        for item in checkov.failed_checks[:MAX_FAILED_CHECKS_DISPLAYED]:
            check_id = _escape_cell(item.get("check_id", "UNKNOWN"))
            resource = _escape_cell(item.get("resource", "unknown"))
            file_path = _escape_cell(item.get("file_path", ""))
            check_name = _escape_cell(item.get("check_name", ""))
            lines.append(f"| `{check_id}` | `{resource}` | `{file_path}` | {check_name} |")
        if len(checkov.failed_checks) > MAX_FAILED_CHECKS_DISPLAYED:
            remaining = len(checkov.failed_checks) - MAX_FAILED_CHECKS_DISPLAYED
            lines.append(f"\n_Showing first {MAX_FAILED_CHECKS_DISPLAYED} failures ({remaining} more in workflow logs)._")
        lines.append("")

    if infracost_status == "skipped":
        lines.extend(
            [
                "> **FinOps note:** Infracost was skipped because `INFRACOST_API_KEY` is not set in repository secrets. "
                "To enable automated monthly cost deltas, copy your API key from Infracost Cloud "
                "(Org Settings → API key) and save it via `gh secret set INFRACOST_API_KEY`.",
                "",
            ]
        )
    elif infracost_status == "ok" and infracost is not None:
        lines.extend(
            [
                "### Infracost Breakdown",
                "",
                f"- **Baseline:** {_format_money(infracost.past_monthly)} ({infracost.currency})",
                f"- **Planned:** {_format_money(infracost.planned_monthly)} ({infracost.currency})",
                f"- **Monthly Delta:** {_format_money(infracost.diff_monthly, signed=True)}",
                "",
            ]
        )
        if infracost.changed_resources:
            lines.extend(
                [
                    "| Resource | Monthly Delta |",
                    "| :--- | ---: |",
                ]
            )
            for name, cost in infracost.changed_resources[:MAX_COST_RESOURCES_DISPLAYED]:
                lines.append(f"| `{_escape_cell(name)}` | {_format_money(cost, signed=True)} |")
            lines.append("")

    sanitized_plan = _truncate(plan_text.strip() or "(no plan output captured)", MAX_PLAN_CHARS)
    lines.extend(
        [
            "<details><summary>Show Terraform Plan Output</summary>",
            "",
            "```terraform",
            sanitized_plan,
            "```",
            "</details>",
            "",
        ]
    )

    if run_url:
        lines.append(f"_Workflow run: {run_url}_")

    body = "\n".join(lines).rstrip() + "\n"
    if len(body) > MAX_BODY_CHARS:
        body = _truncate(body, MAX_BODY_CHARS - 20) + "\n"
    return body


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--environment", required=True)
    parser.add_argument("--plan-exit-code", type=int, required=True)
    parser.add_argument("--plan-text", type=Path, required=True)
    parser.add_argument("--plan-json", type=Path, default=None)
    parser.add_argument("--checkov-json", type=Path, default=None)
    parser.add_argument(
        "--infracost-status",
        choices=("ok", "skipped", "error"),
        default="skipped",
    )
    parser.add_argument("--infracost-json", type=Path, default=None)
    parser.add_argument("--plan-audit-json", type=Path, default=None)
    parser.add_argument("--run-url", default="")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    plan_text = args.plan_text.read_text(encoding="utf-8") if args.plan_text.is_file() else ""
    body = render_pr_summary(
        environment=args.environment,
        plan_exit_code=args.plan_exit_code,
        plan_text=plan_text,
        plan_counts=parse_plan_json(args.plan_json),
        checkov=parse_checkov_json(args.checkov_json),
        infracost_status=args.infracost_status,
        infracost=parse_infracost_json(args.infracost_json) if args.infracost_status == "ok" else None,
        plan_audit=parse_plan_audit_json(args.plan_audit_json),
        run_url=args.run_url,
    )
    args.output.write_text(body, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
