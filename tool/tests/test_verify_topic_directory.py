"""Tests for tool/verify_topic_directory.py (figure-it-out plan §7, FIO-10)."""
from __future__ import annotations

import contextlib
import copy
import io
import json
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify_topic_directory as vtd  # noqa: E402

TODAY = date(2026, 12, 11)
CTX = vtd.Context(
    goals={"clep-college-algebra"},
    routes={"/milestones", "/library"},
    licences={"bls": "public_domain_us_gov", "college-board-clep": "proprietary"},
    assets={"data/directory/life.json", "data/directory/school.json"},
)


def source(sid="gov", prefix="https://www.example.gov/", **extra):
    return {
        "id": sid, "publisher": "Example Agency", "kind": "federal_government",
        "url_prefixes": [prefix], "reuse": "public_domain",
        "reuse_evidence": {"url": prefix + "policies", "checked_at": "2026-12-11",
                           "statement": "Federal work, not copyrighted."},
        **extra,
    }


def entry(eid="citizenship", **extra):
    return {
        "id": eid, "name": eid.replace("-", " ").title(), "also_called": [],
        "picture": "🇺🇸", "spoken": eid, "kind": "life_test", "region": "US",
        "credential": None,
        "free_ways": [{"title": "Study", "url": "https://www.example.gov/study",
                       "source": "gov", "signup": False}],
        "checked": {"on": "2026-12-11", "by": "ai", "check_by": "2027-06-11"},
        **extra,
    }


def area(entries, name="life_tests", **extra):
    return {"schema_version": 1, "wave": 2, "area": name, "about": "x", "entries": entries, **extra}


def run(sources=None, files=None, ctx=CTX, today=TODAY):
    sources_doc = {"schema_version": 1, "sources": sources if sources is not None else [source()]}
    errors, by_id = vtd.check_sources(sources_doc, ctx)
    files = files if files is not None else {"life.json": area([entry()])}
    entry_errors, notes = vtd.check_entries(files, by_id, ctx, today)
    return errors + entry_errors, notes


class GoodDirectory(unittest.TestCase):
    def test_minimal_directory_passes(self):
        errors, notes = run()
        self.assertEqual(errors, [])
        self.assertEqual(notes, [])

    def test_shipped_directory_passes(self):
        errors, _notes, files = vtd.check(vtd.DIRECTORY, vtd.Context.from_repo(), date.today())
        self.assertEqual(errors, [])
        self.assertTrue(files)

    def test_entry_with_nothing_is_allowed_and_listed_as_a_gap(self):
        files = {"life.json": area([entry(), entry("hunting", free_ways=[])])}
        errors, _ = run(files=files)
        self.assertEqual(errors, [])
        self.assertEqual(vtd.gaps(files), ["life.json: hunting (Hunting)"])

    def test_ours_goal_and_page(self):
        files = {"life.json": area([
            entry(ours={"goal": "clep-college-algebra"}),
            entry("driving", ours={"route": "/milestones?category=driver", "title": "Driving"}),
        ])}
        self.assertEqual(run(files=files)[0], [])


