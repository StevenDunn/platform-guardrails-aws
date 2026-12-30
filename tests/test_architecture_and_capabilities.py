"""Unit contract tests for docs/ARCHITECTURE.md and living capability baselines."""

from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
ARCH_DOC = REPO_ROOT / "docs" / "ARCHITECTURE.md"
CAPABILITIES_DIR = REPO_ROOT / "specs" / "capabilities"
LINK_RE = re.compile(r"\[[^\]]+\]\(([^)]+)\)")


def test_architecture_doc_exists_with_required_sections_and_valid_links() -> None:
    assert ARCH_DOC.is_file(), "docs/ARCHITECTURE.md is required by AGENTS.md Rule 8"
    text = ARCH_DOC.read_text(encoding="utf-8")

    for heading in (
        "## 1. High-Level System Boundaries",
        "## 2. Terraform Root Environments",
        "## 3. Reusable Guarded Modules",
        "## 4. CI/CD & Verification Pipelines",
    ):
        assert heading in text, f"docs/ARCHITECTURE.md missing section '{heading}'"

    # Verify every infra/envs/* root and infra/modules/* module is documented
    for env_dir in sorted((REPO_ROOT / "infra" / "envs").iterdir()):
        if env_dir.is_dir():
            assert f"infra/envs/{env_dir.name}" in text, (
                f"docs/ARCHITECTURE.md missing Terraform root infra/envs/{env_dir.name}"
            )
    for mod_dir in sorted((REPO_ROOT / "infra" / "modules").iterdir()):
        if mod_dir.is_dir():
            assert mod_dir.name in text, (
                f"docs/ARCHITECTURE.md missing reusable module '{mod_dir.name}'"
            )

    # Verify all relative markdown links resolve to real files or directories
    for target in LINK_RE.findall(text):
        if target.startswith(("http://", "https://", "#", "mailto:")):
            continue
        clean = target.split("#", 1)[0]
        resolved = (ARCH_DOC.parent / clean).resolve()
        assert resolved.exists(), f"docs/ARCHITECTURE.md has broken relative link: {target}"


def test_capability_index_when_present_lists_all_capabilities() -> None:
    index_path = CAPABILITIES_DIR / "INDEX.md"
    if not index_path.is_file():
        return
    index_text = index_path.read_text(encoding="utf-8")
    for cap_file in sorted(CAPABILITIES_DIR.glob("*.md")):
        if cap_file.name == "INDEX.md":
            continue
        assert cap_file.name in index_text, (
            f"specs/capabilities/INDEX.md missing link to {cap_file.name}"
        )
    for target in LINK_RE.findall(index_text):
        if target.startswith(("http://", "https://", "#", "mailto:")):
            continue
        clean = target.split("#", 1)[0]
        resolved = (index_path.parent / clean).resolve()
        assert resolved.exists(), f"specs/capabilities/INDEX.md has broken link: {target}"
