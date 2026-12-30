"""Unit contract tests enforcing specs/changes/archive/ lifecycle hygiene."""

from __future__ import annotations

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
CHANGES_DIR = REPO_ROOT / "specs" / "changes"
ARCHIVE_DIR = CHANGES_DIR / "archive"


def test_spec_archive_directory_exists_and_contains_valid_markdown() -> None:
    assert ARCHIVE_DIR.is_dir(), "specs/changes/archive/ directory must exist"
    archived = sorted(ARCHIVE_DIR.glob("*.md"))
    assert archived, "Expected at least one archived change plan under specs/changes/archive/"
    for plan in archived:
        text = plan.read_text(encoding="utf-8").strip()
        assert text, f"Archived change plan {plan.name} must not be empty"
        assert text.startswith("#"), f"Archived change plan {plan.name} must start with a Markdown heading"


def test_no_duplicate_slugs_between_active_and_archived_plans() -> None:
    active_names = {p.name for p in CHANGES_DIR.glob("*.md")}
    archived_names = {p.name for p in ARCHIVE_DIR.glob("*.md")}
    duplicates = sorted(active_names & archived_names)
    assert not duplicates, (
        f"Change plan(s) exist in both specs/changes/ and specs/changes/archive/: {duplicates}"
    )
