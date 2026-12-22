"""Print release notes for HEAD: results, the SAS run behind them, and changes since the last tag.

Usage: python ci/release_notes.py v1.0.0
"""

from __future__ import annotations

import csv
import re
import subprocess
import sys
from pathlib import Path

REPO = "https://github.com/sahithisarvepalli/sas-analytics-project"
DASHBOARD = "https://sahithisarvepalli.github.io/sas-analytics-project/"
LOGS = Path("results/logs")
SUBJECT = re.compile(r"(feat|fix)(?:\([^)]*\))?!?: (.+)")
SAVED_RUN = re.compile(r"\w+: save SAS OnDemand ")  # written by make sas-run, not a change


def git(*args: str) -> str:
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout.strip()


def previous_tag() -> str:
    """The last tag before HEAD, or an empty string for the first release."""
    return git("describe", "--tags", "--abbrev=0") if git("tag", "--merged", "HEAD") else ""


def first_row(path: Path) -> dict[str, str]:
    with path.open(newline="", encoding="utf-8") as f:
        return next(csv.DictReader(f))


def results() -> list[str]:
    lines = ["| Client | Claims | Total amount | Model AUC |", "| --- | --- | --- | --- |"]
    with Path("config/datasets.csv").open(newline="", encoding="utf-8") as f:
        for client in csv.DictReader(f):
            folder = Path("results/data") / client["client_id"]
            total = first_row(folder / "dash_headline.csv")
            auc = first_row(folder / "model_evaluation.csv")["auc"]
            lines.append(
                f"| {client['client_name']} | {int(total['claims']):,} "
                f"| ${float(total['paid_total']):,.2f} | {f'{float(auc):.2f}' if auc else 'n/a'} |"
            )
    return [*lines, "", "An AUC of 0.5 is guessing and 1 is perfect."]


def sas_run() -> str:
    log = (LOGS / "src/pipeline/run_pipeline.log").read_text(encoding="utf-8", errors="replace")
    day = re.search(r"All steps passed for RUN_DATE=(\S+)\.", log)
    release = re.search(r"START src/pipeline/run_pipeline commit=\w+ sas=(\S+)", log)
    if not day or not release:
        sys.exit("run_pipeline.log: no finished SAS run")
    passed = sum(
        len(re.findall(r"^NOTE: \[test_\w+\] PASS ", path.read_text(errors="replace"), re.M))
        for path in (LOGS / "tests").glob("*.log")
    )
    return f"Run on {day[1]} with SAS {release[1]}. {passed} SAS test cases passed."


def changes(since: str) -> list[str]:
    log = git("log", "--no-merges", "--format=%s", f"{since}..HEAD" if since else "HEAD")
    groups: dict[str, list[str]] = {"feat": [], "fix": [], "other": []}
    for subject in log.splitlines():
        if SAVED_RUN.match(subject):
            continue
        match = SUBJECT.fullmatch(subject)
        if match:
            groups[match[1]].append(f"- {match[2][0].upper()}{match[2][1:]}")
        else:
            groups["other"].append(f"- {subject}")
    if not any(groups.values()):
        sys.exit(f"Nothing to release: no changes since {since}")
    lines = []
    for title, key in (("New", "feat"), ("Fixed", "fix")):
        if groups[key]:
            lines += [f"## {title}", "", *groups[key], ""]
    if other := groups["other"]:
        summary = f"<summary>Other changes ({len(other)})</summary>"
        lines += ["<details>", summary, "", *other, "", "</details>", ""]
    return lines


def main() -> int:
    version = sys.argv[1]
    since = previous_tag()
    path = f"compare/{since}...{version}" if since else f"commits/{version}"
    notes = [
        f"**[Open the dashboard]({DASHBOARD})** · [All commits]({REPO}/{path})",
        "",
        *changes(since),
        "## Results in this release",
        "",
        *results(),
        "",
        "## SAS run",
        "",
        sas_run(),
        f"The [saved logs]({REPO}/tree/{version}/results/logs) match the code in this release.",
    ]
    print("\n".join(notes))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
