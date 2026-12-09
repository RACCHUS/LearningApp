"""CLEP Introductory Psychology: reviewed practice questions reach the lessons (2026-R7).

The generator appends approved items from content/practice/clep_introductory_psychology.yaml
to each objective's lesson questions, after the two formative questions, so
every objective has at least 10 graded questions (lesson questions plus
simulation exam items).
"""
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tool.generate_clep_psychology_course import (  # noqa: E402
    approved_practice_by_objective,
    build_manifest,
    is_practice,
    validate_manifest_invariants,
)


def item(iid, status):
    return {"id": iid, "objective": "1.1", "prompt": "Who opened the first psychology laboratory?",
            "response_spec": {"options": ["Wundt", "James", "Freud"]}, "scoring_spec": {"correct_index": 0},
            "explanation": "Wundt, in Leipzig in 1879.", "concept_slugs": ["psyc-structuralism"],
            "citation": "original", "review": {"review_status": status}}


class PracticeCopyTest(unittest.TestCase):
    def load(self, items):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "practice.yaml"
            path.write_text(yaml.safe_dump({"items": items}), encoding="utf-8")
            return approved_practice_by_objective(path)

    def test_only_approved_items_are_copied(self):
        got = self.load([item("clep-psy-pr-1-1-a", "approved"), item("clep-psy-pr-1-1-b", "rejected")])
        self.assertEqual([q["id"] for q in got["1.1"]], ["clep-psy-pr-1-1-a"])
        self.assertEqual(got["1.1"][0]["question_text"], "Who opened the first psychology laboratory?")
        self.assertEqual(got["1.1"][0]["correct_answer"], 0)

    def test_practice_ids_keep_their_own_prefix(self):
        with self.assertRaises(ValueError):
            self.load([item("cleppsy-ho-1-1-a", "approved")])

    def test_missing_file_adds_nothing(self):
        self.assertEqual(approved_practice_by_objective(Path("no/such/file.yaml")), {})


class ManifestTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest = build_manifest()

    def test_invariants_still_hold(self):
        validate_manifest_invariants(self.manifest)

    def test_formative_questions_come_first(self):
        for d in self.manifest["domains"]:
            for o in d["objectives"]:
                for les in o["lessons"]:
                    kinds = [is_practice(q) for q in les["questions"]]
                    self.assertEqual(kinds[:2], [False, False], o["code"])
                    self.assertTrue(all(kinds[2:]), o["code"])

    def test_every_objective_has_ten_graded_questions(self):
        for d in self.manifest["domains"]:
            for o in d["objectives"]:
                graded = sum(len(les.get("questions") or []) + len(les.get("assessment_items") or [])
                             for les in o["lessons"])
                self.assertGreaterEqual(graded, 10, o["code"])

    def test_practice_ids_are_unique(self):
        ids = [q["id"] for d in self.manifest["domains"] for o in d["objectives"]
               for les in o["lessons"] for q in les["questions"] if is_practice(q)]
        self.assertEqual(len(ids), len(set(ids)))


if __name__ == "__main__":
    unittest.main()
