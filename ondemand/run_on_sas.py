"""Run this branch in SAS OnDemand, then check, commit and push the logs and results.

Run it on your own computer with ``make sas-run``; docs/setup-sas-ondemand.md has the one-time
setup. The login stays in your home folder and is only used to sign in to SAS.

1. Check that the branch is not ``main``, has no uncommitted code and is not behind GitHub,
   and that Git knows who commits.
2. Copy the SAS code and config to ``~/sas-analytics-run`` in SAS OnDemand. The Kaggle files
   under ``data/`` there are kept, so they are downloaded once.
3. Run the SAS tests and the pipeline through ``ondemand/save_logs.sas``.
4. Download the logs, and the result files they list, into ``results/``.
5. Replace the SAS user ID in the logs and run the CI log and privacy checks.
6. Commit ``results/`` and push. If a check fails, nothing is committed.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path, PurePosixPath
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "ci"))

import check_repo_guardrails  # noqa: E402
import check_sas_logs  # noqa: E402
from sascfg_oda import REGIONS, find_region  # noqa: E402

RUN_FOLDER = "sas-analytics-run"
SOURCES = ("config/*.csv", "src/*.sas", "tests/*.sas", "ondemand/save_logs.sas")
CODE_FOLDERS = ("config", "src", "tests", "ondemand")
AUTHINFO = "_authinfo" if os.name == "nt" else ".authinfo"


class RunError(Exception):
    """A problem with a message that says what to do."""


def git(root: Path, *args: str) -> str:
    done = subprocess.run(["git", *args], cwd=root, capture_output=True, text=True)
    if done.returncode:
        raise RunError(f"git {args[0]} failed: {(done.stderr or done.stdout).strip()}")
    return done.stdout.strip()


def check_branch(root: Path) -> str:
    """Return the branch to push to, or stop before any time is spent in SAS."""
    branch = git(root, "branch", "--show-current")
    if branch in ("", "main"):
        raise RunError("Switch to the pull request branch first; this never pushes to main.")
    changed = git(root, "status", "--porcelain", "--untracked-files=all", "--", *CODE_FOLDERS)
    if changed:
        raise RunError(f"Commit these files first, so the logs belong to a commit:\n{changed}")
    ref = f"refs/heads/{branch}"  # a full ref can never be read as a git option
    if git(root, "ls-remote", "origin", ref):
        git(root, "fetch", "--quiet", "origin", ref)
        if git(root, "rev-list", "HEAD..FETCH_HEAD"):
            raise RunError(f"GitHub has newer commits. Run: git pull --rebase origin {branch}")
    return branch


def check_identity(root: Path) -> None:
    """Fail now, not when the finished run is committed."""
    try:
        git(root, "var", "GIT_AUTHOR_IDENT")
        git(root, "var", "GIT_COMMITTER_IDENT")
    except RunError:
        raise RunError(
            "Git does not know who you are, so it could not commit the logs. Run:\n"
            '  git config user.name "Your Name"\n'
            '  git config user.email "you@example.com"'
        ) from None


def check_login(home: Path) -> None:
    """Check the login file the way SASPy reads it, without showing what is in it."""
    path = home / AUTHINFO
    lines = path.read_text(encoding="utf-8").splitlines() if path.is_file() else []
    for line in lines:
        words = line.split()
        if len(words) == 5 and [words[0], words[1], words[3]] == ["oda", "user", "password"]:
            break
    else:
        raise RunError("No SAS OnDemand login is saved. Run: make sas-login")
    if os.name != "nt" and path.stat().st_mode & 0o077:
        raise RunError(f"Other users can read {path}. Run: chmod 600 {path}")


def connect(root: Path) -> Any:
    if not shutil.which(os.environ.get("JAVA") or "java"):
        raise RunError("Java was not found. Install it, or set JAVA to its path.")
    region = find_region()
    if region not in REGIONS:
        raise RunError(f"Unknown SAS region {region!r}. Use one of: {', '.join(REGIONS)}")
    os.environ["ODA_REGION"] = region
    try:
        import saspy
    except ImportError:
        raise RunError("SASPy is not installed. Run: make sas-setup") from None
    print(f"Signing in to SAS OnDemand (region {region})...")
    try:
        return saspy.SASsession(
            cfgfile=str(root / "ondemand/sascfg_oda.py"), cfgname="oda", results="TEXT"
        )
    except Exception as error:  # SASPy raises several unrelated types here
        raise RunError(
            f"Could not connect to SAS OnDemand ({type(error).__name__}). Check that "
            f"{region} is the region in your SAS Studio web address. Then see "
            "docs/troubleshooting.md."
        ) from error


def check_connection() -> None:
    check_login(Path.home())
    sas = connect(ROOT)
    try:
        log = submit(sas, "%put RELEASE=&sysvlong.;")
    finally:
        sas.endsas()
    match = re.search(r"^RELEASE=(\S+)", log, re.MULTILINE)
    if not match:
        raise RunError(f"Signed in, but SAS did not answer:\n{log}")
    print(f"Connected to SAS OnDemand, SAS {match.group(1)}.")


def source_files(root: Path) -> list[str]:
    return git(root, "ls-files", "--", *SOURCES).splitlines()


def submit(sas: Any, code: str) -> str:
    # printto=True puts the log back if a program stops while it is sent to a file.
    return sas.submit(code, results="TEXT", printto=True)["LOG"]


def remote_home(sas: Any) -> str:
    log = submit(sas, "%put RUN_HOME=%sysget(HOME);")
    match = re.search(r"^RUN_HOME=(/[\w./-]+)\s*$", log, re.MULTILINE)
    if not match:
        raise RunError(f"SAS did not say where its home folder is:\n{log}")
    return match.group(1)


def prepare_folders_code(remote: str, files: list[str]) -> str:
    """SAS code that makes each folder and empties it of files from an earlier run.

    Only folders that hold uploaded files are emptied, never data/.
    """
    folders = sorted({PurePosixPath(f).parent.as_posix() for f in files})
    needed = sorted(
        {p.as_posix() for f in files for p in PurePosixPath(f).parents if p.as_posix() != "."}
    )
    base = PurePosixPath(remote)
    lines = ["data _null_;", "  length new name $ 500;"]
    for path in [base, *(base / folder for folder in needed)]:
        lines.append(
            f"  if not fileexist('{path}') then new = dcreate('{path.name}', '{path.parent}');"
        )
    for folder in folders:
        lines += [
            f"  rc = filename('_dir', '{base / folder}');",
            "  did = dopen('_dir');",
            "  if did > 0 then do;",
            "    do i = dnum(did) to 1 by -1;",
            "      name = dread(did, i);",
            "      if index(name, '.') > 1 then do;",
            f"        rc = filename('_old', cats('{base / folder}/', name));",
            "        rc = fdelete('_old');",
            "        rc = filename('_old');",
            "      end;",
            "    end;",
            "    rc = dclose(did);",
            "  end;",
            "  rc = filename('_dir');",
        ]
    return "\n".join([*lines, "run;"])


def upload_sources(sas: Any, root: Path, remote: str) -> None:
    files = source_files(root)
    print(f"Copying {len(files)} files to ~/{RUN_FOLDER}...")
    submit(sas, prepare_folders_code(remote, files))
    for name in files:
        done = sas.upload(str(root / name), f"{remote}/{name}")
        if not done["Success"]:
            raise RunError(f"Could not upload {name}:\n{done['LOG']}")


def download(sas: Any, root: Path, remote: str, name: str) -> Path:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    done = sas.download(str(path), f"{remote}/{name}")
    if not done["Success"]:
        raise RunError(f"Could not download {name}:\n{done['LOG']}")
    return path


def output_files(log: Path) -> list[str]:
    """Result files the pipeline says it wrote, limited to results/data/."""
    names = []
    for line in log.read_text(encoding="utf-8", errors="replace").splitlines():
        match = check_sas_logs.OUTPUT_LINE.match(line)
        if match:
            path = PurePosixPath(match.group(1))
            if ".." in path.parts or not path.is_relative_to("results/data"):
                raise RunError(f"The log lists an output outside results/data/: {path}")
            names.append(path.as_posix())
    return names


def delete_logs_code(remote: str, logs: list[Path]) -> str:
    """SAS code that deletes the last run's logs, so a failed run cannot show an old one."""
    lines = ["data _null_;"]
    for log in logs:
        lines += [
            f"  rc = filename('_old', '{remote}/{log.as_posix()}');",
            "  if fexist('_old') then rc = fdelete('_old');",
            "  rc = filename('_old');",
        ]
    return "\n".join([*lines, "run;"])


