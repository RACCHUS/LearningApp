"""Tests for tool/verify_figure_it_out.py (figure-it-out plan §3.8, FIO-1)."""
from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify_figure_it_out as vfo  # noqa: E402

AREAS = ["Realistic", "Investigative", "Artistic", "Social", "Enterprising", "Conventional"]
CTX = vfo.Context(
    clusters={"health-medicine", "skilled-trades"},
    job_groups={"29", "47"},
    interest_areas=AREAS,
    routes={"/literacy/who", "/library"},
)


def tile(tid):
    return {"id": tid, "label": tid, "spoken": tid, "picture": "🔧",
            "interests": ["Realistic"], "fields": ["skilled-trades"], "job_groups": ["47"]}


def answer(aid, nxt, **extra):
    return {"id": aid, "label": aid, "spoken": aid, "picture": "•", "next": nxt, **extra}


def good_map():
    return {
        "schema_version": 1,
        "start": "step1",
        "max_taps": 4,
        "interest_areas": AREAS,
        "tiles": [tile(f"t{i}") for i in range(8)],
        "templates": {
            "level": {"kind": "pick_one", "text": "Where?", "spoken": "Where?",
                      "answers": [{"id": "new", "label": "New", "spoken": "New", "picture": "🌱"}]},
            "have": {"kind": "pick_many", "text": "Have?", "spoken": "Have?",
                     "answers": [{"id": "ged", "label": "GED", "spoken": "GED", "picture": "📜"}]},
        },
        "ends": {
            "plan_card": {"label": "Plan", "audience": "adult", "outside_links": True, "pay": "adults_only"},
            "plan_card_child": {"label": "Plan", "audience": "child", "outside_links": False, "pay": "never"},
            "pictures_path": {"label": "Read", "audience": "any", "outside_links": False, "pay": "never",
                              "route": "/literacy/who"},
        },
        "questions": {
            "step1": {"kind": "pick_one", "text": "Which?", "spoken": "Which?", "answers": [
                answer("no_idea", "enjoy"),
                answer("child", "kid_level", child=True),
                answer("read", "end:pictures_path"),
            ]},
            "enjoy": {"kind": "pick_tiles", "max": 3, "text": "Enjoy?", "spoken": "Enjoy?",
                      "next": "level", "skip": "level"},
            "level": {"use": "level", "next": "have", "skip": "have"},
            "have": {"use": "have", "next": "end:plan_card", "skip": "end:plan_card"},
            "kid_level": {"use": "level", "child": True, "next": "end:plan_card_child",
                          "skip": "end:plan_card_child", "so_far": "end:plan_card_child"},
        },
    }


