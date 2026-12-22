#!/usr/bin/env python3
"""Render sticky PR comments for ephemeral preview environment lifecycle events."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


def preview_marker_for(pr_number: int) -> str:
    return f"<!-- platform-guardrails-preview:pr-{pr_number} -->"


def _extract_output(outputs: dict[str, Any], key: str) -> str:
    entry = outputs.get(key)
    if isinstance(entry, dict) and "value" in entry:
        return str(entry["value"])
    if entry is not None:
        return str(entry)
    return "n/a"


def load_terraform_outputs(path: Path | None) -> dict[str, Any]:
    if path is None or not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def render_preview_comment(
    *,
    pr_number: int,
    status: str,
    outputs: dict[str, Any] | None = None,
    reason: str = "",
    run_url: str = "",
    timestamp: str | None = None,
) -> str:
    ts = timestamp or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    marker = preview_marker_for(pr_number)
    state_key = f"previews/pr-{pr_number}/terraform.tfstate"
    out = outputs or {}

    if status == "deployed":
        lines = [
            marker,
            f"## Ephemeral Preview Environment (`preview-pr-{pr_number}`)",
            "",
            "| Field | Value |",
            "| :--- | :--- |",
            "| **Status** | Active (`$0.00/mo` idle baseline, `desired_count = 0`) |",
            f"| **VPC** | `{_extract_output(out, 'vpc_id')}` (`{_extract_output(out, 'vpc_cidr_block')}`) |",
            f"| **App Security Group** | `{_extract_output(out, 'app_security_group_id')}` |",
            f"| **ECR Repository** | `{_extract_output(out, 'ecr_repository_url')}` |",
            f"| **ECS Cluster / Service** | `{_extract_output(out, 'ecs_cluster_name')}` / `{_extract_output(out, 'ecs_service_name')}` |",
            f"| **State Key** | `{state_key}` |",
            f"| **Last Updated (UTC)** | `{ts}` |",
            "",
            "> **Teardown:** Remove the `preview` label or close/merge this PR to automatically destroy all preview resources and clean up remote state. Stale previews are also swept automatically after 72 hours.",
        ]
    elif status == "destroyed":
        lines = [
            marker,
            f"## Ephemeral Preview Environment (`preview-pr-{pr_number}`)",
            "",
            f"- **Status:** Destroyed (`{ts}`)",
            f"- **State Key Removed:** `{state_key}`",
            "- Re-apply the `preview` label to provision a fresh isolated preview stack.",
        ]
    elif status == "janitor_destroyed":
        reason_label = reason or "stale"
        lines = [
            marker,
            f"## Ephemeral Preview Environment (`preview-pr-{pr_number}`)",
            "",
            f"- **Status:** Destroyed by scheduled janitor (`{ts}`)",
            f"- **Reason:** `{reason_label}`",
            f"- **State Key Removed:** `{state_key}`",
        ]
    else:
        lines = [
            marker,
            f"## Ephemeral Preview Environment (`preview-pr-{pr_number}`)",
            "",
            f"- **Status:** Failed (`{ts}`)",
            f"- **State Key:** `{state_key}`",
            "- Inspect the workflow run logs below to diagnose the failure.",
        ]

    if run_url:
        lines.extend(["", f"_Workflow run: {run_url}_"])

    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pr-number", type=int, required=True)
    parser.add_argument(
        "--status",
        choices=("deployed", "destroyed", "janitor_destroyed", "failed"),
        required=True,
    )
    parser.add_argument("--outputs-json", type=Path, default=None)
    parser.add_argument("--reason", default="")
    parser.add_argument("--run-url", default="")
    parser.add_argument("--timestamp", default=None)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    body = render_preview_comment(
        pr_number=args.pr_number,
        status=args.status,
        outputs=load_terraform_outputs(args.outputs_json),
        reason=args.reason,
        run_url=args.run_url,
        timestamp=args.timestamp,
    )
    args.output.write_text(body, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
