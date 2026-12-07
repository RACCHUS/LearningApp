"""Tests for tool/verify_content_freshness.py (content freshness plan, FR-2)."""
from __future__ import annotations

import copy
import json
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))
import verify_content_freshness as v  # noqa: E402

TODAY = date(2026, 12, 7)
CHECK = {
    "checked_at": "2026-10-31",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Compared each statement with the cited rule.",
    "sources": [{"title": "OSHA 29 CFR 1910.147", "url": "https://www.osha.gov/"}],
    "result": "confirmed",
}
BLOCK = {
    "volatility_class": "V3",
    "added": "2026-11-06",
    "last_changed": "2026-11-06",
    "check_by": "2027-01-31",
    "checks": [CHECK],
}


class BlockTests(unittest.TestCase):
    def errors(self, block):
        return v.check_block(block, "x", TODAY)[0]

    def test_a_complete_block_passes(self):
        self.assertEqual(self.errors(BLOCK), [])

    def test_a_block_with_no_checks_yet_passes(self):
        block = dict(BLOCK, checks=[])
        self.assertEqual(self.errors(block), [])

    def test_a_missing_block_fails(self):
        self.assertIn("x: missing freshness block", self.errors(None))

    def test_who_checked_it_is_required(self):
        block = copy.deepcopy(BLOCK)
        del block["checks"][0]["checker_kind"]
        self.assertTrue(any("checker_kind" in e for e in self.errors(block)))

    def test_sources_must_be_https(self):
        block = copy.deepcopy(BLOCK)
        block["checks"][0]["sources"][0]["url"] = "http://www.osha.gov/"
        self.assertTrue(any("https" in e for e in self.errors(block)))

    def test_check_by_must_follow_the_last_check(self):
        block = dict(BLOCK, check_by="2026-10-01")
        self.assertTrue(any("check_by must come after" in e for e in self.errors(block)))

    def test_a_check_cannot_be_in_the_future(self):
        block = copy.deepcopy(BLOCK)
        block["checks"][0]["checked_at"] = "2027-02-01"
        block["check_by"] = "2027-03-01"
        self.assertTrue(any("future" in e for e in self.errors(block)))

    def test_unknown_classes_and_keys_fail(self):
        self.assertTrue(any("volatility_class" in e for e in self.errors(dict(BLOCK, volatility_class="V4"))))
        self.assertTrue(any("unknown freshness keys" in e for e in self.errors(dict(BLOCK, verified=True))))

    def test_dates_must_be_iso(self):
        self.assertTrue(any("ISO date" in e for e in self.errors(dict(BLOCK, added="Nov 2026"))))


class TreeTests(unittest.TestCase):
    def make_tree(self, manifest_target: dict, faq_block=BLOCK, lesson_block=BLOCK) -> Path:
        root = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(root, ignore_errors=True))
        (root / "content").mkdir()
        (root / "data" / "seed_faqs").mkdir(parents=True)
        (root / "assets" / "lessons").mkdir(parents=True)
        import yaml

        (root / "content" / "course.yaml").write_text(yaml.safe_dump({"target": manifest_target}), encoding="utf-8")
        faq = {"id": "seed-faq-001"}
        if faq_block is not None:
            faq["freshness"] = faq_block
        (root / "data" / "seed_faqs" / "seed_faqs_manifest.json").write_text(
            json.dumps({"faqs": [faq]}), encoding="utf-8")
        lesson = {"title": "Lesson"}
        if lesson_block is not None:
            lesson["freshness"] = lesson_block
        (root / "assets" / "lessons" / "lesson.json").write_text(json.dumps(lesson), encoding="utf-8")
        return root

    def collect(self, root, today=TODAY):
        old = v.ROOT
        v.ROOT = root
        try:
            return v.collect(root, today)
        finally:
            v.ROOT = old

    def test_the_repository_passes(self):
        errors, _ = v.collect(ROOT)
        self.assertEqual(errors, [])

    def test_a_dated_tree_passes(self):
        root = self.make_tree({"volatility_class": "V3", "review_by": "2027-06-30"})
        self.assertEqual(self.collect(root), ([], []))

    def test_a_course_needs_a_class(self):
        errors, _ = self.collect(self.make_tree({"slug": "x"}))
        self.assertTrue(any("volatility_class" in e for e in errors))

    def test_regulated_courses_need_a_review_date(self):
        errors, _ = self.collect(self.make_tree({"volatility_class": "V3"}))
        self.assertTrue(any("review_by" in e for e in errors))

    def test_an_undated_faq_or_lesson_fails(self):
        errors, _ = self.collect(self.make_tree({"volatility_class": "V1"}, faq_block=None, lesson_block=None))
        self.assertIn("seed_faqs_manifest.json: seed-faq-001: missing freshness block", errors)
        self.assertIn("assets/lessons/lesson.json: missing freshness block", errors)

    def test_the_database_seed_must_match_the_manifest(self):
        faq = {"id": "seed-faq-001", "title": "Q?", "body_markdown": "Why?",
               "answer_markdown": "It's so.", "source_citation": "Rule 1."}
        root = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(root, ignore_errors=True))
        mig = root / "supabase" / "migrations"
        mig.mkdir(parents=True)
        (mig / "1_old.sql").write_text(
            "create or replace function public.seed_pilot_community_faqs() 'seed-faq-001', 'Q?', 'Why?', "
            "'Old answer. Source: Rule 1.'", encoding="utf-8")
        self.assertEqual(len(v.check_seeded_faq_sql(root, [faq])), 1)
        (mig / "2_new.sql").write_text(
            "create or replace function public.seed_pilot_community_faqs() 'seed-faq-001', 'Q?', 'Why?', "
            "'It''s so. Source: Rule 1.'", encoding="utf-8")
        self.assertEqual(v.check_seeded_faq_sql(root, [faq]), [])
        self.assertEqual(v.check_seeded_faq_sql(root, [dict(faq, id="seed-faq-019")]), [])

    def test_overdue_is_reported_but_not_an_error(self):
        root = self.make_tree({"volatility_class": "V1"})
        errors, overdue = self.collect(root, today=date(2027, 2, 1))
        self.assertEqual(errors, [])
        self.assertEqual(len(overdue), 2)
        self.assertIn("due since 2027-01-31", overdue[0])


if __name__ == "__main__":
    unittest.main()
