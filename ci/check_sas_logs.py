"""Check SAS logs saved from SAS OnDemand under results/logs/.

CI has no SAS, so a program is run by hand in SAS OnDemand and its log is committed at the
same path as the program: ``src/pipeline/run_pipeline.sas`` has its log at
``results/logs/src/pipeline/run_pipeline.log``. That log is the proof the program ran.

Every program in ``tests/`` and ``run_pipeline.sas`` must have a log. The check fails when a
log is missing, or when a saved log:

- has an ``ERROR:`` or ``WARNING:`` line, or a ``NOTE:`` that usually means a bug
  (``FAIL_NOTES``), that its program does not declare with an ``EXPECT-LOG`` tag, or a
  different number of declared lines;
- was made from other code: ``save_logs.sas`` prints the SHA-256 of each source file, and
  each one must match the file in the repo now;
- stops before its ``END`` line;
- for a test, has fewer ``PASS`` lines than the program has ``%expect`` calls;
- for the pipeline, does not show every file in ``config/source_files.csv`` with the expected
  rows, or does not record a committed file in ``results/data/`` with its rows and SHA-256;
- still contains a SAS OnDemand user ID (``--fix`` replaces it; the pre-commit hook does
  this for you);
- contains something that looks like a login;
- has no program at the matching path.

Notes in ``REVIEW_NOTES`` are printed for a person to read and do not fail the check.

A ``.log`` saved beside its program instead of under ``results/logs/`` also fails.

Declare an expected line anywhere in the program:

    EXPECT-LOG: 1 WARNING adj_reason
    EXPECT-LOG: 2 NOTE Missing values were generated

The text after the kind must appear in the log message.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

from check_repo_guardrails import find_secrets

LOG_ROOT = Path("results/logs")
SKIP_DIRS = {".git", "data", ".venv", "node_modules"}

# A SAS message starts in column 1. Echoed source lines start with a line
# number, so `%put %str(E)RROR: ...;` in the code never matches; its output does.
MESSAGE = re.compile(r"^(ERROR|WARNING|NOTE)(?: \d+-\d+)?:")
EXPECT_TAG = re.compile(r"EXPECT-LOG: *(\d+) +(ERROR|WARNING|NOTE) +(\S.*)")
# Notes that published SAS log checks treat as bugs (docs/quality-checks.md lists the sources).
FAIL_NOTES = re.compile(
    r"is uninitialized"
    r"|repeats of BY values"
    r"|values have been converted"
    r"|Missing values were generated"
    r"|Invalid (?:numeric )?data"
    r"|Invalid argument"
    r"|Division by zero"
    r"|Mathematical operations could not"
    r"|LOST CARD"
    r"|went to a new line"
    r"|lines were truncated"
    r"|W\.D format was too small"
    r"|Cartesian product"
    r"|stopped processing this step"
    r"|DATA STEP stopped",
    re.IGNORECASE,
)
# Often correct, so a person decides.
REVIEW_NOTES = re.compile(
    r"duplicate key values were deleted"
    r"|observations? (?:was|were) deleted due to missing"
    r"|requires remerging"
    r"|\bhas 0 observations"
    r"|No observations were selected",
    re.IGNORECASE,
)
# SAS prints the whole row after a data error.
ROW_OF_DATA = re.compile(r"\b_ERROR_=\d+ _N_=\d+")
EXPECT_CALL = re.compile(r"^%expect\(", re.MULTILINE)
SOURCE_LINE = re.compile(r"^NOTE: \[save_log\] SOURCE (\S+) sha256=([0-9a-f]{64})\b")
OUTPUT_LINE = re.compile(r"^NOTE: \[\w+\] OUTPUT (\S+) rows=(\d+) sha256=([0-9a-f]{64})\b")
# SAS Studio writes the user ID in home paths and in "Owner Name=" file notes.
USER_IDS = ((re.compile(r"/home/u\d+"), "~"), (re.compile(r"\bu\d{6,}\b"), "sas-user"))
PIPELINE = Path("src/pipeline/run_pipeline.sas")
OUTPUT_ROOT = Path("results/data")


@dataclass
class Result:
    violations: list[str] = field(default_factory=list)
    checked: int = 0
    notes: list[str] = field(default_factory=list)


@dataclass
class Expected:
    count: int
    kind: str
    text: str


def _git(root: Path, *args: str) -> str | None:
    try:
        out = subprocess.run(["git", *args], cwd=root, capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError):
        return None
    return out.stdout.rstrip()  # keep leading spaces: git status --porcelain needs them


def _all_logs(root: Path) -> list[Path]:
    """Every .log in the repo that git would track (committed, staged or new), outside data/."""
    listed = _git(root, "ls-files", "--cached", "--others", "--exclude-standard", "--", "*.log")
    if listed is None:
        paths = [p.relative_to(root) for p in root.rglob("*.log")]
    else:
        paths = [Path(line) for line in listed.splitlines() if line]
    return sorted({p for p in paths if not SKIP_DIRS.intersection(p.parts) and (root / p).exists()})


def find_logs(root: Path) -> list[Path]:
    """Saved SAS logs: every tracked .log under results/logs/."""
    return [p for p in _all_logs(root) if p.is_relative_to(LOG_ROOT)]


def program_for(log: Path) -> Path:
    """The program a saved log belongs to: results/logs/a/b.log -> a/b.sas."""
    return log.relative_to(LOG_ROOT).with_suffix(".sas")


def log_for(program: Path) -> Path:
    """Where a program's saved log goes: a/b.sas -> results/logs/a/b.log."""
    return LOG_ROOT / program.with_suffix(".log")