class Problems(unittest.TestCase):
    def assertProblem(self, fragment, **kw):
        errors, _ = run(**kw)
        self.assertTrue(any(fragment in e for e in errors), f"{fragment!r} not in {errors}")

    def test_link_off_its_sources_site(self):
        e = entry()
        e["free_ways"][0]["url"] = "https://www.dmv.org/study"
        self.assertProblem("is not on 'gov'", files={"life.json": area([e])})

    def test_http_link(self):
        e = entry()
        e["free_ways"][0]["url"] = "http://www.example.gov/study"
        self.assertProblem("must be https", files={"life.json": area([e])})

    def test_unknown_source(self):
        e = entry()
        e["free_ways"][0]["source"] = "nobody"
        self.assertProblem("'nobody' is not in sources.json", files={"life.json": area([e])})

    def test_unreliable_source_kind(self):
        self.assertProblem("kind must be one of", sources=[source(kind="ad_site")])

    def test_source_without_reuse_terms(self):
        s = source()
        del s["reuse_evidence"]
        self.assertProblem("reuse_evidence", sources=[s])

    def test_reuse_beyond_the_shared_registry(self):
        self.assertProblem("goes beyond", sources=[source(content_sources_id="college-board-clep")])

    def test_registry_id_must_exist(self):
        self.assertProblem("is not in data/content_sources.json", sources=[source(content_sources_id="nope")])

    def test_unused_source(self):
        self.assertProblem("'other' is not used", sources=[source(), source("other", "https://other.gov/")])

    def test_duplicate_id_and_name(self):
        self.assertProblem("id also used", files={"life.json": area([entry(), entry()])})
        twin = entry("other", name="Citizenship")
        self.assertProblem("also used by", files={"life.json": area([entry(), twin])})

    def test_missing_spoken_picture_kind_region(self):
        for key, fragment in [("spoken", "spoken"), ("picture", "picture"), ("kind", "kind"), ("region", "region")]:
            e = entry()
            del e[key]
            self.assertProblem(fragment, files={"life.json": area([e])})

    def test_unknown_goal_or_page(self):
        self.assertProblem("has no manifest", files={"life.json": area([entry(ours={"goal": "nope"})])})
        self.assertProblem("no page '/nope'",
                           files={"life.json": area([entry(ours={"route": "/nope", "title": "x"})])})
        self.assertProblem("needs its title", files={"life.json": area([entry(ours={"route": "/library"})])})

    def test_leads_to_unknown_entry(self):
        self.assertProblem("is not an entry", files={"life.json": area([entry(leads_to=["nope"])])})

    def test_freshness(self):
        e = entry(checked={"on": "2027-01-01", "by": "ai", "check_by": "2027-06-01"})
        self.assertProblem("in the future", files={"life.json": area([e])})
        e = entry(checked={"on": "2026-12-11", "by": "ai", "check_by": "2028-06-01"})
        self.assertProblem("within a year", files={"life.json": area([e])})
        e = entry(checked={"on": "2026-12-11", "by": "robot", "check_by": "2027-06-01"})
        self.assertProblem("by one of", files={"life.json": area([e])})

    def test_overdue_is_a_note_not_an_error(self):
        e = entry(checked={"on": "2025-12-01", "by": "ai", "check_by": "2026-06-01"})
        errors, notes = run(files={"life.json": area([e])})
        self.assertEqual(errors, [])
        self.assertEqual(len(notes), 1)

    def test_every_state_needs_one_driving_test(self):
        tests = [entry(f"permit-{s.lower()}", kind="driving_test", region=s) for s in sorted(vtd.STATES)]
        self.assertEqual(run(files={"life.json": area(tests)})[0], [])
        self.assertProblem("no entry for WY", files={"life.json": area(tests[:-1])})
        twin = entry("permit-fl-2", kind="driving_test", region="FL")
        self.assertProblem("FL has 2 entries", files={"life.json": area(tests + [twin])})

    def test_groups(self):
        groups = {"permit": {"name": "Permit", "spoken": "Permit", "picture": "🚗"}}
        one = area([entry(group="permit")], groups=groups)
        self.assertProblem("a group needs two or more", files={"life.json": one})
        self.assertProblem("is not defined", files={"life.json": area([entry(group="permit")])})

    def test_file_must_ship_with_the_app(self):
        self.assertProblem("pubspec.yaml", files={"other.json": area([entry()])})

    def test_bad_area(self):
        self.assertProblem("area must be one of", files={"life.json": area([entry()], name="nope")})


class LoadAndMain(unittest.TestCase):
    def test_main_reports_problems_with_exit_1(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            (folder / "sources.json").write_text(json.dumps({"schema_version": 1, "sources": [source()]}),
                                                 encoding="utf-8")
            bad = copy.deepcopy(entry())
            bad["free_ways"][0]["url"] = "https://elsewhere.com/"
            (folder / "life.json").write_text(json.dumps(area([bad])), encoding="utf-8")
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                self.assertEqual(vtd.main(["--dir", str(folder)]), 1)
            self.assertIn("is not on 'gov'", err.getvalue())


if __name__ == "__main__":
    unittest.main()
