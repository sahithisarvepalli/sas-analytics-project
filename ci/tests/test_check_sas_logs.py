"""Tests for ci/check_sas_logs.py."""

from __future__ import annotations

import hashlib
import subprocess
from pathlib import Path

import check_sas_logs as logs
import pytest

RUN_LOG = "results/logs/src/pipeline/run_pipeline.log"
TEST_LOG = "results/logs/tests/test_a.log"
LOADED = "NOTE: [fetch_kaggle_data] PASS client_a: a.csv rows=3 sha256=x"


def git(root: Path, *args: str) -> None:
    subprocess.run(["git", *args], cwd=root, check=True, capture_output=True)


def write(root: Path, name: str, text: str) -> None:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def sha(root: Path, name: str) -> str:
    return hashlib.sha256((root / name).read_bytes()).hexdigest()


def log_text(root: Path, program: str, body: str) -> str:
    """A log as ondemand/save_logs.sas starts and ends it."""
    names = [f"{program}.sas", "config/datasets.csv"]
    for folder in ("src/pipeline", "src/macros"):
        names += [p.relative_to(root).as_posix() for p in (root / folder).glob("*.sas")]
    lines = [f"NOTE: [save_log] SOURCE {n} sha256={sha(root, n)}" for n in names]
    return "\n".join([*lines, body, f"NOTE: [save_log] END {program}", ""])


def save_run_log(root: Path, extra: str = "") -> None:
    body = f"{LOADED}\n{extra}\nNOTE: [run_pipeline] DONE. All steps passed."
    write(root, RUN_LOG, log_text(root, "src/pipeline/run_pipeline", body))


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    git(tmp_path, "init")
    for name in ("run_pipeline", "pipeline_config", "fetch_kaggle_data"):
        write(tmp_path, f"src/pipeline/{name}.sas", "run;\n")
    write(tmp_path, "src/macros/a.sas", "run;\n")
    write(
        tmp_path, "config/datasets.csv", "client_id,source_file,expected_rows\nclient_a,a.csv,3\n"
    )
    write(tmp_path, "tests/test_a.sas", "EXPECT-LOG: 1 ERROR [case]\n")
    save_run_log(tmp_path)
    write(tmp_path, TEST_LOG, log_text(tmp_path, "tests/test_a", "ERROR: [case] expected"))
    return tmp_path


def test_clean_logs_pass(repo: Path) -> None:
    result = logs.check(repo)
    assert result.violations == []
    assert result.checked == 2


@pytest.mark.parametrize("log", [RUN_LOG, TEST_LOG])
def test_missing_log_fails(repo: Path, log: str) -> None:
    (repo / log).unlink()
    (violation,) = logs.check(repo).violations
    assert violation.startswith(f"{log}: missing")


@pytest.mark.parametrize(
    "line",
    [
        "ERROR: bad",
        "ERROR 22-322: bad",
        "WARNING: bad",
        "NOTE: Variable x is uninitialized.",
        "NOTE: MERGE statement has more than one data set with repeats of BY values.",
        "NOTE: Character values have been converted to numeric values at the places given by:",
        "NOTE: Missing values were generated as a result of performing an operation on missing values.",
        "NOTE: Invalid data for age in line 2 1-3.",
        "NOTE: Invalid argument to function INPUT at line 1 column 1.",
        "NOTE: Division by zero detected at line 1 column 1.",
        "NOTE: LOST CARD.",
        "NOTE: SAS went to a new line when INPUT statement reached past the end of a line.",
        "NOTE: One or more lines were truncated.",
        "NOTE: At least one W.D format was too small for the number to be printed.",
        "NOTE: The execution of this query involves performing one or more Cartesian\n"
        "      product joins that can not be optimized.",
        "NOTE: The SAS System stopped processing this step because of errors.",
    ],
)
def test_undeclared_message_fails(repo: Path, line: str) -> None:
    save_run_log(repo, line)
    (violation,) = logs.check(repo).violations
    assert "not declared" in violation


@pytest.mark.parametrize(
    "line",
    [
        "NOTE: The data set WORK.A has 3 observations and 2 variables.",
        "NOTE: There were 3 observations read from the data set WORK.A.",
        "12   %put ERROR: echoed source;",
    ],
)
def test_ordinary_line_passes(repo: Path, line: str) -> None:
    save_run_log(repo, line)
    result = logs.check(repo)
    assert (result.violations, result.notes) == ([], [])


