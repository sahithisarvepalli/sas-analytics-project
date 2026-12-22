"""Check the repo layout, and that no source data or login is committed."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

REQUIRED_PATHS = [
    ".devcontainer/devcontainer.json",
    ".devcontainer/setup.sh",
    "README.md",
    "CLAUDE.md",
    "CONTRIBUTING.md",
    "config/datasets.csv",
    "docs/architecture.md",
    "docs/devcontainer.md",
    "docs/first-run.md",
    "docs/output-contract.md",
    "docs/python-to-sas-mapping.md",
    "docs/quality-checks.md",
    "docs/sas-execution-options.md",
    "docs/setup-sas-ondemand.md",
    "docs/troubleshooting.md",
    "ondemand/check_setup.sas",
    "ondemand/get_repo.sas",
    "ondemand/run_on_sas.py",
    "ondemand/sas_login.py",
    "ondemand/sascfg_oda.py",
    "ondemand/save_logs.sas",
    "ondemand/zip_results.sas",
    "results/logs",
    "src/macros",
    "src/pipeline/fetch_kaggle_data.sas",
    "src/pipeline/pipeline_config.sas",
    "src/pipeline/run_pipeline.sas",
    "tests/test_fetch_macros.sas",
]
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
    out = subprocess.run(
        ["git", "ls-files", "-z"], cwd=root, capture_output=True, text=True, check=True
    )
    return [name for name in out.stdout.split("\0") if name]


def check(root: Path = Path("."), required: list[str] | None = None) -> list[str]:
    paths = REQUIRED_PATHS if required is None else required
    problems = [f"missing required path: {p}" for p in paths if not (root / p).exists()]
    for name in tracked_files(root):
        path = root / name
        if name.startswith("data/"):
            problems.append(f"{name}: files under data/ must not be committed")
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
