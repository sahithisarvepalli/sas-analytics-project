"""Tests for ci/check_doc_links.py."""

from __future__ import annotations

from pathlib import Path

import check_doc_links as links
import pytest

GUIDE = "# Guide\n\n## If It Fails?\n\n## Run `make`\n\n## Twice\n\n## Twice\n\n```bash\n# Not a heading\n```\n"


@pytest.mark.parametrize(
    ("text", "problem"),
    [
        ("[a](docs/guide.md)", None),
        ("[a](docs/guide.md#if-it-fails)", None),
        ("[a](docs/guide.md#run-make)", None),
        ("[a](docs/guide.md#twice-1)", None),
        ("[a](docs)", None),
        ("[a](https://example.com/none)", None),
        ("`[a](none.md)`", None),
        ("```text\n[a](none.md)\n```", None),
        ("# Top\n\n[a](#top)", None),
        ("one\n\n[a](docs/none.md)", "README.md:3: docs/none.md: no such file"),
        ("[a](docs/guide.md#none)", "README.md:1: docs/guide.md#none: no such heading"),
        ("[a](docs/guide.md#not-a-heading)", "no such heading"),
        ("[a](#none)", "no such heading"),
    ],
)
def test_links(tmp_path: Path, text: str, problem: str | None) -> None:
    (tmp_path / "docs").mkdir()
    (tmp_path / "docs/guide.md").write_text(GUIDE)
    (tmp_path / "README.md").write_text(text + "\n")
    found = links.check(tmp_path, ["README.md", "docs/guide.md"])
    if problem is None:
        assert found == []
    else:
        assert len(found) == 1
        assert problem in found[0]
