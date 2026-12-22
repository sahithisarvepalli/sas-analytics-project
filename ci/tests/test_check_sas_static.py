"""Tests for ci/check_sas_static.py."""

from __future__ import annotations

from pathlib import Path

import check_sas_static as static
import pytest

HEADER = "/*\nPurpose: a\nInputs: b\nOutputs: c\nUsage: d\n*/\n"


@pytest.mark.parametrize(
    ("body", "expected"),
    [
        ("%let a = %sysget(PROJECT_ROOT);\n", 0),
        ("%let a = /tmp/x;\n", 1),
        ("%let a = C:\\x;\n", 1),
        ('%include "/tmp/x.sas";\n', 1),
        ('filename a "/home/u12345678/x.csv";\n', 1),
        ('libname a "/tmp";\n', 1),
        ("x 'ls';\n", 1),
        ('filename a pipe "ls";\n', 1),
        ("%macro a();\n%mend a;\n%a()\n", 0),
        ("%macro a;\n%mend a;\n%a\n", 0),
        ("/* %a() */\n%macro a;\n%mend a;\n%a\n", 0),
        ("%macro a;\n%mend a;\n%a()\n", 1),
    ],
)
def test_program_body(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, body: str, expected: int
) -> None:
    (tmp_path / "a.sas").write_text(HEADER + body)
    monkeypatch.chdir(tmp_path)
    assert static.main() == expected


def test_missing_header_fails(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    (tmp_path / "a.sas").write_text("run;\n")
    monkeypatch.chdir(tmp_path)
    assert static.main() == 1
