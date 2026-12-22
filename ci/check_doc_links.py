"""Check that links between the Markdown files, and to their headings, still work.

Web links are not opened: a site that is down must not turn CI red.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

FENCED_CODE = re.compile(r"^(```|~~~).*?^\1", re.DOTALL | re.MULTILINE)
INLINE_CODE = re.compile(r"`[^`\n]+`")
LINK = re.compile(r"\]\(([^)\s]+)")
HEADING = re.compile(r"^#{1,6} +(\S.*)", re.MULTILINE)
WEB = re.compile(r"[a-z][a-z0-9+.-]*:", re.IGNORECASE)


def blank_code(text: str) -> str:
    """Remove code, which may hold example links, but keep the line numbers."""
    text = FENCED_CODE.sub(lambda m: "\n" * m.group().count("\n"), text)
    return INLINE_CODE.sub("", text)


def anchors(text: str) -> set[str]:
    """The #anchors GitHub makes from the headings; a repeated heading gets -1, -2."""
    found: set[str] = set()
    for heading in HEADING.findall(FENCED_CODE.sub("", text)):
        words = re.sub(r"\[([^]]*)\]\([^)]*\)", r"\1", heading.rstrip(" #")).lower()
        base = re.sub(r"[^\w\- ]", "", words).replace(" ", "-")
        name, copy = base, 0
        while name in found:
            copy += 1
            name = f"{base}-{copy}"
        found.add(name)
    return found


def check(root: Path, names: list[str]) -> list[str]:
    problems = []
    for name in names:
        source = root / name
        text = blank_code(source.read_text(encoding="utf-8"))
        for link in LINK.finditer(text):
            target = link.group(1)
            if WEB.match(target):
                continue
            path, _, anchor = unquote(target).partition("#")
            file = source.parent / path if path else source
            line = text.count("\n", 0, link.start()) + 1
            if not file.exists():
                problems.append(f"{name}:{line}: {target}: no such file")
            elif (
                anchor
                and file.suffix == ".md"
                and anchor not in anchors(file.read_text(encoding="utf-8"))
            ):
                problems.append(f"{name}:{line}: {target}: no such heading")
    return problems


def main() -> int:
    listed = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.md"],
        capture_output=True,
        text=True,
        check=True,
    )
    names = sorted(name for name in listed.stdout.split("\0") if name and Path(name).exists())
    problems = check(Path("."), names)
    if problems:
        print("Doc link checks failed:", file=sys.stderr)
        for problem in problems:
            print(f"- {problem}", file=sys.stderr)
        return 1
    print(f"Doc link checks passed for {len(names)} file(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
