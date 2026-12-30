"""Unit contract tests for mise.toml toolchain lockstep and DevEx tasks."""

from __future__ import annotations

import re
import tomllib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
MISE_TOML = REPO_ROOT / "mise.toml"
VERIFY_YML = REPO_ROOT / ".github" / "workflows" / "verify.yml"


def test_mise_tflint_matches_verify_workflow_version() -> None:
    mise_data = tomllib.loads(MISE_TOML.read_text(encoding="utf-8"))
    verify_text = VERIFY_YML.read_text(encoding="utf-8")
    match = re.search(r'tflint_version:\s*"v?([0-9]+\.[0-9]+\.[0-9]+)"', verify_text)
    assert match is not None, "verify.yml must pin an explicit tflint_version"
    assert mise_data["tools"]["tflint"] == match.group(1), (
        f"mise.toml tflint={mise_data['tools']['tflint']!r} out of lockstep with verify.yml {match.group(1)!r}"
    )


def test_mise_declares_v0_12_0_devex_tasks() -> None:
    mise_data = tomllib.loads(MISE_TOML.read_text(encoding="utf-8"))
    tasks = mise_data.get("tasks", {})
    expected = {
        "verify-hook": "scripts/verify.py --scope hook",
        "verify": "scripts/verify.py",
        "verify-integration": "scripts/verify.py --scope integration",
        "verify-all": "scripts/verify.py --scope all",
        "setup-hooks": "core.hooksPath .githooks",
        "doctor": "scripts/verify.py --doctor",
        "new-slice": "scripts/scaffold.py slice",
        "new-adr": "scripts/scaffold.py adr",
        "check-pr": "scripts/check_pr_governance.py --git-diff-base origin/main",
    }
    for task_name, expected_fragment in expected.items():
        assert task_name in tasks, f"mise.toml missing task '{task_name}'"
        assert expected_fragment in tasks[task_name]["run"], (
            f"mise.toml task '{task_name}' missing expected command fragment '{expected_fragment}'"
        )
