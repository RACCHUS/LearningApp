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


SOURCE = {"title": "Filling out the FAFSA form", "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"}
CHECKLISTS = {
    "schema_version": 1,
    "about": "Test checklists.",
    "check": {"checked_at": "2026-12-07", "checker_kind": "ai", "checker_label": "AI assistant",
              "method": "Compared each item with its source."},
    "checklists": [{
        "key": "fafsa", "revision": 1, "title": "Filling out the FAFSA", "summary": "What to have ready.",
        "suggested_for": ["academic_program"], "volatility_class": "V3", "check_by": "2027-09-30",
        "items": [{"id": "account", "text": "Make a StudentAid.gov account.", "sources": [SOURCE]},
                  {"id": "deadline", "text": "Note your deadlines.", "only_if": "under_18"}],
        "sources": [SOURCE],
    }],
}


class ChecklistTests(unittest.TestCase):
    def tree(self, manifest: dict, published: dict | None = None) -> Path:
        root = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(root, ignore_errors=True))
        (root / "content" / "checklists").mkdir(parents=True)
        (root / "content" / "checklists" / "readiness_checklists.json").write_text(
            json.dumps(manifest), encoding="utf-8")
        mig = root / "supabase" / "migrations"
        mig.mkdir(parents=True)
        body = json.dumps(published if published is not None else manifest, indent=2)
        (mig / "1_lists.sql").write_text(
            "SELECT public.publish_readiness_checklists($manifest$" + body + "$manifest$::jsonb);",
            encoding="utf-8")
        return root

    def test_a_matching_manifest_passes(self):
        self.assertEqual(v.check_checklists(self.tree(CHECKLISTS), TODAY), ([], []))

    def test_the_migration_copy_must_match(self):
        changed = copy.deepcopy(CHECKLISTS)
        changed["checklists"][0]["title"] = "Something else"
        errors, _ = v.check_checklists(self.tree(changed, published=CHECKLISTS), TODAY)
        self.assertTrue(any("publishes different checklists" in e for e in errors))

    def test_the_newest_publishing_migration_wins(self):
        changed = copy.deepcopy(CHECKLISTS)
        changed["checklists"][0]["revision"] = 2
        root = self.tree(changed, published=CHECKLISTS)
        (root / "supabase" / "migrations" / "2_lists.sql").write_text(
            f"SELECT public.publish_readiness_checklists($manifest${json.dumps(changed)}$manifest$::jsonb);",
            encoding="utf-8")
        self.assertEqual(v.check_checklists(root, TODAY)[0], [])

    def test_unknown_conditions_and_duplicate_ids_fail(self):
        bad = copy.deepcopy(CHECKLISTS)
        bad["checklists"][0]["items"][1]["only_if"] = "over_65"
        bad["checklists"][0]["items"][1]["id"] = "account"
        errors, _ = v.check_checklists(self.tree(bad), TODAY)
        self.assertTrue(any("only_if" in e for e in errors))
        self.assertTrue(any("unique slug" in e for e in errors))

    def test_item_dates_are_optional_but_checked(self):
        good = copy.deepcopy(CHECKLISTS)
        good["checklists"][0]["items"][0]["dates"] = [{"title": "Federal FAFSA deadline", "date": "2028-06-30"}]
        self.assertEqual(v.check_checklists(self.tree(good), TODAY)[0], [])
        for dates, needle in (
            ([], "1-3 dates"),
            ([{"title": "x", "date": "2028-06-30"}], "title needs"),
            ([{"title": "Deadline", "date": "2028-02-30"}], "YYYY-MM-DD"),
            ([{"title": "Deadline", "date": "30 June 2028"}], "YYYY-MM-DD"),
            ([{"title": "Deadline", "date": "2028-06-30", "time": "9:00"}], "exactly title and date"),
        ):
            bad = copy.deepcopy(CHECKLISTS)
            bad["checklists"][0]["items"][0]["dates"] = dates
            errors, _ = v.check_checklists(self.tree(bad), TODAY)
            self.assertTrue(any(needle in e for e in errors), (dates, errors))

    def test_item_sources_must_be_listed_on_the_checklist(self):
        bad = copy.deepcopy(CHECKLISTS)
        bad["checklists"][0]["sources"] = [{"title": "Other", "url": "https://example.org/"}]
        errors, _ = v.check_checklists(self.tree(bad), TODAY)
        self.assertTrue(any("missing from the checklist's sources" in e for e in errors))

    def test_a_check_and_check_by_date_are_required(self):
        bad = copy.deepcopy(CHECKLISTS)
        bad["check"]["checker_kind"] = "unknown"
        bad["checklists"][0]["check_by"] = "2026-12-01"
        errors, _ = v.check_checklists(self.tree(bad), TODAY)
        self.assertTrue(any("checker_kind" in e for e in errors))
        self.assertTrue(any("check_by must come after" in e for e in errors))

    def test_overdue_checklists_are_reported_not_failed(self):
        errors, overdue = v.check_checklists(self.tree(CHECKLISTS), date(2027, 10, 1))
        self.assertEqual(errors, [])
        self.assertEqual(overdue, ["content/checklists/readiness_checklists.json: fafsa: due since 2027-09-30"])


