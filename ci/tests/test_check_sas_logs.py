"""Tests for ci/check_sas_logs.py."""

from __future__ import annotations

import subprocess
from pathlib import Path

import check_sas_logs as logs
import pytest

RUN_LOG = "results/logs/src/pipeline/run_pipeline.log"


def git(root: Path, *args: str) -> None:
    subprocess.run(["git", *args], cwd=root, check=True, capture_output=True)


def write(root: Path, name: str, text: str) -> None:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def commit(root: Path) -> None:
    git(root, "add", "-A")
    git(root, "commit", "-m", "x")


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    git(tmp_path, "init")
    git(tmp_path, "config", "user.email", "t@example.com")
    git(tmp_path, "config", "user.name", "t")
    git(tmp_path, "config", "commit.gpgsign", "false")
    for name in ("run_pipeline", "pipeline_config", "fetch_kaggle_data"):
        write(tmp_path, f"src/pipeline/{name}.sas", "run;\n")
    write(tmp_path, "src/macros/a.sas", "run;\n")
    write(tmp_path, "config/datasets.csv", "a\n")
    write(tmp_path, "tests/test_a.sas", "EXPECT-LOG: 1 ERROR [case]\n")
    write(tmp_path, RUN_LOG, "NOTE: ok\n")
    write(tmp_path, "results/logs/tests/test_a.log", "ERROR: [case] expected\n")
    commit(tmp_path)
    return tmp_path


def test_clean_logs_pass(repo: Path) -> None:
    result = logs.check(repo)
    assert result.violations == []
    assert result.checked == 2


@pytest.mark.parametrize("line", ["ERROR: bad", "ERROR 22-322: bad", "WARNING: bad"])
def test_undeclared_message_fails(repo: Path, line: str) -> None:
    write(repo, RUN_LOG, line + "\n")
    assert "not declared" in logs.check(repo).violations[0]


def test_missing_declared_line_fails(repo: Path) -> None:
    write(repo, "results/logs/tests/test_a.log", "NOTE: ok\n")
    assert "found 0" in logs.check(repo).violations[0]


@pytest.mark.parametrize(
    ("changed", "stale_logs"),
    [
        ("src/pipeline/run_pipeline.sas", 1),
        ("src/pipeline/fetch_kaggle_data.sas", 1),
        ("config/datasets.csv", 1),
        ("tests/test_a.sas", 1),
        ("src/macros/a.sas", 2),
        ("src/pipeline/pipeline_config.sas", 2),
    ],
)
@pytest.mark.parametrize("committed", [True, False])
def test_changed_source_makes_log_stale(
    repo: Path, changed: str, stale_logs: int, committed: bool
) -> None:
    path = repo / changed
    path.write_text(path.read_text() + "* changed;\n")
    if committed:
        commit(repo)
    violations = logs.check(repo).violations
    assert len(violations) == stale_logs
    assert all("stale" in v for v in violations)


def test_log_without_program_fails(repo: Path) -> None:
    write(repo, "results/logs/tests/gone.log", "NOTE: ok\n")
    assert "no program" in logs.check(repo).violations[0]


def test_log_beside_program_fails(repo: Path) -> None:
    write(repo, "tests/test_a.log", "NOTE: ok\n")
    assert "move it to" in logs.check(repo).violations[0]


def test_user_id_fails_until_fixed(repo: Path) -> None:
    write(repo, RUN_LOG, "Filename=/home/u12345678/a.csv,\nOwner Name=u12345678\n")
    assert len(logs.check(repo).violations) == 2
    assert logs.fix([repo / RUN_LOG], repo) == 1
    assert (repo / RUN_LOG).read_text() == "Filename=~/a.csv,\nOwner Name=sas-user\n"
    assert logs.check(repo).violations == []


def test_login_in_log_fails_without_printing_it(repo: Path) -> None:
    secret = "KGAT_" + "a1" * 12
    write(repo, RUN_LOG, f"NOTE: {secret}\n")
    violations = logs.check(repo).violations
    assert "Kaggle token" in violations[0]
    assert secret not in violations[0]
