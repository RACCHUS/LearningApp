"""Checks that the committed Excel test workbooks carry no personal details.

Excel records who saved a workbook and where. The fixtures in
``supabase/functions/excel-workbook-check/testdata`` are saved by a real Excel
(``make_excel_fixtures.ps1``), so this looks inside every part of every one of
them for an author, a user folder or a machine path. It is run by
``tool/tests/test_excel_fixture_privacy.py`` and can be run by hand:

    python tool/software_learning/check_fixture_privacy.py
"""
from __future__ import annotations

import re
import sys
import zipfile
from pathlib import Path

FIXTURE_DIR = (
    Path(__file__).resolve().parents[2]
    / "supabase" / "functions" / "excel-workbook-check" / "testdata"
)

# A drive-letter path with a folder, a home folder, or a UNC share.
_PATHS = re.compile(
    rb"[A-Za-z]:[\\/](?:Users|Documents and Settings|home)[\\/]"
    rb"|/(?:Users|home)/[A-Za-z0-9._-]+"
    rb"|\\\\[A-Za-z0-9._-]+\\",
)
# Who wrote or last saved the workbook. Empty elements are fine.
_PEOPLE = re.compile(
    rb"<(?:dc:creator|cp:lastModifiedBy|Manager|Company)>\s*[^<\s][^<]*</",
)
_EMAIL = re.compile(rb"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")


def findings_in(path: Path) -> list[str]:
    raw = path.read_bytes()
    if not raw.startswith(b"PK\x03\x04"):
        # A password-protected workbook is an encrypted container: its
        # contents cannot be inspected, and Excel does not store the author
        # outside the encrypted stream.
        return []
    out: list[str] = []
    with zipfile.ZipFile(path) as archive:
        for name in archive.namelist():
            data = archive.read(name)
            for label, pattern in (("path", _PATHS), ("person", _PEOPLE), ("email", _EMAIL)):
                match = pattern.search(data)
                if match:
                    out.append(f"{path.name}: {name}: {label}: {match.group(0)[:60]!r}")
    return out


def all_findings(directory: Path = FIXTURE_DIR) -> list[str]:
    out: list[str] = []
    for path in sorted(directory.glob("*.xlsx")):
        out.extend(findings_in(path))
    return out


if __name__ == "__main__":
    problems = all_findings()
    for line in problems:
        print(line)
    print(f"{len(list(FIXTURE_DIR.glob('*.xlsx')))} workbooks checked, {len(problems)} problems")
    sys.exit(1 if problems else 0)
