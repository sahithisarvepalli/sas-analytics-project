"""The checks that could fail silently: a broken one passes a bad SAS run or publishes data."""

import hashlib
import subprocess
from pathlib import Path

import check_repo_guardrails
import check_sas_logs
import pytest

PROGRAM = "src/pipeline/run_pipeline"
LOG = f"results/logs/{PROGRAM}.log"


def write(root: Path, name: str, text: str) -> None:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def save_log(root: Path, message: str = "") -> None:
    """Write a log of the current files, as ondemand/save_logs.sas does."""
    lines = [
        f"NOTE: [save_log] SOURCE {name} sha256={hashlib.sha256((root / name).read_bytes()).hexdigest()}"
        for name in (f"{PROGRAM}.sas", "config/source_files.csv")
    ]
    lines += [
        "NOTE: [fetch_kaggle_data] PASS client_a: a.csv rows=3 sha256=x",
        message,
        "NOTE: [run_pipeline] DONE.",
        f"NOTE: [save_log] END {PROGRAM}",
    ]
    write(root, LOG, "\n".join(lines) + "\n")


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    subprocess.run(["git", "init", "-q"], cwd=tmp_path, check=True)
    write(tmp_path, f"{PROGRAM}.sas", "run;\n")
    write(
        tmp_path,
        "config/source_files.csv",
        "client_id,source_file,expected_rows\nclient_a,a.csv,3\n",
    )
    save_log(tmp_path)
    return tmp_path


def problems(repo: Path) -> str:
    return "\n".join(check_sas_logs.check(repo).violations)


def test_good_log_passes(repo: Path) -> None:
    assert problems(repo) == ""


@pytest.mark.parametrize(
    "message", ["ERROR: bad", "WARNING: bad", "NOTE: Missing values were generated"]
)
def test_sas_problem_fails(repo: Path, message: str) -> None:
    save_log(repo, message)
    assert "not declared" in problems(repo)


def test_log_of_older_code_fails(repo: Path) -> None:
    write(repo, f"{PROGRAM}.sas", "run; /* changed */\n")
    assert "stale" in problems(repo)


def test_unfinished_log_fails(repo: Path) -> None:
    lines = (repo / LOG).read_text(encoding="utf-8").splitlines()
    write(repo, LOG, "\n".join(lines[:-2]) + "\n")
    assert "cut off" in problems(repo)
    assert "did not reach DONE" in problems(repo)


def test_case_that_did_not_run_fails(repo: Path) -> None:
    write(repo, f"{PROGRAM}.sas", "%expect(case=1)\n%expect(case=2)\n")
    save_log(repo, "NOTE: [run_pipeline] PASS 1")
    assert "1 of 2 test cases passed" in problems(repo)


def test_result_file_that_was_not_committed_fails(repo: Path) -> None:
    save_log(
        repo, f"NOTE: [export_results] OUTPUT results/data/a/kpis.csv rows=1 sha256={'0' * 64}"
    )
    assert "not in the repo" in problems(repo)


def test_login_in_log_fails_without_printing_it(repo: Path) -> None:
    secret = "KGAT_" + "a1" * 12
    save_log(repo, f"NOTE: {secret}")
    assert "Kaggle token" in problems(repo)
    assert secret not in problems(repo)


@pytest.mark.parametrize(
    ("name", "text", "problem"),
    [
        ("results/data/a/ok.csv", "month,claims,paid_total\n2023-01-01,11,5.00\n", ""),
        ("results/data/a/small.csv", "month,claims\n2023-01-01,10\n", "fewer than 11 claims"),
        ("results/data/a/rows.csv", "age,sex,charges\n19,female,16884.92\n", "not a summary"),
        ("docs/insurance.csv", "age,sex\n19,female\n", "never committed"),
    ],
)
def test_source_data_and_small_groups_fail(repo: Path, name: str, text: str, problem: str) -> None:
    write(repo, name, text)
    found = "\n".join(check_repo_guardrails.check(repo, required=[]))
    assert problem in found if problem else found == ""


def test_result_column_that_holds_only_a_default_fails(repo: Path) -> None:
    write(
        repo,
        "config/column_map.csv",
        "client_id,file_role,source_column,target_column,default_value\n"
        "*,claims,,in_network,True\n*,claims,,service_date,2023-01-01\n"
        "a,claims,Date,service_date,\n",
    )
    write(repo, "results/data/a/monthly.csv", "month,claims,paid_total\n2023-01-01,11,5.00\n")
    write(repo, "results/data/a/network.csv", "in_network,claims,paid_total\nTrue,11,5.00\n")
    found = check_repo_guardrails.check(repo, required=[])
    assert found == [
        "results/data/a/network.csv: holds only a default, the source has no data for: in_network"
    ]
