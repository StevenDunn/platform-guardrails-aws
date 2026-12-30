"""Unit tests for the deterministic fail-closed verification gate (scripts/verify.py)."""

import importlib.util
from pathlib import Path

import pytest

_VERIFY_PATH = Path(__file__).resolve().parent.parent / "scripts" / "verify.py"
_SPEC = importlib.util.spec_from_file_location("verify", _VERIFY_PATH)
assert _SPEC is not None and _SPEC.loader is not None
verify = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(verify)


def test_scan_secrets_passes_on_clean_tree(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    (tmp_path / "main.tf").write_text('resource "aws_iam_role" "this" {}\n', encoding="utf-8")
    monkeypatch.chdir(tmp_path)

    assert verify.scan_secrets() == []


def test_scan_secrets_flags_access_key_id(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    synthetic_key = "AKIA" + "0" * 16
    (tmp_path / "leak.txt").write_text(f"key = {synthetic_key}\n", encoding="utf-8")
    monkeypatch.chdir(tmp_path)

    hits = verify.scan_secrets()
    assert len(hits) == 1
    assert "leak.txt:1" in hits[0]


def test_scan_secrets_flags_secret_access_key_assignment(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    synthetic_line = "aws_secret_" + "access_key = 'synthetic-not-real'\n"
    (tmp_path / "leak.tfvars").write_text(synthetic_line, encoding="utf-8")
    monkeypatch.chdir(tmp_path)

    hits = verify.scan_secrets()
    assert len(hits) == 1
    assert "leak.tfvars:1" in hits[0]


def test_scan_secrets_skips_ignored_directories(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    synthetic_key = "AKIA" + "9" * 16
    for skip_dir in (".git", ".terraform", "__pycache__", ".venv"):
        d = tmp_path / skip_dir
        d.mkdir()
        (d / "ignored.txt").write_text(synthetic_key, encoding="utf-8")
    monkeypatch.chdir(tmp_path)

    assert verify.scan_secrets() == []


def test_validate_json_configs_passes_valid_repo_configs() -> None:
    assert verify.validate_json_configs() == []


def test_validate_json_configs_flags_malformed_json(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    gemini_dir = tmp_path / ".gemini"
    gemini_dir.mkdir()
    (gemini_dir / "hooks.json").write_text('i{"hooks": {}}\n', encoding="utf-8")
    monkeypatch.chdir(tmp_path)

    errors = verify.validate_json_configs()
    assert len(errors) == 1
    assert ".gemini/hooks.json" in errors[0]


def test_scan_secrets_flags_temp_aws_and_github_tokens(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    temp_aws_key = "ASIA" + "1" * 16
    classic_gh = "ghp_" + "a" * 36
    fine_gh = "github_pat_" + "B" * 24
    (tmp_path / "leaks.txt").write_text(
        f"{temp_aws_key}\n{classic_gh}\n{fine_gh}\n",
        encoding="utf-8",
    )
    monkeypatch.chdir(tmp_path)

    hits = verify.scan_secrets()
    assert len(hits) == 3
    assert any("leaks.txt:1" in h for h in hits)
    assert any("leaks.txt:2" in h for h in hits)
    assert any("leaks.txt:3" in h for h in hits)


def test_verify_natively_discovers_all_module_tftest_suites() -> None:
    repo_root = Path(__file__).resolve().parents[1]
    discovered = sorted(
        p.relative_to(repo_root).as_posix()
        for p in verify.discover_terraform_test_dirs(repo_root / "infra")
    )
    expected = [
        "infra/modules/aws-security-baseline",
        "infra/modules/github-oidc-role",
        "infra/modules/guarded-ecr-repo",
        "infra/modules/guarded-ecs-fargate",
        "infra/modules/guarded-kms-key",
        "infra/modules/guarded-s3-bucket",
        "infra/modules/guarded-security-group",
        "infra/modules/guarded-vpc",
        "infra/modules/org-scp-guardrails",
        "infra/modules/workload-foundation",
    ]
    assert discovered == expected