def misplaced_logs(root: Path) -> list[Path]:
    """Logs saved beside a program instead of under results/logs/."""
    return [
        p
        for p in _all_logs(root)
        if not p.is_relative_to(LOG_ROOT) and (root / p.with_suffix(".sas")).exists()
    ]


def expected_lines(sas_text: str) -> list[Expected]:
    return [
        Expected(int(m.group(1)), m.group(2), m.group(3).removesuffix("*/").strip())
        for line in sas_text.splitlines()
        if (m := EXPECT_TAG.search(line))
    ]


def messages(lines: list[str]) -> list[tuple[int, str, str]]:
    """Each ERROR, WARNING and NOTE as (line number, kind, text), wrapped lines joined."""
    found: list[tuple[int, str, str]] = []
    in_message = False
    for n, line in enumerate(lines, start=1):
        match = MESSAGE.match(line)
        if match:
            found.append((n, match.group(1), line.strip()))
        elif in_message and line.startswith("      ") and line.strip():
            start, kind, text = found[-1]
            found[-1] = (start, kind, f"{text} {line.strip()}")
            continue
        in_message = match is not None
    return found


def check_private_data(log: Path, lines: list[str]) -> list[str]:
    """Find user IDs, logins and rows of data in a log."""
    problems = []
    for n, line in enumerate(lines, start=1):
        if any(pattern.search(line) for pattern, _ in USER_IDS):
            problems.append(f"{log}:{n}: SAS OnDemand user ID; run with --fix")
        if line.startswith("RULE: ") or ROW_OF_DATA.search(line):
            problems.append(f"{log}:{n}: SAS printed a row of data; fix the data error above it")
        # Name the kind of secret only: CI output is public.
        problems.extend(f"{log}:{n}: looks like a {label}" for label in find_secrets(line))
    return problems


def check_messages(
    log: Path, lines: list[str], expected: list[Expected]
) -> tuple[list[str], list[str]]:
    """Return (problems, notes a person should read)."""
    problems = check_private_data(log, lines)
    review = []
    seen = [0] * len(expected)
    for n, kind, text in messages(lines):
        hit = next((i for i, e in enumerate(expected) if e.kind == kind and e.text in text), None)
        if hit is not None:
            seen[hit] += 1
        elif kind != "NOTE" or FAIL_NOTES.search(text):
            problems.append(f"{log}:{n}: not declared with EXPECT-LOG: {text}")
        elif REVIEW_NOTES.search(text):
            review.append(f"{log}:{n}: {text}")
    for e, count in zip(expected, seen, strict=True):
        if count != e.count:
            problems.append(
                f"{log}: EXPECT-LOG says {e.count} {e.kind} line(s) with {e.text!r}, found {count}"
            )
    return problems, review


def required_programs(root: Path) -> list[Path]:
    """Programs that must have a saved log: the pipeline and every SAS test."""
    return [PIPELINE, *sorted(p.relative_to(root) for p in root.glob("tests/test_*.sas"))]


def sources_for(root: Path, program: Path) -> list[Path]:
    """*program*, the shared files it includes and the program that saves its log."""
    patterns = [
        "ondemand/save_logs.sas",
        "src/macros/*.sas",
        "src/pipeline/pipeline_config.sas",
        "config/*.csv",
    ]
    if program == PIPELINE:
        patterns.append("src/pipeline/*.sas")
    shared = {p.relative_to(root) for pattern in patterns for p in root.glob(pattern)}
    return sorted(shared | {program})


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_run(root: Path, log: Path, program: Path, lines: list[str]) -> list[str]:
    """Check that the log is complete and was made from the code in the repo now."""
    ran = {m.group(1): m.group(2) for line in lines if (m := SOURCE_LINE.match(line))}
    if not ran:
        return [f"{log}: no SOURCE lines; run it with make sas-run"]
    problems = []
    for source in sources_for(root, program):
        if ran.get(source.as_posix()) != _sha256(root / source):
            why = "changed since" if source.as_posix() in ran else "was not there for"
            problems.append(f"{log}: stale, {source} {why} this run; run make sas-run")
    for name in sorted(ran):
        if not (root / name).exists():
            problems.append(f"{log}: ran with {name}, which is not in the repo")
    if f"NOTE: [save_log] END {program.with_suffix('').as_posix()}" not in lines:
        problems.append(f"{log}: no END line, so the run was cut off")
    cases = len(EXPECT_CALL.findall((root / program).read_text(encoding="utf-8")))
    passed = sum(line.startswith(f"NOTE: [{program.stem}] PASS ") for line in lines)
    if passed < cases:
        problems.append(f"{log}: {passed} of {cases} test cases passed")
    return problems


