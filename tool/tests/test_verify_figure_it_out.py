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


def hand_off(**extra):
    return {"name": "Interest Profiler", "picture": "🧭", "audience": "adult",
            "url": "https://www.onetinterestprofiler.org/",
            "about": "Free, from the US Department of Labor. LearningApp doesn't run this site.",
            "steps": ["Answer the questions.", "Find your top two."],
            "bring_back": "Remember your top two.", "spoken": "The Interest Profiler.",
            "back": "areas", "checked_on": "2026-12-10", "checked_by": "ai",
            "checker_label": "AI assistant", "check_by": "2027-06-10", **extra}


def option(**kind):
    return {**kind, "label": "Go", "spoken": "Go", "picture": "•"}


def dives_map():
    """good_map with a deep dive at "enjoy" and a helper's one for children."""
    m = good_map()
    m["questions"]["kid_enjoy"] = {"kind": "pick_tiles", "max": 3, "child": True,
                                   "text": "Enjoy?", "spoken": "Enjoy?",
                                   "next": "kid_level", "skip": "kid_level",
                                   "so_far": "end:plan_card_child"}
    m["questions"]["step1"]["answers"][1]["next"] = "kid_enjoy"
    m["area_tiles"] = [{"id": a, "label": a, "detail": a, "spoken": a, "picture": "•"} for a in AREAS]
    m["deep_dives"] = {
        "suits_me": {"label": "Suits me", "spoken": "Suits me", "picture": "🧭",
                     "offered_at": ["enjoy"],
                     "options": [option(ours="interest_quiz"), option(hand_off="profiler"),
                                 option(in_app="schools")]},
        "child_likes": {"label": "Child", "spoken": "Child", "picture": "🧒", "helper": True,
                        "offered_at": ["kid_enjoy"], "options": [option(hand_off="k12")]},
    }
    m["hand_offs"] = {"profiler": hand_off(),
                      "k12": hand_off(audience="helper", back="tiles")}
    return m


class DeepDiveTests(unittest.TestCase):
    ctx = vfo.Context(clusters=CTX.clusters, job_groups=CTX.job_groups, interest_areas=AREAS,
                      routes=CTX.routes | {"/schools-programs"})

    def problems(self, m):
        return vfo.check(m, self.ctx)

    def test_good_deep_dives_pass(self):
        self.assertEqual(self.problems(dives_map()), [])

    def test_only_where_there_is_a_not_sure(self):
        m = dives_map()
        m["deep_dives"]["suits_me"]["offered_at"] = ["level", "missing"]
        problems = self.problems(m)
        self.assertIn("deep dive suits_me: level has no 'Not sure' (a level, have, state or date question)",
                      problems)
        self.assertIn("deep dive suits_me: offered at missing, which doesn't exist", problems)

    def test_child_path_offers_only_the_helpers_cards(self):
        m = dives_map()
        m["hand_offs"]["k12"]["audience"] = "adult"
        m["deep_dives"]["child_likes"]["options"].append(option(in_app="schools"))
        m["deep_dives"]["suits_me"]["offered_at"].append("kid_enjoy")
        problems = self.problems(m)
        self.assertIn("deep dive child_likes/k12: the child path only offers cards for the helper", problems)
        self.assertIn("deep dive child_likes/schools: the child path only offers cards for the helper", problems)
        self.assertIn("deep dive suits_me: at kid_enjoy it must be a helper's deep dive", problems)

    def test_names_only_what_the_app_has(self):
        m = dives_map()
        m["deep_dives"]["suits_me"]["options"] += [option(hand_off="nope"), option(in_app="paying"),
                                                   option(ours="mystery"), option()]
        problems = self.problems(m)
        self.assertIn("deep dive suits_me/nope: no hand-off card nope", problems)
        self.assertIn("deep dive suits_me/paying: /paying-for-school is not an app route", problems)
        self.assertIn("deep dive suits_me/mystery: unknown check of ours mystery", problems)
        self.assertIn("deep dive suits_me/?: an option is exactly one of hand_off, in_app or ours", problems)

    def test_a_card_says_what_it_is_what_to_do_and_what_to_bring_back(self):
        m = dives_map()
        m["hand_offs"]["profiler"].update(
            steps=["1", "2", "3", "4"], bring_back="", back="photo", url="http://x.org",
            about="Free.", checked_by="robot", check_by="2026-01-01")
        m["hand_offs"]["spare"] = hand_off()
        problems = self.problems(m)
        for p in ["hand-off profiler: one to three steps",
                  "hand-off profiler: no bring_back",
                  "hand-off profiler: back must be one of ['areas', 'goal', 'job', 'none', 'tiles']",
                  "hand-off profiler: url must start https://",
                  "hand-off profiler: 'about' must say LearningApp doesn't run this site",
                  "hand-off profiler: checked_by must be one of ['ai', 'person']",
                  "hand-off profiler: check_by must come after checked_on",
                  "hand-off spare: no deep dive offers it"]:
            self.assertIn(p, problems)

    def test_area_tiles_are_the_six_areas(self):
        m = dives_map()
        m["area_tiles"].pop()
        self.assertIn("area_tiles must be the six interest areas, in order", self.problems(m))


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

    def test_every_deep_dive_from_the_plan(self):
        self.assertEqual(set(self.map["deep_dives"]), {
            "suits_me", "work_values", "job_real", "where_study", "licence", "afford",
            "child_likes", "my_level"})
        self.assertEqual(self.map["hand_offs"]["interest_profiler"]["back"], "areas")

    def test_tiles_cover_every_interest_area(self):
        covered = {i for t in self.map["tiles"] for i in t["interests"]}
        self.assertEqual(covered, set(self.ctx.interest_areas))


if __name__ == "__main__":
    unittest.main()
