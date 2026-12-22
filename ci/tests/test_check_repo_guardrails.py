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


def test_every_client_is_pinned_and_mapped() -> None:
    def read(name: str) -> list[dict[str, str]]:
        with (ROOT / name).open(newline="", encoding="utf-8") as f:
            return list(csv.DictReader(f))

    column_map = read("config/column_map.csv")
    targets = [r["target_column"] for r in column_map if r["client_id"] == "*"]
    assert len(targets) == len(set(targets))
    for dataset in read("config/datasets.csv"):
        # SAS does not check a blank hash.
        assert dataset["sha256"]
        own = [r for r in column_map if r["client_id"] == dataset["client_id"]]
        assert {r["target_column"] for r in own} <= set(targets)
        # The download check and the mapping must ask for the same columns.
        mapped = {r["source_column"] for r in own if r["source_column"]}
        assert mapped == set(dataset["required_columns"].split("|"))