DIRECTORY = {
    "schema_version": 1,
    "about": "Test directory.",
    "check": {"checked_at": "2026-12-07", "checker_kind": "ai", "checker_label": "AI assistant",
              "method": "Compared each entry with its link."},
    "sections": [{
        "key": "federal-aid", "revision": 1, "topic": "paying", "region": "US",
        "title": "Federal student aid", "summary": "Grants, work-study and loans.",
        "volatility_class": "V3", "check_by": "2027-06-30",
        "entries": [{"id": "fafsa", "title": "The FAFSA", "text": "Fill it in every year.", "link": SOURCE},
                    {"id": "office", "title": "Your aid office", "text": "Ask them."}],
        "sources": [SOURCE],
    }],
}


class DirectoryTests(unittest.TestCase):
    def tree(self, manifest: dict, published: dict | None = None) -> Path:
        root = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(root, ignore_errors=True))
        (root / "content" / "pathways").mkdir(parents=True)
        (root / "content" / "pathways" / "pathway_directory.json").write_text(
            json.dumps(manifest), encoding="utf-8")
        mig = root / "supabase" / "migrations"
        mig.mkdir(parents=True)
        body = json.dumps(published if published is not None else manifest, indent=2)
        (mig / "1_directory.sql").write_text(
            "SELECT public.publish_pathway_directory($manifest$" + body + "$manifest$::jsonb);",
            encoding="utf-8")
        return root

    def test_a_matching_manifest_passes(self):
        self.assertEqual(v.check_directory(self.tree(DIRECTORY), TODAY), ([], []))

    def test_the_migration_copy_must_match(self):
        changed = copy.deepcopy(DIRECTORY)
        changed["sections"][0]["entries"][0]["text"] = "Something else"
        errors, _ = v.check_directory(self.tree(changed, published=DIRECTORY), TODAY)
        self.assertTrue(any("publishes a different directory" in e for e in errors))

    def test_topic_region_and_ids(self):
        bad = copy.deepcopy(DIRECTORY)
        bad["sections"][0]["topic"] = "pets"  # "jobs" is a topic since NS-9
        bad["sections"][0]["region"] = "Florida"
        bad["sections"][0]["entries"][1]["id"] = "fafsa"
        errors, _ = v.check_directory(self.tree(bad), TODAY)
        self.assertTrue(any("topic must be" in e for e in errors))
        self.assertTrue(any("region must be" in e for e in errors))
        self.assertTrue(any("unique slug" in e for e in errors))

    def test_fallback_line_is_optional_but_checked(self):
        good = copy.deepcopy(DIRECTORY)
        good["sections"][0]["topic"] = "jobs"
        good["sections"][0]["entries"][0]["fallback"] = "If the link doesn't open, search for it on the agency's site."
        errors, _ = v.check_directory(self.tree(good), TODAY)
        self.assertEqual(errors, [])
        bad = copy.deepcopy(DIRECTORY)
        bad["sections"][0]["entries"][0]["fallback"] = "x"
        errors, _ = v.check_directory(self.tree(bad), TODAY)
        self.assertTrue(errors)

    def test_entry_dates_are_optional_but_checked(self):
        good = copy.deepcopy(DIRECTORY)
        good["sections"][0]["entries"][0]["dates"] = [{"title": "Florida FAFSA deadline", "date": "2027-05-15"}]
        self.assertEqual(v.check_directory(self.tree(good), TODAY)[0], [])
        bad = copy.deepcopy(DIRECTORY)
        bad["sections"][0]["entries"][0]["dates"] = [{"title": "Deadline", "date": "2027-5-15"}] * 4
        errors, _ = v.check_directory(self.tree(bad), TODAY)
        self.assertTrue(any("1-3 dates" in e for e in errors))

    def test_entry_links_must_be_listed_sources(self):
        bad = copy.deepcopy(DIRECTORY)
        bad["sections"][0]["sources"] = [{"title": "Other", "url": "https://example.org/"}]
        errors, _ = v.check_directory(self.tree(bad), TODAY)
        self.assertTrue(any("missing from the section's sources" in e for e in errors))

    def test_overdue_sections_are_reported_not_failed(self):
        late = copy.deepcopy(DIRECTORY)
        late["sections"][0]["check_by"] = "2026-12-08"
        errors, overdue = v.check_directory(self.tree(late), date(2027, 1, 1))
        self.assertEqual(errors, [])
        self.assertEqual(len(overdue), 1)

    def test_no_manifest_is_fine(self):
        root = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(root, ignore_errors=True))
        self.assertEqual(v.check_directory(root, TODAY), ([], []))


if __name__ == "__main__":
    unittest.main()
