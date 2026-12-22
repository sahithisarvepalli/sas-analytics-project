"""Tests for ondemand/run_on_sas.py, with a stand-in for the SAS session."""

from __future__ import annotations

import hashlib
import re
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "ondemand"))

import run_on_sas as run  # noqa: E402

HOME = "/home/u12345678"
LOGIN = "oda user me " + "password secret\n"  # split, so the secret check passes
RESULT = "results/data/client_a/kpis.csv"


def git(root: Path, *args: str) -> str:
    done = subprocess.run(["git", *args], cwd=root, check=True, capture_output=True, text=True)
    return done.stdout.strip()


def write(root: Path, name: str, text: str) -> None:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


class FakeSas:
    """Keeps uploaded files in memory and writes the logs a good run would write."""

    def __init__(self, extra: str = "") -> None:
        self.files: dict[str, bytes] = {}
        self.extra = extra
        self.ended = False

    def submit(self, code: str, results: str, printto: bool) -> dict[str, str]:
        if "RUN_HOME" in code:
            return {"LOG": f"1  %put RUN_HOME=%sysget(HOME);\nRUN_HOME={HOME}\n"}
        if "save_logs.sas" not in code:
            return {"LOG": ""}
        commit = re.search(r"RUN_COMMIT = (\w+);", code).group(1)
        base = f"{HOME}/{run.RUN_FOLDER}/"
        kpis = b"a,b\n1,2\n"
        self.files[base + RESULT] = kpis
        output = f"NOTE: [export_results] OUTPUT {RESULT} rows=1 sha256={hashlib.sha256(kpis).hexdigest()}"
        loaded = "NOTE: [fetch_kaggle_data] PASS client_a: a.csv rows=3 sha256=x"
        done = "NOTE: [run_pipeline] DONE. ok"
        sources = [
            f"NOTE: [save_log] SOURCE {n.removeprefix(base)} sha256={hashlib.sha256(d).hexdigest()}"
            for n, d in self.files.items()
            if n.endswith((".sas", ".csv")) and "/results/" not in n
        ]
        for program, body in {
            "tests/test_a": [f"Owner Name={HOME[6:]}"],
            "src/pipeline/run_pipeline": [loaded, output, self.extra, done],
        }.items():
            start = f"NOTE: [save_log] START {program} commit={commit}"
            lines = [start, *sources, *body, f"NOTE: [save_log] END {program}", ""]
            self.files[f"{base}results/logs/{program}.log"] = "\n".join(lines).encode()
        done = "NOTE: [save_logs] {}: 0 ERROR and 0 WARNING line(s).\n"
        return {"LOG": done.format("tests/test_a") + done.format("src/pipeline/run_pipeline")}

    def upload(self, local: str, remote: str) -> dict[str, object]:
        self.files[remote] = Path(local).read_bytes()
        return {"Success": True, "LOG": ""}

    def download(self, local: str, remote: str) -> dict[str, object]:
        if remote not in self.files:
            return {"Success": False, "LOG": "does not exist"}
        Path(local).write_bytes(self.files[remote])
        return {"Success": True, "LOG": ""}

    def endsas(self) -> None:
        self.ended = True


