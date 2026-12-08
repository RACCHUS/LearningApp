"""Tests for tool/onet_job_words.py (next-steps plan NS-4)."""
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
import onet_job_words as ojw  # noqa: E402

SKILL_HEADER = ("O*NET-SOC Code,Title,Element ID,Element Name,Scale ID,Scale Name,Data Value,N,"
                "Standard Error,Lower CI Bound,Upper CI Bound,Recommend Suppress,Not Relevant,Date,Domain Source\n")


def skill(code, name, value, scale="IM", suppress="N", not_relevant=""):
    return f'{code},Job,2.A.1,{name},{scale},Importance,{value},8,0.1,1,2,{suppress},{not_relevant},08/2023,Analyst\n'


FIXTURE = {
    "occupation_data.csv": (
        "O*NET-SOC Code,Title,Description\n"
        "11-0000.00,Busy Job,Does a lot.\n"
        "22-0000.00,Quiet Job,Does little.\n"
        "33-0000.00,Empty Job,No data.\n"
    ),
    "essential_skills.csv": SKILL_HEADER + "".join([
        skill("11-0000.00", "Reading Comprehension", "4.50"),
        skill("11-0000.00", "Writing", "2.90"),
        skill("11-0000.00", "Speaking", "4.00", scale="LV"),
        skill("11-0000.00", "Mathematics", "4.80", suppress="Y"),
        skill("22-0000.00", "Active Listening", "3.00"),
    ]),
    "transferable_skills.csv": SKILL_HEADER + "".join(
        skill("11-0000.00", f"Skill {i}", f"{3.0 + i / 10:.2f}") for i in range(9)
    ) + skill("11-0000.00", "Not Here", "4.90", not_relevant="Y"),
    "task_statements.csv": (
        "O*NET-SOC Code,Title,Task ID,Task,Task Type,Incumbents Responding,Date,Domain Source\n"
        + "".join(f'11-0000.00,Busy Job,{100 + i},"Core task {i}",Core,9,08/2023,Incumbent\n' for i in range(7))
        + '11-0000.00,Busy Job,200,"Extra task",Supplemental,9,08/2023,Incumbent\n'
    ),
    "task_ratings.csv": (
        "O*NET-SOC Code,Title,Task ID,Task,Scale ID,Scale Name,Category,Data Value,N,Standard Error,"
        "Lower CI Bound,Upper CI Bound,Recommend Suppress,Date,Domain Source\n"
        + "".join(f'11-0000.00,Busy Job,{100 + i},"Core task {i}",IM,Importance,,{1 + i / 2:.2f},9,0.1,1,2,N,08/2023,Incumbent\n'
                  for i in range(7))
        + '11-0000.00,Busy Job,100,"Core task 0",IM,Importance,,9.00,9,0.1,1,2,Y,08/2023,Incumbent\n'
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
        patcher = mock.patch.dict(ojw.FILES, hashes)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(self.tmp.cleanup)

    def test_keeps_the_most_important_skills_and_core_tasks(self):
        words = ojw.build(self.dir)
        jobs = {j["code"]: j for j in words["jobs"]}
        busy = jobs["11-0000.00"]
        skills = [words["skills"][i] for i in busy["skills"]]
        self.assertEqual(len(skills), ojw.MAX_SKILLS)
        self.assertEqual(skills[:2], ["Reading Comprehension", "Skill 8"])
        for left_out in ("Writing", "Speaking", "Mathematics", "Not Here", "Skill 0"):
            self.assertNotIn(left_out, skills)
        self.assertEqual(busy["tasks"], [f"Core task {i}" for i in (6, 5, 4, 3, 2)])
        self.assertNotIn("Extra task", busy["tasks"])

    def test_drops_jobs_with_nothing_and_keeps_a_skill_only_job(self):
        jobs = {j["code"]: j for j in ojw.build(self.dir)["jobs"]}
        self.assertNotIn("33-0000.00", jobs)
        self.assertEqual(jobs["22-0000.00"]["tasks"], [])

    def test_refuses_a_file_that_is_not_the_pinned_one(self):
        (self.dir / "task_statements.csv").write_text("changed", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            ojw.build(self.dir)


class CheckTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw = ojw.ASSET.read_bytes()
        cls.words = json.loads(cls.raw)

    def test_the_shipped_file_passes(self):
        self.assertEqual(ojw.check(self.words, len(self.raw)), [])

    def test_the_shipped_file_is_exactly_what_the_generator_writes(self):
        self.assertEqual(ojw.encode(self.words).encode("utf-8"), self.raw)

    def test_catches_broken_files(self):
        def broken(change):
            w = copy.deepcopy(self.words)
            change(w)
            return ojw.check(w, len(self.raw))

        self.assertTrue(broken(lambda w: w.update(credit="Data from O*NET.")))
        self.assertTrue(broken(lambda w: w["jobs"][0].update(skills=[999])))
        self.assertTrue(broken(lambda w: w["jobs"][0].update(tasks=["t"] * 6)))
        self.assertTrue(broken(lambda w: w["jobs"][0].update(skills=[], tasks=[])))
        self.assertTrue(broken(lambda w: w["jobs"].append(dict(w["jobs"][0]))))
        self.assertTrue(broken(lambda w: w["jobs"][0].update(title=" ")))
        self.assertTrue(ojw.check(self.words, ojw.MAX_BYTES + 1))


if __name__ == "__main__":
    unittest.main()
