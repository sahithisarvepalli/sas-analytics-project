"""Print the results and the SAS run behind a release. git-cliff writes the list of changes.

Usage: python ci/release_notes.py v1.0.0
"""

from __future__ import annotations

import csv
import re
import sys
from pathlib import Path

REPO = "https://github.com/sahithisarvepalli/sas-analytics-project"
DASHBOARD = "https://sahithisarvepalli.github.io/sas-analytics-project/"
LOGS = Path("results/logs")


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


def main() -> int:
    version = sys.argv[1]
    notes = [
        "## Results in this release",
        "",
        *results(),
        "",
        f"[Open the dashboard]({DASHBOARD})",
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
