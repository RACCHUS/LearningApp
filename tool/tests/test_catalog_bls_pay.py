"""Tests for tool/catalog_bls_pay.py (GJ-4, typical pay and job openings)."""
from __future__ import annotations

import copy
import json
import os
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import catalog_bls_pay as pay  # noqa: E402


def sample(medians: int = 760) -> dict:
    codes = [f"{11 + i // 100:02d}-{1011 + i % 100:04d}" for i in range(medians)]
    return {
        "schema_version": 1,
        **pay.WAGES,
        "series": "BLS public data API",
        "soc_source": pay.SOC_URL,
        "fetched_on": "2026-12-11",
        "soc_codes": medians + 3,
        "medians": {c: 50_000 + i for i, c in enumerate(sorted(codes))},
        "groups": {"31-1120": 34_900},
        "group_of": {"31-1121": "31-1120", "31-1122": "31-1120"},
        "not_published": ["45-3031"],
    }


def problems(doc: dict) -> list[str]:
    raw = pay.render(doc)
    found = pay.check(doc, raw)
    # The pin is checked last, only when nothing else is wrong.
    return [p for p in found if "SHA-256" not in p]


class CheckTest(unittest.TestCase):
    def test_a_good_file_only_needs_its_pin(self):
        doc = sample()
        raw = pay.render(doc)
        self.assertEqual(problems(doc), [])
        found = pay.check(doc, raw)
        self.assertEqual(len(found), 1)
        self.assertIn("reviewed", found[0])
        with mock.patch.object(pay, "DATA_SHA256", pay.digest(raw)):
            self.assertEqual(pay.check(doc, raw), [])

    def test_windows_line_endings_do_not_change_the_pin(self):
        raw = pay.render(sample())
        self.assertEqual(pay.digest(raw), pay.digest(raw.replace(b"\n", b"\r\n")))

    def test_the_release_facts_are_fixed(self):
        for key, value in (("reference_period", "May 2024"), ("check_by", "2028-01-01"),
                           ("credit", "BLS"), ("source_url", "https://example.com/")):
            doc = sample()
            doc[key] = value
            self.assertTrue(any(key in p for p in problems(doc)), key)

    def test_dates_must_run_in_order(self):
        doc = sample()
        doc["fetched_on"] = "2027-05-01"
        self.assertIn("dates must run released_on < fetched_on < check_by", problems(doc))

    def test_wages_must_be_whole_dollars_in_range(self):
        for wage in (12, 1_500_000, 51_000.5, True, "51000"):
            doc = sample()
            doc["medians"]["11-1011"] = wage
            self.assertTrue(any("not a whole-dollar wage" in p for p in problems(doc)), wage)

    def test_codes_must_be_detailed_sorted_and_used_once(self):
        doc = sample()
        doc["medians"]["11-0000"] = 60_000
        doc["medians"] = dict(sorted(doc["medians"].items()))
        self.assertTrue(any("not a detailed SOC code" in p for p in problems(doc)))
        doc = sample()
        doc["not_published"] = ["45-3031", "11-1011"]
        self.assertTrue(any("sorted" in p for p in problems(doc)))
        doc = sample()
        doc["not_published"] = ["11-1011"]
        self.assertTrue(any("more than one" in p for p in problems(doc)))

    def test_a_group_must_be_the_jobs_own_broad_group(self):
        doc = sample()
        doc["group_of"]["31-1122"] = "29-1120"
        self.assertTrue(any("broad group" in p for p in problems(doc)))
        doc = sample()
        doc["groups"]["31-9090"] = 40_000
        self.assertIn("every group must be used", problems(doc))

    def test_too_few_medians_is_refused(self):
        self.assertTrue(any("expected at least" in p for p in problems(sample(100))))


