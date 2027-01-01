"""Check the repo layout, and that no source data, small group or login is committed."""

from __future__ import annotations

import csv
import re
import subprocess
import sys
from pathlib import Path

COLUMN_MAP = "config/column_map.csv"
SOURCE_FILES = "config/source_files.csv"
# Only the files every run starts from. A new program or guide does not belong here.
REQUIRED_PATHS = [
    COLUMN_MAP,
    "config/datasets.csv",
    SOURCE_FILES,
    "config/value_map.csv",
    "ondemand/save_logs.sas",
    "src/pipeline/pipeline_config.sas",
    "src/pipeline/run_pipeline.sas",
]
DATA_SUFFIXES = {
    *(".csv", ".tsv", ".xls", ".xlsx", ".parquet", ".zip", ".gz"),
    *(".sas7bdat", ".xpt", ".cpt", ".sav", ".db", ".sqlite", ".duckdb"),
}
DATA_FOLDERS = re.compile(r"config/[^/]+\.csv|results/data/[^/]+/[^/]+\.csv")
# Result files hold groups, never a person or a claim: other columns fail.
RESULT_COLUMN = re.compile(
    r"age_band|member_region|in_network|month|diagnosis_code|provider_id|place_of_service|condition|claims|\w+_(?:total|avg|pct)"
    r"|train_members|test_members|auc|verdict"
)
MIN_CLAIMS = 11  # CMS cell size suppression policy: never publish a count of 1 to 10
# The common column in config/column_map.csv that each result column is made from. When a client's
# files lack it, the column holds only a default such as Z00 or in network, which is not data.
# src/macros/find_default_columns.sas leaves the same columns out.
MADE_FROM = {
    "month": "service_date",
    "in_network": "in_network",
    "utilization_pct": "in_network",
    "diagnosis_code": "diagnosis_code",
    "provider_id": "provider_id",
    "place_of_service": "place_of_service",
    "billed_total": "billed_amount",
    "paid_to_billed_pct": "billed_amount",
    "allowed_total": "allowed_amount",
    "allowed_ratio_pct": "allowed_amount",
}
LOGIN_FILES = {"kaggle.json", ".authinfo", "_authinfo", "sascfg_personal.py"}
SECRET_PATTERNS = {
    "Kaggle token": re.compile(r"KGAT_[0-9A-Za-z]{16,}"),
    "Kaggle API key": re.compile(r"[\"']key[\"']\s*:\s*[\"'][0-9a-f]{32}[\"']"),
    "login header": re.compile(r"\b(?:Basic|Bearer) [0-9A-Za-z+/=_.-]{20,}"),
    "SAS OnDemand login": re.compile(r"\boda user [\w.@-]+ password \w"),
    "GitHub token": re.compile(r"\b(?:gh[pousr]_[0-9A-Za-z]{36}|github_pat_\w{40,})"),
    "AWS key": re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
}


def find_secrets(text: str) -> list[str]:
    """Names of the kinds of login found in *text*, never the login itself."""
    return [label for label, pattern in SECRET_PATTERNS.items() if pattern.search(text)]


def tracked_files(root: Path) -> list[str]:
    """Files that are committed, or that git add would pick up."""
    out = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
        cwd=root,
        capture_output=True,
        text=True,
        check=True,
    )
    return sorted({name for name in out.stdout.split("\0") if name})


def supplied_columns(root: Path) -> dict[str, set[str]]:
    """The common columns each client's files really have, from config/."""
    supplied: dict[str, set[str]] = {}
    with (root / COLUMN_MAP).open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if row["client_id"] != "*" and row["source_column"]:
                supplied.setdefault(row["client_id"], set()).add(row["target_column"])
    # Files split by setting give the place of service without a column.
    with (root / SOURCE_FILES).open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if row.get("place_of_service"):
                supplied.setdefault(row["client_id"], set()).add("place_of_service")
    return supplied


def default_problems(name: str, path: Path, supplied: set[str]) -> list[str]:
    """Columns of a result file that hold only a default, because the client's files lack them."""
    with path.open(newline="", encoding="utf-8", errors="replace") as f:
        header = next(csv.reader(f), [])
    made_up = [c for c in header if c in MADE_FROM and MADE_FROM[c] not in supplied]
    if not made_up:
        return []
    return [f"{name}: holds only a default, the source has no data for: {', '.join(made_up)}"]


def result_problems(name: str, path: Path) -> list[str]:
    """Columns that are not totals of a group, and groups small enough to reveal a claim."""
    with path.open(newline="", encoding="utf-8", errors="replace") as f:
        rows = csv.DictReader(f)
        extra = [c for c in rows.fieldnames or [] if not RESULT_COLUMN.fullmatch(c)]
        if extra:
            return [f"{name}: not a summary column: {', '.join(extra)}"]
        if "claims" not in (rows.fieldnames or []):
            return [f"{name}: no claims column, so the size of its groups is unknown"]
        return [
            f"{name}:{rows.line_num}: a group of fewer than {MIN_CLAIMS} claims"
            for row in rows
            if not (str(row["claims"]).isdigit() and int(row["claims"]) >= MIN_CLAIMS)
        ]


def committed_result_problems(
    name: str, path: Path, supplied: dict[str, set[str]] | None
) -> list[str]:
    """Problems of one committed result file; defaults are checked when config/ is there."""
    problems = result_problems(name, path)
    if supplied is not None:
        problems += default_problems(name, path, supplied.get(Path(name).parts[2], set()))
    return problems


def check(root: Path = Path("."), required: list[str] | None = None) -> list[str]:
    paths = REQUIRED_PATHS if required is None else required
    problems = [f"missing required path: {p}" for p in paths if not (root / p).exists()]
    config = [root / COLUMN_MAP, root / SOURCE_FILES]
    supplied = supplied_columns(root) if all(p.is_file() for p in config) else None
    for name in tracked_files(root):
        path = root / name
        if name.startswith("data/"):
            problems.append(f"{name}: files under data/ must not be committed")
        elif path.suffix.lower() in DATA_SUFFIXES and not DATA_FOLDERS.fullmatch(name):
            problems.append(f"{name}: data files belong in data/, which is never committed")
        elif name.startswith("results/data/") and path.is_file():
            problems.extend(committed_result_problems(name, path, supplied))
        if path.name in LOGIN_FILES:
            problems.append(f"{name}: a login file must not be committed")
        if path.is_file():
            text = path.read_text(encoding="utf-8", errors="replace")
            problems.extend(f"{name}: looks like a {label}" for label in find_secrets(text))
    return problems


def main() -> int:
    problems = check()
    if problems:
        print("Repo guardrails failed:", file=sys.stderr)
        for problem in problems:
            print(f"- {problem}", file=sys.stderr)
        return 1
    print("Repo guardrails passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
