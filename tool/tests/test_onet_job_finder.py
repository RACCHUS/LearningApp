"""Tests for tool/onet_job_finder.py (figure-it-out plan FIO-1, §12.1-§12.2)."""
from __future__ import annotations

import copy
import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import onet_job_finder as ojf  # noqa: E402

AREAS = ojf.INTEREST_AREAS


def interest_rows(code, values):
    return "".join(
        f"{code},Job,1.B.1.{i},{area},OI,Occupational Interests,{value},02/2026,Analyst\n"
        for i, (area, value) in enumerate(zip(AREAS, values))
    ) + f"{code},Job,1.B.2.a,First Interest High-Point,IH,Interest High-Point,4.00,02/2026,Analyst\n"


FIXTURE = {
    "occupation_data.csv": (
        "O*NET-SOC Code,Title,Description\n"
        "29-1141.00,Registered Nurses,Cares for patients.\n"
        "47-2111.00,Electricians,Wires buildings.\n"
        "11-9199.00,Managers  All Other,A catch-all group.\n"
    ),
    "sample_of_reported_titles.csv": (
        "O*NET-SOC Code,Title,Reported Job Title,Shown in My Next Move\n"
        "29-1141.00,Registered Nurses,Charge Nurse,N\n"
        "29-1141.00,Registered Nurses,Staff Nurse,Y\n"
        "29-1141.00,Registered Nurses,Registered Nurse,Y\n"
        "11-9199.00,Managers All Other,Compliance Manager,Y\n"
    ),
    "job_titles.csv": (
        "O*NET-SOC Code,Title,Job Title,Short Title,Source(s)\n"
        '29-1141.00,Registered Nurses,Staff Registered Nurse (Staff RN),Staff RN,08\n'
        '29-1141.00,Registered Nurses,"  Staff   nurse ",,08\n'
        "29-1141.00,Registered Nurses,REGISTERED NURSES,,08\n"
        "29-1141.00,Registered Nurses,Registered Nurse (RN),RN,08\n"
        "47-2111.00,Electricians,Wireman,,10\n"
    ),
    "career_interest_types.csv": (
        "O*NET-SOC Code,Title,Element ID,Element Name,Scale ID,Scale Name,Data Value,Date,Domain Source\n"
        + interest_rows("29-1141.00", ["3.456", "4.71", "1.34", "5.57", "2.38", "4.75"])
        + interest_rows("47-2111.00", ["6.9", "3.0", "1.0", "1.5", "2.0", "3.2"])
    ),
    "job_zones.csv": (
        "O*NET-SOC Code,Title,Job Zone,Date,Domain Source\n"
        "29-1141.00,Registered Nurses,4,08/2023,Analyst\n"
        "47-2111.00,Electricians,3,08/2023,Analyst\n"
        "11-9199.00,Managers All Other,4,08/2023,Analyst\n"
    ),
}


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        hashes = {}
        for name, text in FIXTURE.items():
            data = text.encode("utf-8")
            (self.dir / name).write_bytes(data)
            hashes[name] = hashlib.sha256(data).hexdigest()
        patcher = mock.patch.dict(ojf.FILES, hashes)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(self.tmp.cleanup)

    def jobs(self):
        return {j["code"]: j for j in ojf.build(self.dir)["jobs"]}

    def test_names_in_the_order_people_use_them_without_repeats(self):
        nurse = self.jobs()["29-1141.00"]
        # Reported titles shown in My Next Move first, then the other reported
        # ones, then short titles, then the rest. The job's own title (in any
        # case) and repeats are dropped; spaces are tidied.
        self.assertEqual(nurse["names"], [
            "Staff Nurse", "Registered Nurse", "Charge Nurse",
            "Staff RN", "RN",
            "Staff Registered Nurse (Staff RN)", "Registered Nurse (RN)",
        ])

    def test_keeps_six_interest_scores_and_the_job_zone(self):
        jobs = self.jobs()
        self.assertEqual(jobs["29-1141.00"]["interests"], [3.46, 4.71, 1.34, 5.57, 2.38, 4.75])
        self.assertEqual(jobs["29-1141.00"]["zone"], 4)
        self.assertEqual(jobs["47-2111.00"]["names"], ["Wireman"])
        self.assertEqual(jobs["47-2111.00"]["zone"], 3)

    def test_leaves_out_groups_without_interest_scores(self):
        self.assertNotIn("11-9199.00", self.jobs())

    def test_refuses_a_file_that_is_not_the_pinned_one(self):
        (self.dir / "job_zones.csv").write_text("changed\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "job_zones.csv: SHA-256"):
            ojf.build(self.dir)

    def test_credit_and_changes_travel_with_the_file(self):
        finder = ojf.build(self.dir)
        self.assertEqual(finder["credit"], ojf.CREDIT)
        self.assertIn("CC BY 4.0", finder["credit"])
        self.assertEqual(finder["interest_areas"], AREAS)


class CheckTests(unittest.TestCase):
    def setUp(self):
        self.good = {
            "schema_version": 1,
            "release": ojf.RELEASE,
            "source_url": ojf.SOURCE_URL,
            "license_url": ojf.LICENSE_URL,
            "credit": ojf.CREDIT,
            "changes": ojf.CHANGES,
            "files": ojf.FILES,
            "interest_areas": AREAS,
            "jobs": [
                {"code": f"11-{i:04d}.00", "zone": 3, "interests": [1, 2, 3, 4, 5, 6], "names": ["A", "B"]}
                for i in range(ojf.MIN_JOBS)
            ],
        }

    def problems(self, finder, size=1000):
        return ojf.check(finder, size)

    def test_good_file_passes(self):
        self.assertEqual(self.problems(self.good), [])

    def test_size_limit(self):
        self.assertTrue(any("limit" in p for p in self.problems(self.good, ojf.MAX_BYTES + 1)))

    def test_missing_credit(self):
        bad = copy.deepcopy(self.good)
        bad["credit"] = "nothing"
        self.assertIn("credit differs from the generator", self.problems(bad))

    def test_bad_job_rows(self):
        bad = copy.deepcopy(self.good)
        bad["jobs"][0]["interests"] = [1, 2, 3]
        bad["jobs"][1]["zone"] = 7
        bad["jobs"][2]["names"] = ["Nurse", "nurse"]
        bad["jobs"][3]["interests"] = [True, 2, 3, 4, 5, 6]
        problems = self.problems(bad)
        self.assertIn("11-0000.00: interests must be six scores from 1 to 7", problems)
        self.assertIn("11-0001.00: Job Zone must be 1 to 5", problems)
        self.assertIn("11-0002.00: repeated names", problems)
        self.assertIn("11-0003.00: interests must be six scores from 1 to 7", problems)

    def test_too_few_or_unsorted_jobs(self):
        bad = copy.deepcopy(self.good)
        bad["jobs"] = list(reversed(bad["jobs"]))[:10]
        problems = self.problems(bad)
        self.assertIn("only 10 occupations", problems)
        self.assertIn("occupation codes must be sorted and distinct", problems)


class ShippedFileTests(unittest.TestCase):
    def test_shipped_file_passes_and_covers_every_job_in_the_job_list(self):
        raw = ojf.ASSET.read_bytes()
        finder = json.loads(raw)
        self.assertEqual(ojf.check(finder, len(raw)), [])
        words = json.loads((ojf.ROOT / "assets" / "onet" / "onet_31_0_job_words.json").read_text(encoding="utf-8"))
        finder_codes = {j["code"] for j in finder["jobs"]}
        missing = [j["code"] for j in words["jobs"] if j["code"] not in finder_codes]
        self.assertEqual(missing, [])

    def test_common_names_find_the_job(self):
        finder = json.loads(ojf.ASSET.read_text(encoding="utf-8"))
        names = {j["code"]: {n.casefold() for n in j["names"]} for j in finder["jobs"]}
        self.assertIn("rn", names["29-1141.00"])
        self.assertIn("staff nurse", names["29-1141.00"])


if __name__ == "__main__":
    unittest.main()
