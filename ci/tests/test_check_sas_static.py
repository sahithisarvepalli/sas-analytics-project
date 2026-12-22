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


@pytest.mark.parametrize(
    ("macro", "included", "problem"),
    [
        ("%macro load(a=);\n%mend load;\n", "load", None),
        ("%macro other;\n%mend other;\n", "load", "must define only %macro load, found other"),
        ("%macro load;\n%mend;\n%macro b;\n%mend;\n", "load", "found load, b"),
        ("%macro load;\n%mend load;\n", "other", "not included"),
    ],
)
def test_macro_files(tmp_path: Path, macro: str, included: str, problem: str | None) -> None:
    (tmp_path / "src/macros").mkdir(parents=True)
    (tmp_path / "src/pipeline").mkdir()
    (tmp_path / "src/macros/load.sas").write_text(HEADER + macro)
    (tmp_path / "src/pipeline/pipeline_config.sas").write_text(
        f'%include "&PROJECT_ROOT./src/macros/{included}.sas";\n'
    )
    found = static.macro_file_violations(tmp_path)
    if problem is None:
        assert found == []
    else:
        assert len(found) == 1
        assert problem in found[0]