def explain_unfinished_run(sas: Any, root: Path, remote: str, logs: list[Path]) -> str:
    """Say where the run stopped, from the program logs: the session log misses what they hold."""
    parts = []
    for name in logs:
        try:
            path = download(sas, root, remote, name.as_posix())
        except RunError:
            parts.append(f"--- {name}: not written")
            continue
        check_sas_logs.fix([path], root)
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        found = [
            f"line {number}: {text}"
            for number, kind, text in check_sas_logs.messages(lines)
            if kind != "NOTE"
        ]
        parts += [f"--- {name}: errors and warnings", *(found[:20] or ["none"])]
        parts += [f"--- {name}: last lines", *lines[-25:]]
    return "\n".join(parts)


def run_and_download(sas: Any, root: Path, remote: str, commit: str) -> None:
    logs = [check_sas_logs.log_for(p) for p in check_sas_logs.required_programs(root)]
    submit(sas, delete_logs_code(remote, logs))
    print("Running the SAS tests and the pipeline. This can take a few minutes...")
    log = submit(
        sas,
        f"%let REPO_DIR = {remote};\n%let RUN_COMMIT = {commit};\n"
        '%include "&REPO_DIR./ondemand/save_logs.sas";\n'
        # Only shown when the run fails.
        "%put SESSION_OPTIONS=%sysfunc(getoption(notes)) %sysfunc(getoption(source));",
    )
    summary = [line for line in log.splitlines() if line.startswith("NOTE: [save_logs]")]
    print("\n".join(summary))
    if len(summary) < len(logs):
        raise RunError(
            f"save_logs.sas did not finish. Nothing was committed.\n--- SAS session log\n{log[-3000:]}\n"
            + explain_unfinished_run(sas, root, remote, logs)
        )
    paths = [download(sas, root, remote, name.as_posix()) for name in logs]
    check_sas_logs.fix(paths, root)
    for name in output_files(root / check_sas_logs.log_for(check_sas_logs.PIPELINE)):
        download(sas, root, remote, name)


