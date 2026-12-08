"""Tests for tool/gated_lessons.py (next-steps plan NS-2)."""
from __future__ import annotations

import copy
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))

import gated_lessons as g  # noqa: E402

TIP = "a5e00002-0000-4000-8000-0000000f0101"


def lesson() -> dict:
    return {
        "lesson_id": "a5e00002-0000-4000-8000-0000000f0001",
        "feature_key": "learning.example_guide",
        "title": "Example guide",
        "description": "An example.",
        "freshness": {"volatility_class": "V3", "added": "2026-12-08", "last_changed": "2026-12-08",
                      "check_by": "2027-06-30", "checks": []},
        "concepts": [{
            "id": TIP, "concept_text": "Never pay to get a job",
            "example_text": "Honest employers never charge you.\n\nEvidence: official guidance.\nSource: FTC.",
            "evidence": "official", "freshness_class": "V3", "check_by": "2027-06-30",
            "sources": [{"citation": "Federal Trade Commission. Job Scams.",
                         "url": "https://consumer.ftc.gov/articles/job-scams", "read": "official_page"}],
        }],
        "terms": [{"id": "a5e00002-0000-4000-8000-0000000f0201", "term": "Fake-check scam",
                   "definition": "A job that sends a check and wants money back.", "tip": TIP}],
        "questions": [{"id": "a5e00002-0000-4000-8000-0000000f0301", "question_text": "Should you pay a fee to get a job?",
                       "options": ["Yes", "No"], "correct_answer": 1, "explanation": "Honest employers never charge.",
                       "tip": TIP}],
    }


class ValidateTest(unittest.TestCase):
    def errors(self, data: dict) -> list[str]:
        return g.validate(data, "x.json")

    def test_a_good_lesson_passes(self):
        self.assertEqual(self.errors(lesson()), [])

    def test_each_tip_needs_a_known_evidence_label_shown_to_the_learner(self):
        data = lesson()
        data["concepts"][0]["evidence"] = "anecdote"
        self.assertTrue(any("evidence must be one of" in e for e in self.errors(data)))
        data = lesson()
        data["concepts"][0]["example_text"] = "Honest employers never charge you. Source: FTC."
        self.assertTrue(any("Evidence: official" in e for e in self.errors(data)))

    def test_only_common_practice_may_go_without_a_source(self):
        data = lesson()
        data["concepts"][0]["sources"] = []
        self.assertTrue(any("needs at least one source" in e for e in self.errors(data)))
        data["concepts"][0]["evidence"] = "common_practice"
        data["concepts"][0]["example_text"] = "Say thank you.\n\nEvidence: common practice."
        self.assertEqual(self.errors(data), [])

    def test_sources_need_an_https_link_and_how_they_were_read(self):
        data = lesson()
        data["concepts"][0]["sources"][0]["url"] = "http://consumer.ftc.gov/articles/job-scams"
        data["concepts"][0]["sources"][0]["read"] = "summary"
        errors = self.errors(data)
        self.assertTrue(any("url must be https" in e for e in errors))
        self.assertTrue(any("read must be one of" in e for e in errors))

    def test_practice_must_rest_on_a_tip(self):
        data = lesson()
        data["questions"][0]["tip"] = "a5e00002-0000-4000-8000-0000000f0999"
        self.assertTrue(any("tip must name" in e for e in self.errors(data)))

    def test_questions_need_a_valid_answer_and_distinct_options(self):
        data = lesson()
        data["questions"][0]["correct_answer"] = 2
        self.assertTrue(any("correct_answer" in e for e in self.errors(data)))
        data = lesson()
        data["questions"][0]["options"] = ["Yes", "Yes"]
        self.assertTrue(any("distinct" in e for e in self.errors(data)))

    def test_the_lesson_is_rechecked_no_later_than_its_earliest_tip(self):
        data = lesson()
        data["freshness"]["check_by"] = "2027-12-31"
        self.assertTrue(any("earliest tip" in e for e in self.errors(data)))

    def test_an_official_rule_makes_the_lesson_v3(self):
        data = lesson()
        data["freshness"]["volatility_class"] = "V1"
        self.assertTrue(any("must be V3" in e for e in self.errors(data)))

    def test_ids_are_unique(self):
        data = lesson()
        data["terms"][0]["id"] = TIP
        self.assertTrue(any("duplicate id" in e for e in self.errors(data)))


class SqlTest(unittest.TestCase):
    def test_quotes_are_escaped_and_rows_keep_their_ids(self):
        data = lesson()
        data["concepts"][0]["concept_text"] = "Don't pay"
        sql = g.sql_block(data, "content/gated_lessons/x.json")
        self.assertIn("'Don''t pay'", sql)
        self.assertIn("ON CONFLICT (id) DO UPDATE", sql)
        self.assertIn("INSERT INTO private.lesson_feature_gates", sql)
        self.assertIn("SELECT private.sync_gated_lessons('learning.example_guide');", sql)
        self.assertTrue(sql.startswith(g.marker(data)))


class MigrationParityTest(unittest.TestCase):
    def tree(self, data: dict, migration_sql: str | None) -> Path:
        root = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: shutil.rmtree(root, ignore_errors=True))
        (root / g.LESSON_DIR).mkdir(parents=True)
        (root / g.LESSON_DIR / "x.json").write_text(json.dumps(data), encoding="utf-8")
        (root / "supabase" / "migrations").mkdir(parents=True)
        if migration_sql is not None:
            (root / "supabase" / "migrations" / "1_seed.sql").write_text(migration_sql, encoding="utf-8")
        return root

    def test_the_repository_passes(self):
        self.assertEqual(g.collect(ROOT), [])

    def test_a_lesson_needs_a_seed_migration(self):
        errors = g.collect(self.tree(lesson(), None))
        self.assertTrue(any("no migration seeds this lesson" in e for e in errors))

    def test_an_edited_tip_needs_a_new_migration(self):
        data = lesson()
        seeded = g.sql_block(data, "content/gated_lessons/x.json")
        edited = copy.deepcopy(data)
        edited["concepts"][0]["concept_text"] = "Never, ever pay to get a job"
        root = self.tree(edited, seeded)
        errors = g.collect(root)
        self.assertTrue(any("differs from the file" in e for e in errors))
        (root / "supabase" / "migrations" / "2_fix.sql").write_text(
            g.sql_block(edited, "content/gated_lessons/x.json"), encoding="utf-8")
        self.assertEqual(g.collect(root), [])


if __name__ == "__main__":
    unittest.main()