def test_review_note_is_shown_but_passes(repo: Path) -> None:
    save_run_log(repo, "NOTE: 4 observations with duplicate key values were deleted.")
    result = logs.check(repo)
    assert result.violations == []
    assert "duplicate key" in result.notes[0]


def test_declared_note_passes_only_with_its_count(repo: Path) -> None:
    write(repo, "src/pipeline/run_pipeline.sas", "EXPECT-LOG: 1 NOTE x is uninitialized\n")
    save_run_log(repo, "NOTE: Variable x is uninitialized.")
    write(repo, TEST_LOG, log_text(repo, "tests/test_a", "ERROR: [case] expected"))
    assert logs.check(repo).violations == []
    save_run_log(repo)
    assert "found 0" in logs.check(repo).violations[0]


@pytest.mark.parametrize(
    ("changed", "stale_logs"),
    [
        ("src/pipeline/run_pipeline.sas", 1),
        ("src/pipeline/fetch_kaggle_data.sas", 1),
        ("config/datasets.csv", 1),
        ("tests/test_a.sas", 1),
        ("src/macros/a.sas", 2),
        ("src/macros/new.sas", 2),
        ("src/pipeline/pipeline_config.sas", 2),
        ("docs/a.md", 0),
        ("ci/a.py", 0),
    ],
)
def test_changed_source_makes_log_stale(repo: Path, changed: str, stale_logs: int) -> None:
    path = repo / changed
    write(repo, changed, (path.read_text() if path.exists() else "") + "\n")
    violations = logs.check(repo).violations
    assert len(violations) == stale_logs
    assert all("stale" in v for v in violations)


def test_log_not_made_by_save_logs_fails(repo: Path) -> None:
    write(repo, TEST_LOG, "ERROR: [case] expected\n")
    assert "no SOURCE lines" in logs.check(repo).violations[0]


def test_log_cut_off_fails(repo: Path) -> None:
    path = repo / TEST_LOG
    path.write_text(path.read_text().replace("NOTE: [save_log] END tests/test_a\n", ""))
    assert "cut off" in logs.check(repo).violations[0]


def test_wrong_input_rows_fail(repo: Path) -> None:
    path = repo / RUN_LOG
    path.write_text(path.read_text().replace("rows=3 ", "rows=2 "))
    assert "not loaded with 3 rows" in logs.check(repo).violations[0]


def test_pipeline_without_done_fails(repo: Path) -> None:
    path = repo / RUN_LOG
    path.write_text(path.read_text().replace("DONE.", "x"))
    assert "did not reach DONE" in logs.check(repo).violations[0]


def test_result_file_must_match_the_log(repo: Path) -> None:
    name = "results/data/client_a/kpis.csv"
    write(repo, name, 'a,b\n1,"x\ny"\n2,z\n')
    assert "do not match" in logs.check(repo).violations[0]
    save_run_log(repo, f"NOTE: [export_results] OUTPUT {name} rows=2 sha256={sha(repo, name)}")
    assert logs.check(repo).violations == []
    write(repo, name, "a,b\n1,edited\n2,z\n")
    assert "do not match" in logs.check(repo).violations[0]


def test_log_without_program_fails(repo: Path) -> None:
    write(repo, "results/logs/tests/gone.log", "NOTE: ok\n")
    assert "no program" in logs.check(repo).violations[0]


def test_log_beside_program_fails(repo: Path) -> None:
    write(repo, "tests/test_a.log", "NOTE: ok\n")
    assert "move it to" in logs.check(repo).violations[0]


def test_user_id_fails_until_fixed(repo: Path) -> None:
    save_run_log(repo, "Filename=/home/u12345678/a.csv,\nOwner Name=u12345678")
    assert len(logs.check(repo).violations) == 2
    assert logs.fix([repo / RUN_LOG], repo) == 1
    assert "Filename=~/a.csv,\nOwner Name=sas-user\n" in (repo / RUN_LOG).read_text()
    assert logs.check(repo).violations == []


def test_login_in_log_fails_without_printing_it(repo: Path) -> None:
    secret = "KGAT_" + "a1" * 12
    save_run_log(repo, f"NOTE: {secret}")
    violations = logs.check(repo).violations
    assert "Kaggle token" in violations[0]
    assert secret not in violations[0]


def test_source_that_is_not_in_the_repo_fails(repo: Path) -> None:
    path = repo / TEST_LOG
    line = f"NOTE: [save_log] SOURCE src/macros/gone.sas sha256={'0' * 64}\n"
    path.write_text(line + path.read_text())
    assert "not in the repo" in logs.check(repo).violations[0]
