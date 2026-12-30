"""Higher-scope E2E tests enforcing CI workflow supply-chain pinning and hygiene."""

from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path

try:
    import yaml
except ModuleNotFoundError:  # pragma: no cover - installed in higher-scope-tests.yml
    yaml = None

REPO_ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS_DIR = REPO_ROOT / ".github" / "workflows"
SHA_PIN_RE = re.compile(r"^[^@\s]+@[0-9a-f]{40}$")
USES_RE = re.compile(r"^\s*-?\s*uses:\s*([^\s#]+)")


def test_all_workflows_enforce_supply_chain_pinning_and_hygiene_e2e() -> None:
    workflows = sorted(WORKFLOWS_DIR.glob("*.yml"))
    assert len(workflows) >= 7, f"Expected all repo workflows under {WORKFLOWS_DIR}"
    assert not (WORKFLOWS_DIR / "terraform.yml").exists(), (
        "Duplicate starter terraform.yml must remain deleted (ADR-0016)"
    )

    for wf_path in workflows:
        text = wf_path.read_text(encoding="utf-8")
        assert "pull_request_target" not in text, f"{wf_path.name} must not use pull_request_target"
        if yaml is not None:
            data = yaml.safe_load(text)
            assert isinstance(data, dict) and data.get("jobs"), f"{wf_path.name} invalid YAML or no jobs"
            jobs = data["jobs"]
            has_concurrency = "concurrency" in data or any("concurrency" in j for j in jobs.values())
            assert has_concurrency, f"{wf_path.name} missing concurrency configuration"
            for job_id, job_cfg in jobs.items():
                timeout = job_cfg.get("timeout-minutes")
                assert isinstance(timeout, int) and 1 <= timeout <= 30, (
                    f"{wf_path.name} ({job_id}) invalid timeout-minutes: {timeout!r}"
                )
                for step in job_cfg.get("steps") or []:
                    uses = step.get("uses")
                    if not uses or str(uses).startswith("./"):
                        continue
                    assert SHA_PIN_RE.match(str(uses)), (
                        f"{wf_path.name} ({job_id}) mutable action ref: {uses}"
                    )
                    if str(uses).startswith("actions/checkout@"):
                        step_with = step.get("with") or {}
                        assert step_with.get("persist-credentials") is False, (
                            f"{wf_path.name} ({job_id}) checkout missing persist-credentials: false"
                        )
        else:
            for lineno, line in enumerate(text.splitlines(), 1):
                match = USES_RE.match(line)
                if match and not match.group(1).startswith("./"):
                    assert SHA_PIN_RE.match(match.group(1)), (
                        f"{wf_path.name}:{lineno} mutable action ref: {match.group(1)}"
                    )


def test_verify_hook_scope_passes_as_subprocess_e2e() -> None:
    env = os.environ.copy()
    env.pop("VERIFY_STRICT_TOOLS", None)
    proc = subprocess.run(
        [sys.executable, str(REPO_ROOT / "scripts" / "verify.py"), "--scope", "hook"],
        cwd=REPO_ROOT,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert proc.returncode == 0, f"stdout={proc.stdout}\nstderr={proc.stderr}"