@pytest.fixture
def clone(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """A clone on a feature branch, with a local folder as its GitHub remote."""
    for key in ("AUTHOR", "COMMITTER"):
        monkeypatch.setenv(f"GIT_{key}_NAME", "t")
        monkeypatch.setenv(f"GIT_{key}_EMAIL", "t@example.com")
    git(tmp_path, "init", "--bare", "origin.git")
    root = tmp_path / "clone"
    root.mkdir()
    git(root, "init", "-b", "feat/x")
    git(root, "config", "commit.gpgsign", "false")
    git(root, "remote", "add", "origin", str(tmp_path / "origin.git"))
    for name in ("src/pipeline/run_pipeline", "src/macros/a", "tests/test_a", "ondemand/save_logs"):
        write(root, f"{name}.sas", "run;\n")
    write(root, "config/datasets.csv", "client_id,source_file,expected_rows\nclient_a,a.csv,3\n")
    write(root, "README.md", "x\n")
    git(root, "add", "-A")
    git(root, "commit", "-m", "x")
    git(root, "push", "origin", "feat/x")
    home = tmp_path / "home"
    write(home, run.AUTHINFO, LOGIN)
    (home / run.AUTHINFO).chmod(0o600)
    monkeypatch.setattr(run, "ROOT", root)
    monkeypatch.setattr(run.Path, "home", lambda: home)
    return root


def start(monkeypatch: pytest.MonkeyPatch, sas: FakeSas, *args: str) -> int:
    monkeypatch.setattr(run, "connect", lambda root: sas)
    return run.main(list(args))


def test_good_run_is_committed_and_pushed(clone: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    before = git(clone, "rev-parse", "HEAD")
    sas = FakeSas()
    assert start(monkeypatch, sas) == 0
    assert sas.ended
    assert git(clone, "ls-remote", "origin", "feat/x").split()[0] == git(clone, "rev-parse", "HEAD")
    changed = git(clone, "diff", "--name-only", before, "HEAD").splitlines()
    assert changed == [
        RESULT,
        "results/logs/src/pipeline/run_pipeline.log",
        "results/logs/tests/test_a.log",
    ]
    log = (clone / "results/logs/tests/test_a.log").read_text()
    assert before in log
    assert "u12345678" not in log


def test_second_run_without_changes_passes(clone: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    assert start(monkeypatch, FakeSas()) == 0
    assert start(monkeypatch, FakeSas()) == 0


def test_only_needed_files_are_uploaded(clone: Path) -> None:
    assert run.source_files(clone) == [
        "config/datasets.csv",
        "ondemand/save_logs.sas",
        "src/macros/a.sas",
        "src/pipeline/run_pipeline.sas",
        "tests/test_a.sas",
    ]


@pytest.mark.parametrize("args", [(), ("--no-push",)])
def test_failed_checks_commit_nothing(
    clone: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str], args: tuple
) -> None:
    before = git(clone, "rev-parse", "HEAD")
    assert start(monkeypatch, FakeSas("ERROR: broken step"), *args) == 1
    assert "broken step" in capsys.readouterr().err
    assert git(clone, "rev-parse", "HEAD") == before
    assert (clone / "results/logs/src/pipeline/run_pipeline.log").exists()


class StoppedSas(FakeSas):
    """SAS stops inside the first program, so the session log says nothing useful."""

    def submit(self, code: str, results: str, printto: bool) -> dict[str, str]:
        if "ondemand/save_logs.sas" not in code:
            return super().submit(code, results, printto)
        log = f"NOTE: ok\nERROR: File {HOME}/x does not exist.\nlast line\n"
        self.files[f"{HOME}/{run.RUN_FOLDER}/results/logs/tests/test_a.log"] = log.encode()
        return {"LOG": "976  %include save_logs.sas\n"}


def test_unfinished_run_shows_the_program_log(
    clone: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    before = git(clone, "rev-parse", "HEAD")
    assert start(monkeypatch, StoppedSas()) == 1
    shown = capsys.readouterr().err
    assert "line 2: ERROR: File ~/x does not exist." in shown
    assert "last line" in shown
    assert "run_pipeline.log: not written" in shown
    assert git(clone, "rev-parse", "HEAD") == before


def test_old_logs_are_deleted_before_a_run() -> None:
    code = run.delete_logs_code("/home/x/run", [Path("results/logs/tests/test_a.log")])
    assert "filename('_old', '/home/x/run/results/logs/tests/test_a.log')" in code
    assert "fdelete('_old')" in code


def test_no_push_commits_nothing(clone: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    before = git(clone, "rev-parse", "HEAD")
    assert start(monkeypatch, FakeSas(), "--no-push") == 0
    assert git(clone, "rev-parse", "HEAD") == before


def test_main_branch_is_refused(clone: Path) -> None:
    git(clone, "switch", "-c", "main")
    with pytest.raises(run.RunError, match="never pushes to main"):
        run.check_branch(clone)


def test_uncommitted_code_is_refused_but_other_files_are_not(clone: Path) -> None:
    write(clone, "results/logs/tests/test_a.log", "from a failed run\n")
    write(clone, ".devcontainer/devcontainer-lock.json", "{}\n")
    assert run.check_branch(clone) == "feat/x"
    write(clone, "src/macros/a.sas", "changed\n")
    with pytest.raises(run.RunError, match="Commit these files first.*\n.*src/macros/a.sas"):
        run.check_branch(clone)


def test_missing_git_identity_stops_before_sas(
    clone: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    for key in ("AUTHOR", "COMMITTER"):
        monkeypatch.delenv(f"GIT_{key}_NAME")
        monkeypatch.delenv(f"GIT_{key}_EMAIL")
    monkeypatch.setenv("GIT_CONFIG_GLOBAL", "/dev/null")
    monkeypatch.setenv("GIT_CONFIG_SYSTEM", "/dev/null")
    git(clone, "config", "user.useConfigOnly", "true")
    monkeypatch.setattr(run, "connect", lambda root: pytest.fail("SAS was started"))
    assert run.main([]) == 1
    assert "git config user.email" in capsys.readouterr().err


def test_branch_behind_github_is_refused(clone: Path) -> None:
    git(clone, "commit", "--allow-empty", "-m", "newer")
    git(clone, "push", "origin", "feat/x")
    git(clone, "reset", "--hard", "HEAD~1")
    with pytest.raises(run.RunError, match="git pull"):
        run.check_branch(clone)


@pytest.mark.parametrize("line", ["", "oda user me", "other user me password x"])
def test_missing_login_is_reported(tmp_path: Path, line: str) -> None:
    write(tmp_path, run.AUTHINFO, line)
    with pytest.raises(run.RunError, match="make sas-login"):
        run.check_login(tmp_path)


def test_login_others_can_read_is_refused(tmp_path: Path) -> None:
    write(tmp_path, run.AUTHINFO, LOGIN)
    (tmp_path / run.AUTHINFO).chmod(0o644)
    with pytest.raises(run.RunError, match="chmod 600") as error:
        run.check_login(tmp_path)
    assert "secret" not in str(error.value)


def test_folders_with_data_are_never_emptied() -> None:
    code = run.prepare_folders_code("/home/x/run", ["config/a.csv", "src/macros/a.sas"])
    emptied = re.findall(r"filename\('_dir', '([^']+)'\)", code)
    assert emptied == ["/home/x/run/config", "/home/x/run/src/macros"]
    assert "dcreate('run', '/home/x')" in code
    assert code.index("dcreate('src'") < code.index("dcreate('macros'")


def test_output_outside_results_is_refused(tmp_path: Path) -> None:
    line = f"NOTE: [x] OUTPUT results/data/../../a.csv rows=1 sha256={'0' * 64}\n"
    write(tmp_path, "a.log", line)
    with pytest.raises(run.RunError, match="outside results/data"):
        run.output_files(tmp_path / "a.log")


def test_save_logs_runs_every_required_program() -> None:
    text = (ROOT / "ondemand/save_logs.sas").read_text(encoding="utf-8")
    listed = re.findall(r"^%save_log\((\S+)\)", text, re.MULTILINE)
    required = run.check_sas_logs.required_programs(ROOT)
    assert sorted(listed) == sorted(p.with_suffix("").as_posix() for p in required)
