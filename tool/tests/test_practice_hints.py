"""Tests for tool/practice_hints.py (Phase 6, help when stuck)."""
from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

# practice_hints reads YAML and, through verify_held_out_items, SymPy: this
# suite needs the pinned venv, so early feedback leaves it to the verify job.
import yaml  # noqa: F401

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import practice_hints as ph  # noqa: E402

# Shared with test/models/practice_hint_test.dart: both sides must agree.
VECTOR_PROMPT = "A shirt costs $20.\n\n  Answer with a number."
VECTOR_SHA = "6ccc181a4081a06fd392d5033baeec49466138e44759e2535e5b79f66aee2faa"


class FingerprintTest(unittest.TestCase):
    def test_shared_vector(self):
        self.assertEqual(ph.fingerprint(VECTOR_PROMPT), VECTOR_SHA)

    def test_number_line_and_whitespace_do_not_matter(self):
        self.assertEqual(ph.fingerprint("A shirt costs $20."), VECTOR_SHA)
        self.assertEqual(ph.fingerprint("  A shirt\ncosts $20.  "), VECTOR_SHA)

    def test_a_changed_prompt_no_longer_matches(self):
        self.assertNotEqual(ph.fingerprint("A shirt costs $21."), VECTOR_SHA)

    def test_numbers_in(self):
        self.assertEqual(ph.numbers_in("7% of $1,200 is 84, or 0.07"),
                         {ph.Decimal("7"), ph.Decimal("1200"), ph.Decimal("84"), ph.Decimal("0.07")})


class MapTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.doc = json.loads(ph.HINTS.read_text(encoding="utf-8"))

    def test_bundled_map_passes(self):
        self.assertEqual(ph.check(self.doc), [])

    def _broken(self, **changes):
        doc = copy.deepcopy(self.doc)
        doc["entries"][0].update(changes)
        return ph.check(doc)

    def test_stale_fingerprint_fails(self):
        self.assertTrue(any("stale" in p for p in self._broken(prompt_sha256="0" * 64)))

    def test_unknown_item_fails(self):
        self.assertTrue(any("not an approved" in p for p in self._broken(practice_item="nope")))

    def test_unknown_bridge_fails(self):
        self.assertTrue(any("unknown bridge" in p for p in self._broken(bridge_id="bridge-nope")))

    def test_reminder_must_be_a_teach_block(self):
        entry = self.doc["entries"][0]
        problems = self._broken(reminder_block=entry["example_block"])
        self.assertTrue(any("reminder_block" in p for p in problems))

    def test_example_must_be_an_example_block(self):
        entry = self.doc["entries"][0]
        problems = self._broken(example_block=entry["reminder_block"])
        self.assertTrue(any("example_block" in p for p in problems))

    def test_duplicates_fail(self):
        doc = copy.deepcopy(self.doc)
        doc["entries"].append(copy.deepcopy(doc["entries"][0]))
        self.assertTrue(any("appears 2 times" in p for p in ph.check(doc)))

    def test_example_with_the_answer_fails(self):
        # pa1e-pr-6-3-a: 8.5% tax on $260 is 22.1. A worked example that
        # states 22.1 would give the answer away.
        original = ph.bridges

        def patched():
            data = original()
            for block in data["bridge-percent-of-number"]["examples"]:
                block["text"] = "The tax is 22.1 dollars."
            return data

        ph.bridges = patched
        try:
            problems = ph.check(self.doc)
        finally:
            ph.bridges = original
        self.assertTrue(any("contains the answer" in p for p in problems))

    def test_held_out_prompts_never_get_hints(self):
        original = ph.held_out_fingerprints
        target = self.doc["entries"][0]["prompt_sha256"]
        ph.held_out_fingerprints = lambda: {target}
        try:
            problems = ph.check(self.doc)
        finally:
            ph.held_out_fingerprints = original
        self.assertTrue(any("held-out" in p for p in problems))


if __name__ == "__main__":
    unittest.main()
