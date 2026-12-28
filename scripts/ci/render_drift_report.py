#!/usr/bin/env python3
"""Render deduplicated GitHub Issue bodies and resolution comments for Terraform drift runs."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, UTC
from pathlib import Path

MAX_PLAN_CHARS = 32_000
MAX_BODY_CHARS = 60_000
MAX_DRIFTED_RESOURCES = 30


def drift_marker_for(environment: str) -> str:
    return f"<!-- platform-guardrails-drift:{environment} -->"


def drift_issue_title(environment: str) -> str:
    return f"[Drift] Terraform drift detected in `{environment}`"


def _truncate(text: str, limit: int) -> str:
    if len(text) <= limit:
        return text
    suffix = "\n... (output truncated; inspect the GitHub Actions run logs for full details)"
    return text[: max(0, limit - len(suffix))].rstrip() + suffix


def extract_drifted_resources(plan_json_path: Path | None) -> tuple[dict[str, int], list[str]]:
    counts = {"add": 0, "change": 0, "destroy": 0, "replace": 0}
    resources: list[str] = []
    if plan_json_path is None or not plan_json_path.is_file():
        return counts, resources
    try:
        data = json.loads(plan_json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return counts, resources
    if not isinstance(data, dict):
        return counts, resources

    for rc in data.get("resource_changes") or []:
        if not isinstance(rc, dict):
            continue
        actions = (rc.get("change") or {}).get("actions") or []
        address = str(rc.get("address") or "<unknown>")
        if "create" in actions and "delete" in actions:
            counts["replace"] += 1
            resources.append(f"`{address}` (`replace`)")
        elif actions == ["create"]:
            counts["add"] += 1
            resources.append(f"`{address}` (`add`)")
        elif actions == ["update"]:
            counts["change"] += 1
            resources.append(f"`{address}` (`change`)")
        elif actions == ["delete"]:
            counts["destroy"] += 1
            resources.append(f"`{address}` (`destroy`)")
    return counts, resources


def resolve_effective_exit_code(exit_code: int, plan_json_path: Path | None) -> int:
    """Return 0 when exit_code == 2 reflects output-only changes with zero resource drift; fail closed otherwise."""
    if exit_code != 2:
        return exit_code
    if plan_json_path is None or not plan_json_path.is_file():
        return 2
    try:
        data = json.loads(plan_json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return 2
    if not isinstance(data, dict):
        return 2
    counts, _ = extract_drifted_resources(plan_json_path)
    if sum(counts.values()) == 0:
        return 0
    return 2


def render_drift_issue_body(
    *,
    environment: str,
    exit_code: int,
    plan_text: str,
    plan_json_path: Path | None = None,
    run_url: str = "",
    timestamp: str | None = None,
) -> str:
    ts = timestamp or datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    marker = drift_marker_for(environment)
    truncated_plan = _truncate(plan_text.strip() or "(no plan output captured)", MAX_PLAN_CHARS)
    effective_exit = resolve_effective_exit_code(exit_code, plan_json_path)

    if effective_exit == 2:
        counts, drifted = extract_drifted_resources(plan_json_path)
        lines = [
            marker,
            f"## Out-of-Band Drift Detected in `infra/envs/{environment}`",
            "",
            f"- **Environment:** `{environment}`",
            f"- **Detected At (UTC):** `{ts}`",
            f"- **Summary:** `+{counts['add']}` add, `~{counts['change']}` change, "
            f"`-{counts['destroy']}` destroy, `±{counts['replace']}` replace",
        ]
        if run_url:
            lines.append(f"- **Workflow Run:** {run_url}")
        lines.append("")

        if drifted:
            lines.append("### Drifted Resources")
            lines.append("")
            for entry in drifted[:MAX_DRIFTED_RESOURCES]:
                lines.append(f"- {entry}")
            if len(drifted) > MAX_DRIFTED_RESOURCES:
                lines.append(f"- ... and `{len(drifted) - MAX_DRIFTED_RESOURCES}` more resource(s)")
            lines.append("")

        lines.extend(
            [
                "### Recommended Triage Steps",
                "1. Inspect AWS CloudTrail for recent console or API changes in the target account.",
                "2. Determine whether the live change was unauthorized (remediate via human-approved `terraform apply`) "
                "or intentional (codify in Terraform via PR).",
                "3. Once resolved, re-run the **Drift Detection** workflow; this issue will close automatically on exit code `0`.",
                "",
                "<details><summary>Show Terraform Plan Output</summary>",
                "",
                "```terraform",
                truncated_plan,
                "```",
                "</details>",
                "",
            ]
        )
    elif effective_exit == 1:
        lines = [
            marker,
            f"## Drift Check Plan Error in `infra/envs/{environment}`",
            "",
            f"- **Environment:** `{environment}`",
            f"- **Failed At (UTC):** `{ts}`",
            "- **Exit Code:** `1` (Terraform failed to complete a clean plan)",
        ]
        if run_url:
            lines.append(f"- **Workflow Run:** {run_url}")
        lines.extend(
            [
                "",
                "### Triage Checklist",
                "1. Verify GitHub Actions OIDC trust claims and repository/environment variables.",
                "2. Verify no stale `.tflock` file is blocking the remote S3 state backend.",
                "3. Check whether a newly added AWS resource requires read-only refresh permissions in `ci_plan_readonly`.",
                "",
                "<details><summary>Show Terraform Output</summary>",
                "",
                "```terraform",
                truncated_plan,
                "```",
                "</details>",
                "",
            ]
        )
    else:
        reason = (
            "zero live AWS resource drift (output-only Terraform changes pending apply)"
            if exit_code == 2
            else "clean `terraform plan`, exit code `0`"
        )
        lines = [
            marker,
            f"Drift resolved for `infra/envs/{environment}` at `{ts}` ({reason}).",
        ]
        if run_url:
            lines.append(f"Workflow run: {run_url}")
        lines.append("")

    body = "\n".join(lines).rstrip() + "\n"
    if len(body) > MAX_BODY_CHARS:
        body = _truncate(body, MAX_BODY_CHARS - 20) + "\n"
    return body


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--environment", required=True)
    parser.add_argument("--exit-code", type=int, required=True)
    parser.add_argument("--plan-text", type=Path, required=True)
    parser.add_argument("--plan-json", type=Path, default=None)
    parser.add_argument("--run-url", default="")
    parser.add_argument("--timestamp", default=None)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--effective-exit-code-output", type=Path, default=None)
    args = parser.parse_args()

    plan_text = args.plan_text.read_text(encoding="utf-8") if args.plan_text.is_file() else ""
    effective_exit = resolve_effective_exit_code(args.exit_code, args.plan_json)
    body = render_drift_issue_body(
        environment=args.environment,
        exit_code=args.exit_code,
        plan_text=plan_text,
        plan_json_path=args.plan_json,
        run_url=args.run_url,
        timestamp=args.timestamp,
    )
    args.output.write_text(body, encoding="utf-8")
    if args.effective_exit_code_output is not None:
        with args.effective_exit_code_output.open("a", encoding="utf-8") as fh:
            fh.write(f"effective_exit_code={effective_exit}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
