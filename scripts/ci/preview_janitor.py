#!/usr/bin/env python3
"""Classify S3 preview Terraform state objects as active or stale for the scheduled janitor."""

from __future__ import annotations

import argparse
import json
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

STATE_KEY_RE = re.compile(r"^previews/pr-(\d+)/terraform\.tfstate$")


def parse_iso_utc(raw: str) -> datetime:
    cleaned = raw.strip()
    if cleaned.endswith("Z"):
        cleaned = cleaned[:-1] + "+00:00"
    dt = datetime.fromisoformat(cleaned)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def extract_preview_states(s3_objects: list[dict[str, Any]]) -> list[dict[str, Any]]:
    previews: list[dict[str, Any]] = []
    for obj in s3_objects:
        if not isinstance(obj, dict):
            continue
        key = str(obj.get("Key") or "")
        match = STATE_KEY_RE.match(key)
        if not match:
            continue
        previews.append(
            {
                "pr_number": int(match.group(1)),
                "state_key": key,
                "last_modified": str(obj.get("LastModified") or ""),
            }
        )
    previews.sort(key=lambda item: item["pr_number"])
    return previews


def classify_previews(
    *,
    s3_objects: list[dict[str, Any]],
    pr_metadata: dict[str, dict[str, Any] | None],
    now: datetime | None = None,
    max_age_hours: float = 72.0,
    required_label: str = "preview",
) -> dict[str, list[dict[str, Any]]]:
    current_time = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    active: list[dict[str, Any]] = []
    stale: list[dict[str, Any]] = []

    for item in extract_preview_states(s3_objects):
        pr_num = item["pr_number"]
        pr = pr_metadata.get(str(pr_num))
        age_hours: float | None = None
        if item["last_modified"]:
            try:
                modified_dt = parse_iso_utc(item["last_modified"])
                age_hours = round((current_time - modified_dt).total_seconds() / 3600.0, 2)
            except ValueError:
                age_hours = None

        record = {
            "pr_number": pr_num,
            "state_key": item["state_key"],
            "last_modified": item["last_modified"],
            "age_hours": age_hours,
        }

        if pr is None:
            record["reason"] = "pr_not_found"
            stale.append(record)
            continue

        if str(pr.get("state") or "").lower() != "open":
            record["reason"] = "pr_closed"
            stale.append(record)
            continue

        labels = {
            str(lbl.get("name") if isinstance(lbl, dict) else lbl).lower()
            for lbl in (pr.get("labels") or [])
        }
        if required_label.lower() not in labels:
            record["reason"] = "label_removed"
            stale.append(record)
            continue

        if age_hours is not None and age_hours > max_age_hours:
            record["reason"] = "ttl_expired"
            stale.append(record)
            continue

        record["reason"] = "active"
        active.append(record)

    return {"active": active, "stale": stale}


def render_janitor_summary(plan: dict[str, list[dict[str, Any]]], *, dry_run: bool) -> str:
    mode = "DRY RUN" if dry_run else "ENFORCE"
    lines = [
        f"## Preview Environment Janitor Summary ({mode})",
        "",
        f"- **Active previews kept:** `{len(plan['active'])}`",
        f"- **Stale previews identified:** `{len(plan['stale'])}`",
        "",
    ]
    if plan["stale"]:
        lines.extend(
            [
                "| PR | State Key | Age (hours) | Reason |",
                "| :--- | :--- | ---: | :--- |",
            ]
        )
        for item in plan["stale"]:
            age = "unknown" if item["age_hours"] is None else f"{item['age_hours']:.1f}"
            lines.append(
                f"| `#{item['pr_number']}` | `{item['state_key']}` | {age} | `{item['reason']}` |"
            )
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--s3-objects-json", type=Path, required=True)
    parser.add_argument("--pr-metadata-json", type=Path, required=True)
    parser.add_argument("--max-age-hours", type=float, default=72.0)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--output-json", type=Path, required=True)
    parser.add_argument("--summary-md", type=Path, default=None)
    args = parser.parse_args()

    s3_raw = json.loads(args.s3_objects_json.read_text(encoding="utf-8"))
    s3_objects = s3_raw.get("Contents") if isinstance(s3_raw, dict) else s3_raw
    if not isinstance(s3_objects, list):
        s3_objects = []

    pr_raw = json.loads(args.pr_metadata_json.read_text(encoding="utf-8"))
    pr_metadata = pr_raw if isinstance(pr_raw, dict) else {}

    plan = classify_previews(
        s3_objects=s3_objects,
        pr_metadata=pr_metadata,
        max_age_hours=args.max_age_hours,
    )
    args.output_json.write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
    if args.summary_md is not None:
        args.summary_md.write_text(
            render_janitor_summary(plan, dry_run=args.dry_run),
            encoding="utf-8",
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