class CheckTests(unittest.TestCase):
    def problems(self, m):
        return vfo.check(m, CTX)

    def test_good_map_passes(self):
        self.assertEqual(self.problems(good_map()), [])

    def test_too_many_taps(self):
        m = good_map()
        m["max_taps"] = 3
        self.assertIn("the longest path has 4 questions; the limit is 3", self.problems(m))

    def test_dead_ends(self):
        m = good_map()
        m["questions"]["enjoy"]["next"] = "nowhere"
        m["questions"]["step1"]["answers"][0]["next"] = ""
        problems = self.problems(m)
        self.assertIn("enjoy: leads to nowhere, which doesn't exist", problems)
        self.assertIn("step1/no_idea: leads nowhere", problems)

    def test_every_question_after_the_first_can_be_skipped(self):
        m = good_map()
        del m["questions"]["enjoy"]["skip"]
        self.assertIn("enjoy: needs a skip (every question after the first can be skipped)", self.problems(m))

    def test_spoken_labels_and_pictures(self):
        m = good_map()
        m["questions"]["step1"]["answers"][0]["spoken"] = " "
        m["questions"]["step1"]["answers"][0]["picture"] = ""
        m["questions"]["enjoy"]["spoken"] = ""
        problems = self.problems(m)
        self.assertIn("step1/no_idea: no spoken", problems)
        self.assertIn("step1/no_idea: no picture", problems)
        self.assertIn("enjoy: no spoken", problems)

    def test_names_must_exist(self):
        m = good_map()
        m["tiles"][0]["fields"] = ["cooking-school"]
        m["tiles"][1]["job_groups"] = ["99"]
        m["tiles"][2]["interests"] = ["Sporty"]
        m["ends"]["pictures_path"]["route"] = "/reading"
        problems = self.problems(m)
        self.assertIn("tile t0: unknown field cooking-school", problems)
        self.assertIn("tile t1: no jobs in group 99", problems)
        self.assertIn(f"tile t2: one or two interest areas from {AREAS}", problems)
        self.assertIn("end pictures_path: route /reading is not an app route", problems)

    def test_ticked_answers_follow_the_question(self):
        m = good_map()
        m["templates"]["have"]["answers"][0]["next"] = "end:plan_card"
        self.assertIn("template have: answer ged must not say where it leads", self.problems(m))

    def test_purpose_questions_are_pick_one(self):
        m = good_map()
        m["questions"]["enjoy"]["purpose"] = True
        self.assertIn("enjoy: only a pick_one question can be a purpose question", self.problems(m))

    def test_unknown_suggest(self):
        m = good_map()
        m["questions"]["enjoy"].update(kind="suggestions", suggest="pets")
        del m["questions"]["enjoy"]["max"]
        self.assertTrue(any(p.startswith("enjoy: suggest must be one of") for p in self.problems(m)))

    def test_unreachable_question(self):
        m = good_map()
        m["questions"]["orphan"] = {"kind": "pick_tiles", "max": 1, "text": "x", "spoken": "x",
                                    "next": "end:plan_card", "skip": "end:plan_card"}
        self.assertIn("orphan: can't be reached from step1", self.problems(m))

    def test_loops(self):
        m = good_map()
        m["questions"]["have"]["next"] = "enjoy"
        self.assertEqual(self.problems(m), ["the questions loop back on themselves at enjoy"])

    def test_the_book_answer_is_required(self):
        m = good_map()
        m["questions"]["step1"]["answers"].pop()
        self.assertIn("step1: needs the book answer that opens the reading path", self.problems(m))

    def test_child_path_cannot_reach_outside_links_or_pay(self):
        m = good_map()
        m["questions"]["kid_level"]["next"] = "end:plan_card"
        self.assertIn("the child path reaches plan_card, which is not for children", self.problems(m))

    def test_child_path_cannot_reach_adult_questions(self):
        m = good_map()
        m["questions"]["step1"]["answers"][1]["next"] = "enjoy"
        problems = self.problems(m)
        self.assertIn("the child path reaches enjoy, which is not marked for children", problems)

    def test_child_questions_must_say_where_so_far_leads(self):
        m = good_map()
        del m["questions"]["kid_level"]["so_far"]
        problems = self.problems(m)
        self.assertIn("kid_level: a child question must say where 'so far' leads", problems)
        self.assertIn("the child path reaches plan_card, which is not for children", problems)

    def test_teen_answers_may_leave_the_child_path(self):
        m = good_map()
        m["questions"]["kid_level"] = {
            "kind": "pick_one", "text": "Age?", "spoken": "Age?", "child": True,
            "skip": "end:plan_card_child", "so_far": "end:plan_card_child",
            "answers": [answer("small", "end:plan_card_child", child=True),
                        answer("teen", "enjoy", teen=True)],
        }
        m["max_taps"] = 5  # step1, kid_level, enjoy, level, have
        self.assertEqual(self.problems(m), [])


class ShippedMapTests(unittest.TestCase):
    def setUp(self):
        self.map = json.loads(vfo.MAP.read_text(encoding="utf-8"))
        self.ctx = vfo.Context.from_repo()

    def test_shipped_map_passes(self):
        self.assertEqual(vfo.check(self.map, self.ctx), [])

    def test_reads_every_catalog_cluster_from_the_migrations(self):
        self.assertIn("cluster_life_milestones", self.ctx.clusters)
        self.assertGreaterEqual(len(self.ctx.clusters), 13)

    def test_every_step_one_card_from_the_plan(self):
        ids = [a["id"] for a in self.map["questions"]["step1"]["answers"]]
        self.assertEqual(ids, ["no_idea", "know_area", "know_job", "know_credential",
                               "in_program", "one_thing", "for_someone", "read_write"])

    def test_tiles_cover_every_interest_area(self):
        covered = {i for t in self.map["tiles"] for i in t["interests"]}
        self.assertEqual(covered, set(self.ctx.interest_areas))


if __name__ == "__main__":
    unittest.main()
