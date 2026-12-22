"""Static checks for SAS source files."""

from __future__ import annotations

import re
import sys
from pathlib import Path

REQUIRED_HEADERS = ("Purpose:", "Inputs:", "Outputs:", "Usage:")
ABSOLUTE_LIBNAME_PATTERN = re.compile(
    r"^\s*libname\s+\w+\s+['\"](/|[A-Za-z]:\\)", re.IGNORECASE | re.MULTILINE
)
# Hardcoded roots: an absolute path in a %LET value or a quoted %INCLUDE path,
# plus dev container and SAS OnDemand home paths anywhere.
HARDCODED_PATH_PATTERNS = {
    "absolute path in %let": re.compile(
        r"^\s*%let\s+\w+\s*=\s*(/|[A-Za-z]:\\)", re.IGNORECASE | re.MULTILINE
    ),
    "absolute path in %include": re.compile(r"%include\s+['\"](/|[A-Za-z]:\\)", re.IGNORECASE),
    "dev container path": re.compile(r"/workspaces/"),
    "SAS OnDemand home path": re.compile(r"/home/u\d+"),
}
RISKY_EXECUTION_PATTERNS = {
    "x command": re.compile(r"^\s*x\s+['\"]", re.IGNORECASE | re.MULTILINE),
    "systask": re.compile(r"\bsystask\b", re.IGNORECASE),
    "filename pipe": re.compile(r"^\s*filename\s+\w+\s+pipe\b", re.IGNORECASE | re.MULTILINE),
}


def hardcoded_path_violations(paths: list[Path]) -> list[str]:
    """Return one message per line with a hardcoded root in *paths* (any .sas file)."""
    violations = []
    for path in paths:
        text = path.read_text(encoding="utf-8")
        hits: dict[int, list[str]] = {}
        for label, pattern in HARDCODED_PATH_PATTERNS.items():
            for match in pattern.finditer(text):
                hits.setdefault(text.count("\n", 0, match.start()) + 1, []).append(label)
        for line, labels in sorted(hits.items()):
            violations.append(
                f"{path}:{line}: hardcoded path ({', '.join(labels)}); use %sysget(PROJECT_ROOT) or %sysget(HOME)"
            )
    return violations


def all_sas_files(root: Path = Path(".")) -> list[Path]:
    """Every .sas file in the repo, outside .git."""
    return sorted(p for p in root.rglob("*.sas") if ".git" not in p.parts)


def main() -> int:
    sas_files = all_sas_files()
    violations: list[str] = []

    for path in sas_files:
        text = path.read_text(encoding="utf-8")
        missing_headers = [header for header in REQUIRED_HEADERS if header not in text]
        if missing_headers:
            violations.append(f"{path}: missing headers {', '.join(missing_headers)}")

        if ABSOLUTE_LIBNAME_PATTERN.search(text):
            violations.append(f"{path}: hardcoded absolute libname path found")

        for label, pattern in RISKY_EXECUTION_PATTERNS.items():
            if pattern.search(text):
                violations.append(f"{path}: risky shell execution pattern found ({label})")

    violations.extend(hardcoded_path_violations(sas_files))

    if violations:
        print("SAS static checks failed:", file=sys.stderr)
        for violation in violations:
            print(f"- {violation}", file=sys.stderr)
        return 1

    print(f"SAS static checks passed for {len(sas_files)} file(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