def check_pipeline_data(root: Path, log: Path, lines: list[str]) -> list[str]:
    """Check row counts of the inputs, and that committed results came from this run."""
    text = "\n".join(lines)
    problems = []
    if "NOTE: [run_pipeline] DONE." not in text:
        problems.append(f"{log}: the pipeline did not reach DONE")
    with (root / "config/source_files.csv").open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            passed = f"PASS {row['client_id']}: {row['source_file']} rows={row['expected_rows']} "
            if passed not in text:
                problems.append(
                    f"{log}: {row['client_id']} {row['source_file']} was not loaded with "
                    f"{row['expected_rows']} rows"
                )
    outputs = {m.group(1): m.groups()[1:] for line in lines if (m := OUTPUT_LINE.match(line))}
    problems += [
        f"{name}: listed in {log} but not in the repo; run git add results and commit"
        for name in outputs
        if not (root / name).is_file()
    ]
    for path in sorted((root / OUTPUT_ROOT).rglob("*.csv")):
        name = path.relative_to(root).as_posix()
        with path.open(newline="", encoding="utf-8") as f:
            rows = max(sum(1 for _ in csv.reader(f)) - 1, 0)
        if outputs.get(name) != (str(rows), _sha256(path)):
            problems.append(f"{name}: rows or SHA-256 do not match an OUTPUT line in {log}")
    return problems


def check(root: Path = Path(".")) -> Result:
    result = Result()
    for stray in misplaced_logs(root):
        result.violations.append(f"{stray}: move it to {log_for(stray.with_suffix('.sas'))}")
    logs = find_logs(root)
    for program in required_programs(root):
        if log_for(program) not in logs:
            result.violations.append(f"{log_for(program)}: missing; run make sas-run")
    for log in logs:
        program = program_for(log)
        if not (root / program).exists():
            result.violations.append(f"{log}: no program at {program}")
            continue
        result.checked += 1
        sas_text = (root / program).read_text(encoding="utf-8")
        lines = [
            line.rstrip()
            for line in (root / log).read_text(encoding="utf-8", errors="replace").splitlines()
        ]
        problems, review = check_messages(log, lines, expected_lines(sas_text))
        result.violations += problems
        result.notes += review
        result.violations += check_run(root, log, program, lines)
        if program == PIPELINE:
            result.violations += check_pipeline_data(root, log, lines)
    return result


def _inside_repo_log(path: Path, root: Path) -> bool:
    """Only rewrite .log files inside the repo, whatever path is passed in."""
    full = path.resolve()
    base = root.resolve()
    return full.suffix == ".log" and full.is_file() and full.is_relative_to(base)


def fix(paths: list[Path], root: Path = Path(".")) -> int:
    """Replace SAS OnDemand user IDs in *paths*; return how many files changed.

    Paths that are not .log files inside *root* are skipped with a message.
    """
    changed = 0
    for path in paths:
        if not _inside_repo_log(path, root):
            print(f"skipped {path}: not a .log file inside the repo", file=sys.stderr)
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        clean = text
        for pattern, replacement in USER_IDS:
            clean = pattern.sub(replacement, clean)
        if clean != text:
            path.write_text(clean, encoding="utf-8")
            changed += 1
    return changed


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Check SAS logs saved under results/logs/.")
    ap.add_argument("--fix", action="store_true", help="replace SAS OnDemand user IDs, then check")
    ap.add_argument(
        "--fix-only",
        action="store_true",
        help="only replace user IDs; exit 1 if a log changed (the pre-commit hook)",
    )
    args = ap.parse_args(argv)

    if args.fix or args.fix_only:
        # The logs to rewrite come from git, never from the command line.
        changed = fix(find_logs(Path(".")), Path("."))
        print(f"Replaced user IDs in {changed} log(s).")
        if args.fix_only:
            return 1 if changed else 0

    result = check()
    for note in result.notes:
        print(f"review: {note}")
    if result.violations:
        print("SAS log checks failed:", file=sys.stderr)
        for violation in result.violations:
            print(f"- {violation}", file=sys.stderr)
        return 1
    print(f"SAS log checks passed for {result.checked} saved log(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
