"""Tests for ci/check_repo_guardrails.py and config/datasets.csv."""

from __future__ import annotations

import csv
import subprocess
from pathlib import Path

import check_repo_guardrails as guardrails
import pytest

ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    subprocess.run(["git", "init"], cwd=tmp_path, check=True, capture_output=True)
    return tmp_path


def add(root: Path, name: str, text: str = "x\n") -> None:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    subprocess.run(["git", "add", "-f", name], cwd=root, check=True, capture_output=True)


def test_missing_path_fails(repo: Path) -> None:
    assert guardrails.check(repo, ["README.md"]) == ["missing required path: README.md"]


def test_committed_data_fails(repo: Path) -> None:
    add(repo, "data/raw/client_a/insurance.csv")
    assert "must not be committed" in guardrails.check(repo, [])[0]


def test_committed_kaggle_login_fails(repo: Path) -> None:
    add(repo, "config/kaggle.json", '{"username": "u", "key": "' + "0f" * 16 + '"}')
    assert len(guardrails.check(repo, [])) == 2


@pytest.mark.parametrize(
    "text",
    [
        "KGAT_" + "0a" * 16,
        "Authorization: Basic " + "QUJD" * 8,
        "Authorization: Bearer " + "x" * 24,
        "ghp_" + "a" * 36,
        "AKIA" + "A" * 16,
    ],
)
def test_secret_is_found(text: str) -> None:
    assert guardrails.find_secrets(text)


def test_made_up_test_logins_are_not_secrets() -> None:
    assert guardrails.find_secrets("Basic dXNlcjprZXk= and Bearer KGAT_demo") == []


def test_datasets_config_is_complete() -> None:
    with (ROOT / "config/datasets.csv").open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    assert [r["client_id"] for r in rows] == ["client_a", "client_b"]
    for row in rows:
        blank = {k for k, v in row.items() if not v} - {"dataset_version"}
        assert not blank
        assert int(row["expected_rows"]) > 0
