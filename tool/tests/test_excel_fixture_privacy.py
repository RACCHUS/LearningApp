"""The committed Excel test workbooks carry no author, path or address."""
from __future__ import annotations

import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "software_learning"))

import check_fixture_privacy as privacy  # noqa: E402


def _workbook(directory: Path, name: str, core: str) -> Path:
    path = directory / name
    with zipfile.ZipFile(path, "w") as archive:
        archive.writestr("docProps/core.xml", core)
    return path


class FixturePrivacyTest(unittest.TestCase):
    def test_committed_fixtures_are_clean(self) -> None:
        workbooks = sorted(privacy.FIXTURE_DIR.glob("*.xlsx"))
        self.assertGreaterEqual(len(workbooks), 15)
        self.assertEqual(privacy.all_findings(), [])

    def test_an_author_is_found(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = _workbook(Path(tmp), "a.xlsx", "<dc:creator>Someone Real</dc:creator>")
            self.assertEqual(len(privacy.findings_in(path)), 1)
            self.assertIn("person", privacy.findings_in(path)[0])

    def test_a_user_folder_is_found(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = _workbook(Path(tmp), "a.xlsx", "<x>C:\\Users\\someone\\Budget.xlsx</x>")
            self.assertIn("path", privacy.findings_in(path)[0])

    def test_an_address_is_found(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = _workbook(Path(tmp), "a.xlsx", "<x>someone@example.org</x>")
            self.assertIn("email", privacy.findings_in(path)[0])

    def test_empty_author_fields_are_fine(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = _workbook(
                Path(tmp), "a.xlsx",
                "<dc:creator></dc:creator><cp:lastModifiedBy></cp:lastModifiedBy>",
            )
            self.assertEqual(privacy.findings_in(path), [])


if __name__ == "__main__":
    unittest.main()
