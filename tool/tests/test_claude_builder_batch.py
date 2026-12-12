"""Tests for tool/claude_builder_batch.py: it never approves without the owner's words."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))

import claude_builder_batch as batch  # noqa: E402


class BatchTest(unittest.TestCase):
    def test_submit_needs_the_owners_words(self):
        with self.assertRaises(SystemExit), mock.patch("sys.stderr"):
            batch.main(["submit", "content/builds/x/requests/y.json"])

    def test_without_owner_words_the_run_is_left_for_github(self):
        with mock.patch.object(batch, "dispatch", return_value="123"), \
                mock.patch.object(batch, "approve") as approve, \
                mock.patch("subprocess.run"), mock.patch("builtins.print"):
            batch.run_action("status", None, "batch b", batch="b")
        approve.assert_not_called()

    def test_approval_quotes_the_owner(self):
        with mock.patch.object(batch, "dispatch", return_value="123"), \
                mock.patch.object(batch, "approve") as approve, mock.patch("subprocess.run"):
            batch.run_action("submit", "Yes, send top-up 5", "content/builds/x/requests/y.json")
        approve.assert_called_once()
        self.assertIn('owner said "Yes, send top-up 5"', approve.call_args[0][1])


if __name__ == "__main__":
    unittest.main()