def check_results(root: Path) -> None:
    result = check_sas_logs.check(root)
    for note in result.notes:
        print(f"review: {note}")
    violations = result.violations + check_repo_guardrails.check(root)
    if violations:
        problems = "\n".join(f"- {v}" for v in violations)
        raise RunError(
            f"The run finished, but the checks failed:\n{problems}\n"
            "Nothing was committed. The logs are in results/logs/."
        )


def commit_and_push(root: Path, branch: str, commit: str) -> None:
    git(root, "add", "--", "results")
    if git(root, "status", "--porcelain", "--", "results"):
        git(root, "commit", "-m", f"test: save SAS OnDemand run of {commit[:7]}", "--", "results")
    git(root, "push", "origin", f"HEAD:refs/heads/{branch}")
    print(f"Pushed the logs and results to {branch}. CI checks them on the pull request.")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run this branch in SAS OnDemand.")
    parser.add_argument("--no-push", action="store_true", help="stop after the log checks")
    parser.add_argument("--check", action="store_true", help="only sign in and show the release")
    args = parser.parse_args(argv)
    try:
        if args.check:
            check_connection()
            return 0
        branch = check_branch(ROOT)
        if not args.no_push:
            check_identity(ROOT)
        commit = git(ROOT, "rev-parse", "HEAD")
        check_login(Path.home())
        sas = connect(ROOT)
        try:
            remote = f"{remote_home(sas)}/{RUN_FOLDER}"
            upload_sources(sas, ROOT, remote)
            run_and_download(sas, ROOT, remote, commit)
        finally:
            sas.endsas()
        check_results(ROOT)
        if args.no_push:
            print("Log checks passed. Nothing was committed (--no-push).")
        else:
            commit_and_push(ROOT, branch, commit)
    except RunError as error:
        print(f"\nStopped: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