class FetchTest(unittest.TestCase):
    def test_reads_the_annual_median_and_marks_missing_figures(self):
        answer = {
            "status": "REQUEST_SUCCEEDED",
            "message": ["No Data Available for Series OEUN000000000000011103113 Year: 2025"],
            "Results": {"series": [
                {"seriesID": "OEUN000000000000015125213",
                 "data": [{"year": "2025", "period": "A01", "value": "135980"}]},
                {"seriesID": "OEUN000000000000011103113", "data": []},
                {"seriesID": "OEUN000000000000029121513",
                 "data": [{"year": "2025", "period": "A01", "value": "-"}]},
            ]},
        }
        self.assertEqual(pay.parse_series(answer),
                         {"15-1252": 135980, "11-1031": None, "29-1215": None})

    def test_stops_at_the_daily_limit(self):
        with self.assertRaises(RuntimeError):
            pay.parse_series({"status": "REQUEST_NOT_PROCESSED", "message": ["daily threshold"]})
        with self.assertRaises(RuntimeError):
            pay.parse_series({"status": "REQUEST_SUCCEEDED", "Results": {"series": []},
                              "message": ["Requested Series list has been reduced to 25 series."]})

    def test_the_soc_list_is_pinned(self):
        with self.assertRaises(ValueError):
            pay.soc_codes(b"not the reviewed workbook")


class ImportTest(unittest.TestCase):
    def test_rows_carry_groups(self):
        body = pay.wage_payload(sample(), "a" * 64)
        self.assertEqual(body["p_release"]["reference_period"], "May 2025")
        self.assertEqual(body["p_release"]["check_by"], "2027-04-08")
        self.assertEqual(body["p_release"]["data_sha256"], "a" * 64)
        grouped = [r for r in body["p_rows"] if r.get("group_code")]
        self.assertEqual(grouped, [
            {"soc_code": "31-1121", "annual_median": 34_900, "group_code": "31-1120"},
            {"soc_code": "31-1122", "annual_median": 34_900, "group_code": "31-1120"},
        ])
        self.assertEqual(len(body["p_rows"]), 762)

    def test_production_needs_the_project_url_and_a_secret_key(self):
        with mock.patch.dict(os.environ, {"SUPABASE_URL": "https://other.supabase.co",
                                          "SUPABASE_SERVICE_ROLE_KEY": "sb_secret_" + "x" * 20}):
            with self.assertRaises(ValueError):
                pay.target(pay.PROJECT, None)
        with mock.patch.dict(os.environ, {"SUPABASE_URL": f"https://{pay.PROJECT}.supabase.co",
                                          "SUPABASE_SERVICE_ROLE_KEY": "eyJpublic"}):
            with self.assertRaises(ValueError):
                pay.target(pay.PROJECT, None)
        with self.assertRaises(ValueError):
            pay.target("wrongproject", None)

    def test_local_must_be_loopback(self):
        with mock.patch.dict(os.environ, {"SUPABASE_SERVICE_ROLE_KEY": "sb_secret_local"}):
            with self.assertRaises(ValueError):
                pay.target("", "http://example.com:54321")
            self.assertEqual(pay.target("", "http://127.0.0.1:56821")[0], "http://127.0.0.1:56821")

    def test_import_publishes_wages_then_projections(self):
        calls = []

        def fake_rpc(root, key, name, payload):
            calls.append((name, payload))
            return {"status": "published"}

        with mock.patch.object(pay, "rpc", fake_rpc):
            pay.ingest(sample(), "b" * 64, "http://127.0.0.1:1", "k")
        self.assertEqual([c[0] for c in calls], ["pay_import_wage_release", "pay_publish_projections_release"])
        self.assertEqual(calls[1][1]["p_source_release"], "BLS_EMP_2025_2035")
        self.assertEqual(calls[1][1]["p_check_by"], pay.PROJECTIONS["check_by"])


class ShippedFileTest(unittest.TestCase):
    def test_the_reviewed_file_passes(self):
        doc, raw = pay.load_data()
        self.assertEqual(pay.check(doc, raw), [])
        self.assertEqual(pay.main(["--check"]), 0)

    def test_the_shipped_file_has_the_credit_and_no_rank(self):
        doc, _ = pay.load_data()
        self.assertTrue(doc["credit"].startswith("Source: U.S. Bureau of Labor Statistics"))
        self.assertNotIn("rank", json.dumps(doc).lower())


if __name__ == "__main__":
    unittest.main()
