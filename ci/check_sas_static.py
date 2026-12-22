"""Static checks for SAS source files."""

from __future__ import annotations

import re
import sys
from pathlib import Path

REQUIRED_HEADERS = ("Purpose:", "Inputs:", "Outputs:", "Usage:")
ABSOLUTE_LIBNAME_PATTERN = re.compile(
    r"^\s*libname\s+\w+\s+['\"](/|[a-z]:\\)", re.IGNORECASE | re.MULTILINE
)
# Hardcoded roots: an absolute path in a %LET value or a quoted %INCLUDE path,
# plus dev container and SAS OnDemand home paths anywhere.
HARDCODED_PATH_PATTERNS = {
    "absolute path in %let": re.compile(
        r"^\s*%let\s+\w+\s*=\s*(/|[a-z]:\\)", re.IGNORECASE | re.MULTILINE
    ),
    "absolute path in %include": re.compile(r"%include\s+['\"](/|[a-z]:\\)", re.IGNORECASE),
    "dev container path": re.compile(r"/workspaces/"),
    "SAS OnDemand home path": re.compile(r"/home/u\d+"),
}
RISKY_EXECUTION_PATTERNS = {
    "x command": re.compile(r"^\s*x\s+['\"]", re.IGNORECASE | re.MULTILINE),
    "systask": re.compile(r"\bsystask\b", re.IGNORECASE),
    "filename pipe": re.compile(r"^\s*filename\s+\w+\s+pipe\b", re.IGNORECASE | re.MULTILINE),
}


BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.DOTALL)
MACRO_WITHOUT_PARENTHESES = re.compile(r"%macro\s+(\w+)\s*;", re.IGNORECASE)


def leftover_parentheses_violations(paths: list[Path]) -> list[str]:
    """Find %name() calls to a macro defined as %macro name; with no parentheses.

    SAS leaves the () behind as code, which is an error and swallows the next statement.
    """
    # Blank out comments but keep their line breaks, so line numbers stay right.
    texts = {
        path: BLOCK_COMMENT.sub(
            lambda m: "\n" * m.group().count("\n"), path.read_text(encoding="utf-8")
        )
        for path in paths
    }
    names = {
        name.lower() for text in texts.values() for name in MACRO_WITHOUT_PARENTHESES.findall(text)
    }
    violations = []
    for path, text in texts.items():
        for call in re.finditer(r"%(\w+)\(", text):
            name = call.group(1)
            if name.lower() in names:
                line = text.count("\n", 0, call.start()) + 1
                violations.append(
                    f"{path}:{line}: %{name} is called with (); define it as %macro {name}();"
                )
    return violations


def macro_file_violations(root: Path = Path(".")) -> list[str]:
    """Each file in src/macros/ defines the macro it is named after, and the pipeline loads it."""
    config = root / "src/pipeline/pipeline_config.sas"
    loaded = BLOCK_COMMENT.sub("", config.read_text(encoding="utf-8")) if config.exists() else ""
    violations = []
    for path in sorted((root / "src/macros").glob("*.sas")):
        name = path.relative_to(root).as_posix()
        text = BLOCK_COMMENT.sub("", path.read_text(encoding="utf-8"))
        defined = re.findall(r"%macro\s+(\w+)", text, re.IGNORECASE)
        if defined != [path.stem]:
            violations.append(
                f"{name}: must define only %macro {path.stem}, found {', '.join(defined) or 'none'}"
            )
        if f'%include "&PROJECT_ROOT./{name}";' not in loaded:
            violations.append(f"{name}: not included in src/pipeline/pipeline_config.sas")
    return violations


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
    violations.extend(leftover_parentheses_violations(sas_files))
    violations.extend(macro_file_violations())

    if violations:
        print("SAS static checks failed:", file=sys.stderr)
        for violation in violations:
            print(f"- {violation}", file=sys.stderr)
        return 1

    print(f"SAS static checks passed for {len(sas_files)} file(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
