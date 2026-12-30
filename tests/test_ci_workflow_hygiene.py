"""Unit contract tests enforcing CI workflow supply-chain pinning and hygiene (ADR-0016)."""

from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS_DIR = REPO_ROOT / ".github" / "workflows"
USES_RE = re.compile(r"^\s*-?\s*uses:\s*([^\s#]+)")
SHA_PIN_RE = re.compile(r"^[^@\s]+@[0-9a-f]{40}$")
TIMEOUT_RE = re.compile(r"^\s+timeout-minutes:\s*(\d+)\s*$")


def _all_workflows() -> list[Path]:
    return sorted(WORKFLOWS_DIR.glob("*.yml"))


def test_duplicate_starter_terraform_workflow_removed() -> None:
    assert not (WORKFLOWS_DIR / "terraform.yml").exists(), (
        "Duplicate starter .github/workflows/terraform.yml must not coexist with "
        "terraform-plan-dev.yml and drift-detection.yml (ADR-0016)."
    )


def test_every_workflow_pins_actions_to_full_commit_sha() -> None:
    workflows = _all_workflows()
    assert workflows, "Expected at least one workflow under .github/workflows/"
    for wf_path in workflows:
        for lineno, line in enumerate(wf_path.read_text(encoding="utf-8").splitlines(), 1):
            match = USES_RE.match(line)
            if not match:
                continue
            ref = match.group(1)
            if ref.startswith("./"):
                continue
            assert SHA_PIN_RE.match(ref), (
                f"{wf_path.name}:{lineno} uses mutable ref '{ref}'; "
                "pin to a 40-character commit SHA."
            )


def test_every_checkout_disables_persist_credentials() -> None:
    for wf_path in _all_workflows():
        lines = wf_path.read_text(encoding="utf-8").splitlines()
        for idx, line in enumerate(lines):
            match = USES_RE.match(line)
            if not match or not match.group(1).startswith("actions/checkout@"):
                continue
            # Inspect subsequent lines until the next step ("- ") or dedent
            window = "\n".join(lines[idx + 1 : idx + 8])
            assert "persist-credentials: false" in window, (
                f"{wf_path.name}:{idx + 1} actions/checkout missing 'persist-credentials: false'"
            )


def test_every_job_has_timeout_and_workflow_has_concurrency() -> None:
    for wf_path in _all_workflows():
        lines = wf_path.read_text(encoding="utf-8").splitlines()
        text = "\n".join(lines)
        assert re.search(r"^\s*concurrency:\s*$", text, re.MULTILINE), (
            f"{wf_path.name} must define a workflow-level or job-level concurrency group"
        )
        runs_on_count = sum(1 for line in lines if re.match(r"^\s+runs-on:\s*", line))
        timeouts = [int(m.group(1)) for line in lines if (m := TIMEOUT_RE.match(line))]
        assert runs_on_count >= 1, f"{wf_path.name} defines no jobs"
        assert len(timeouts) >= runs_on_count, (
            f"{wf_path.name} has {runs_on_count} job(s) but only {len(timeouts)} timeout-minutes entries"
        )
        for timeout in timeouts:
            assert 1 <= timeout <= 30, f"{wf_path.name} timeout-minutes={timeout} out of range 1..30"


def test_higher_scope_tests_workflow_matches_v0_12_0_contract() -> None:
    wf_path = WORKFLOWS_DIR / "higher-scope-tests.yml"
    text = wf_path.read_text(encoding="utf-8")
    assert "cancel-in-progress: ${{ github.event_name == 'pull_request' }}" in text
    assert "timeout-minutes: 10" in text
    assert "persist-credentials: false" in text
    assert "~/.cache/pip" in text
    assert "pyyaml==6.0.2" in text
    assert 'VERIFY_STRICT_TOOLS: "true"' in text
