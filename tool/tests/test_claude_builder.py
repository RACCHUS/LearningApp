"""Tests for tool/claude_builder.py (no network, no secrets)."""
from __future__ import annotations

import copy
import http.server
import json
import re
import sys
import tempfile
import threading
import unittest
from pathlib import Path

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import claude_builder as cb  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def practice_output(**changes):
    out = {
        "prompt": "A jacket costs $80$ dollars and is 25% off. What is the sale price?",
        "options": ["$60$", "$55$", "$20$", "$100$"],
        "correct_index": 0,
        "explanation": "25% of 80 is 20, so the price is 60.",
        "misconceptions": ["subtracted 25 dollars", "gave the discount", "added the discount"],
        "difficulty": "foundational",
        "cognitive_level": "application",
        "support": ["F1", "F2"],
        "verify": {"expression": "80 - Rational(25,100)*80", "options": ["60", "55", "20", "100"]},
    }
    out.update(changes)
    return out


FACTS = ["F1. A percent is a number out of 100.", "F2. A discounted price is the price times (1 - p/100)."]
ITEM_INPUTS = {"course": "C", "objective": "O", "concept": "K", "level": "foundational", "facts": FACTS}


def succeeded(custom_id, output, model="claude-sonnet-5-5", stop="end_turn"):
    return {
        "custom_id": custom_id,
        "result": {
            "type": "succeeded",
            "message": {"model": model, "stop_reason": stop,
                        "content": [{"type": "text", "text": json.dumps(output)}]},
        },
    }


class PackTest(unittest.TestCase):
    def test_repository_packs_are_valid(self):
        self.assertEqual(cb.check_packs(), 0)

    def test_pack_errors(self):
        good = cb.find_pack("practice_mcq")
        self.assertEqual(cb.validate_pack(good, "practice_mcq"), [])
        cases = [
            ({"extra": 1}, "unknown field"),
            ({"model": "claude-fable-5-2"}, "model must be"),
            ({"thinking": "off"}, "only for Haiku"),
            ({"max_tokens": 32001}, "max_tokens"),
            ({"inputs": good["inputs"] + ["unused"]}, "not used in task"),
            ({"checks": [{"made_up": True}]}, "unknown check"),
        ]
        for change, expected in cases:
            pack = copy.deepcopy(good)
            pack.update(change)
            errors = cb.validate_pack(pack, "practice_mcq")
            self.assertTrue(any(expected in e for e in errors), (change, errors))
        pack = copy.deepcopy(good)
        del pack["output_schema"]["additionalProperties"]
        self.assertTrue(any("additionalProperties" in e for e in cb.validate_pack(pack)))
        pack = copy.deepcopy(good)
        pack["output_schema"]["properties"]["prompt"]["maxLength"] = 10
        self.assertTrue(any("maxLength" in e for e in cb.validate_pack(pack)))
        self.assertTrue(any("must match the file name" in e for e in cb.validate_pack(good, "other")))


class RenderTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.build = Path(self.tmp.name) / "build"
        self.build.mkdir()
        self.pack = cb.find_pack("practice_mcq")
        self.items = [{"id": "one", "inputs": ITEM_INPUTS}, {"id": "two", "inputs": {**ITEM_INPUTS, "concept": "Z"}}]

    def tearDown(self):
        self.tmp.cleanup()

    def test_params_use_structured_output_caching_and_no_banned_fields(self):
        params = cb.render_params(self.pack, ITEM_INPUTS)
        self.assertEqual(set(params), {"model", "max_tokens", "system", "messages", "thinking", "output_config"})
        self.assertEqual(params["output_config"]["format"]["type"], "json_schema")
        self.assertEqual(params["output_config"]["effort"], "low")
        self.assertEqual(params["system"][0]["cache_control"], {"type": "ephemeral", "ttl": "1h"})
        self.assertIn("<examples>", params["system"][0]["text"])
        self.assertGreater(len(params["system"][0]["text"]), 2000, "long enough to be cached (512 tokens)")
        content = params["messages"][0]["content"]
        self.assertIn("F2. A discounted price", content)
        self.assertLess(content.index("<facts>"), content.index("Write one practice question"),
                        "long material goes above the task")
        smoke = cb.render_params(cb.find_pack("smoke"), {"topic": "t"})
        self.assertEqual(smoke["thinking"], {"type": "disabled"})

    def test_generate_once(self):
        first = cb.render(self.build, self.pack, self.items, "eval one")
        self.assertIsNotNone(first)
        data = json.loads(first.read_text(encoding="utf-8"))
        self.assertEqual([r["custom_id"] for r in data["requests"]], ["practice_mcq-v1-one", "practice_mcq-v1-two"])
        self.assertIsNone(cb.render(self.build, self.pack, self.items, "eval one"), "waiting items are not sent twice")
        again = cb.render(self.build, self.pack, self.items, "eval one", include_pending=True)
        self.assertIsNotNone(again)
        ledger = cb.load_ledger(self.build)
        ledger["items"]["practice_mcq:one"]["status"] = "accepted"
        ledger["items"]["practice_mcq:two"]["status"] = "failed"
        cb.save_ledger(self.build, ledger)
        third = cb.render(self.build, self.pack, self.items, "eval one")
        self.assertEqual([r["custom_id"] for r in json.loads(third.read_text(encoding="utf-8"))["requests"]],
                         ["practice_mcq-v1-two"], "only what failed is generated again")
        # A new pack version regenerates even accepted items.
        newer = copy.deepcopy(self.pack)
        newer["version"] = 2
        self.assertNotEqual(cb.fingerprint(newer, ITEM_INPUTS), cb.fingerprint(self.pack, ITEM_INPUTS))
        fourth = cb.render(self.build, newer, self.items[:1], "eval one")
        self.assertEqual(json.loads(fourth.read_text(encoding="utf-8"))["requests"][0]["custom_id"], "practice_mcq-v2-one")

    def test_custom_ids_fit_the_batch_rules(self):
        cid = cb.custom_id(self.pack, "x" * 100 + " with spaces/and:colons")
        self.assertRegex(cid, r"^[A-Za-z0-9_-]{1,64}$")
        self.assertNotEqual(cid, cb.custom_id(self.pack, "x" * 100 + " other"))

    def test_estimate_matches_the_database_formula(self):
        # supabase/tests/claude_builder_test.sql: Sonnet 5.5, 20,000 prompt and
        # 40,000 output tokens reserve 240,000 micro-dollars.
        self.assertEqual(cb.reserve_micros_for_plan({"claude-sonnet-5-5": (20000, 40000)}), 240000)

    def test_bad_label_is_refused(self):
        with self.assertRaises(SystemExit):
            cb.render(self.build, self.pack, self.items, "bad label!")


class ImportTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.build = Path(self.tmp.name) / "build"
        self.build.mkdir()
        self.pack = cb.find_pack("practice_mcq")
        items = [{"id": name, "inputs": ITEM_INPUTS} for name in ("good", "bad-key", "bad-shape", "lost", "cut")]
        cb.render(self.build, self.pack, items, "import test")

    def tearDown(self):
        self.tmp.cleanup()

    def test_results_are_checked_and_recorded_with_provenance(self):
        lines = [
            succeeded("practice_mcq-v1-good", practice_output()),
            succeeded("practice_mcq-v1-bad-key", practice_output(correct_index=2)),
            succeeded("practice_mcq-v1-bad-shape", {"prompt": "only this"}),
            {"custom_id": "practice_mcq-v1-lost", "result": {"type": "expired"}},
            succeeded("practice_mcq-v1-cut", practice_output(), stop="max_tokens"),
            succeeded("someone-else", practice_output()),
        ]
        results = Path(self.tmp.name) / "results.jsonl"
        results.write_text("\n".join(json.dumps(line) for line in lines), encoding="utf-8")
        summary = Path(self.tmp.name) / "summary.json"
        summary.write_text(json.dumps({"batch": "b-1", "cost_micros": 5000, "succeeded": 4, "not_billed": 1}),
                           encoding="utf-8")
        counts = cb.import_results(self.build, results, summary)
        self.assertEqual(counts, {"accepted": 1, "failed": 3, "retry": 1, "unknown": 1})
        ledger = cb.load_ledger(self.build)
        self.assertEqual(ledger["items"]["practice_mcq:good"]["status"], "accepted")
        self.assertIn("SymPy: the keyed option does not equal the answer",
                      ledger["items"]["practice_mcq:bad-key"]["problems"])
        self.assertEqual(ledger["items"]["practice_mcq:lost"]["status"], "retry")
        self.assertIn("stopped early: max_tokens", ledger["items"]["practice_mcq:cut"]["problems"])
        self.assertEqual(ledger["batches"][0]["cost_micros"], 5000)
        saved = json.loads((self.build / "outputs" / "practice_mcq" / "good.json").read_text(encoding="utf-8"))
        self.assertEqual(saved["provenance"]["model"], "claude-sonnet-5-5")
        self.assertEqual(saved["provenance"]["pack_version"], 1)
        self.assertEqual(saved["provenance"]["review_status"], "pending")

        # Blind answers and the score.
        blind = cb.blind_items(self.build)
        self.assertEqual([b["id"] for b in blind], ["good"])
        self.assertIn("0. $60$", blind[0]["inputs"]["options"])
        cb.render(self.build, cb.find_pack("blind_answer"), blind, "blind test")
        blind_results = Path(self.tmp.name) / "blind.jsonl"
        blind_results.write_text(json.dumps(succeeded(
            "blind_answer-v1-good", {"answer_index": 0, "reason": "80 - 20"}, model="claude-haiku-5-5")),
            encoding="utf-8")
        cb.import_results(self.build, blind_results, None)
        scores = cb.score(self.build)
        self.assertEqual(scores["by_kind"]["all"]["accepted"], 1)
        self.assertEqual(scores["by_kind"]["all"]["blind_agree"], 1)
        self.assertEqual(scores["cost_per_accepted_micros"], 5000)


class CheckTest(unittest.TestCase):
    def setUp(self):
        self.pack = cb.find_pack("practice_mcq")

    def problems(self, **changes):
        return cb.run_checks(self.pack, practice_output(**changes), ITEM_INPUTS)

    def test_good_item_passes(self):
        self.assertEqual(self.problems(), [])
        self.assertEqual(cb.schema_problems(practice_output(), self.pack["output_schema"]), [])
        self.assertEqual(self.problems(verify=None), [], "non-math items skip SymPy")

    def test_each_check(self):
        self.assertIn("needs exactly 4 options", self.problems(options=["a", "b", "c"], verify=None))
        self.assertIn("two options are the same", self.problems(options=["a", "A ", "c", "d"], verify=None))
        self.assertIn("needs 3 misconceptions, one per wrong option", self.problems(misconceptions=["x"]))
        self.assertTrue(any("not given" in p for p in self.problems(support=["F9"])))
        self.assertIn("names no supporting fact", self.problems(support=[]))
        self.assertIn("uses 'all of the above'", self.problems(explanation="Pick all of the above."))
        self.assertTrue(any("are equal" in p for p in self.problems(
            options=["$60$", "$\\frac{120}{2}$", "$20$", "$100$"],
            verify={"expression": "60", "options": ["60", "Rational(120,2)", "20", "100"]})))

    def test_repair_drops_only_the_keyed_slot(self):
        for slot in ["", "This is the correct option.", "Not a mistake; this is the correct answer"]:
            out = practice_output(misconceptions=[slot, "a", "b", "c"])
            self.assertEqual(len(cb.repair_output(self.pack, out)), 1)
            self.assertEqual(out["misconceptions"], ["a", "b", "c"])
            self.assertEqual(cb.run_checks(self.pack, out, ITEM_INPUTS), [])
        # A real note in the keyed slot, the wrong length or a good item: left alone.
        for notes in [["x", "a", "b", "c"], ["", "a"], ["a", "b", "c"]]:
            out = practice_output(misconceptions=list(notes))
            self.assertEqual(cb.repair_output(self.pack, out), [])
            self.assertEqual(out["misconceptions"], notes)
        out = practice_output(correct_index=2, misconceptions=["a", "b", "", "c"])
        cb.repair_output(self.pack, out)
        self.assertEqual(out["misconceptions"], ["a", "b", "c"])

    def test_sympy_refuses_code(self):
        for text in ["__import__('os').system('x')", "open('f')", "x + 1", "lambda: 1", "1; 2"]:
            with self.assertRaises(ValueError, msg=text):
                cb._sympy_value(text)
        self.assertEqual(str(cb._sympy_value("Rational(1,4) + sqrt(4)")), "9/4")

    def test_schema_problems(self):
        schema = self.pack["output_schema"]
        self.assertTrue(cb.schema_problems({**practice_output(), "extra": 1}, schema))
        self.assertTrue(cb.schema_problems(practice_output(correct_index=7), schema))
        self.assertTrue(cb.schema_problems(practice_output(verify={"expression": 1, "options": []}), schema))


class BlueprintCheckTest(unittest.TestCase):
    INPUTS = {"exam": "E", "domain": "Geometry", "weight": "10%",
              "facts": ["F1. Triangles", "F2. Circles", "F3. Applications", "C1. Calculator allowed"]}

    def output(self, **changes):
        out = {"domain": "Geometry", "description": "d", "notes": "", "objectives": [
            {"title": "Find triangle areas", "description": "d", "importance": "core", "support": ["F1", "C1"]},
            {"title": "Find circle areas", "description": "d", "importance": "core", "support": ["F2"]},
            {"title": "Solve shape word problems", "description": "d", "importance": "recommended",
             "support": ["F3", "F1"]},
        ]}
        out.update(changes)
        return out

    def problems(self, out):
        pack = cb.find_pack("clep_blueprint")
        self.assertEqual(cb.schema_problems(out, pack["output_schema"]), [])
        return cb.run_checks(pack, out, self.INPUTS)

    def test_good_blueprint_passes(self):
        self.assertEqual(self.problems(self.output()), [])

    def test_each_check(self):
        self.assertIn("domain is not the domain that was given", self.problems(self.output(domain="Shapes")))
        objectives = self.output()["objectives"]
        self.assertIn("objectives: 2, expected 3 to 10", self.problems(self.output(objectives=objectives[:2])))
        missing = [dict(o) for o in objectives]
        missing[1]["support"] = ["F1"]
        self.assertIn("outline lines no objective covers: ['F2']", self.problems(self.output(objectives=missing)))
        unknown = [dict(o) for o in objectives]
        unknown[0]["support"] = ["F9"]
        self.assertTrue(any("not given: ['F9']" in p for p in self.problems(self.output(objectives=unknown))))
        empty = [dict(o) for o in objectives]
        empty[2]["support"] = []
        self.assertIn("objectives[2] names no outline line", self.problems(self.output(objectives=empty)))
        twice = [dict(o) for o in objectives]
        twice[1]["title"] = " find TRIANGLE areas "
        self.assertIn("two objectives have the same title", self.problems(self.output(objectives=twice)))

    def test_college_math_inputs_follow_the_official_outline(self):
        items = cb.load_items(ROOT / "content/builds/clep-college-mathematics/inputs/clep_blueprint.yaml")
        self.assertEqual(len(items), 7)
        self.assertEqual(sum(int(i["inputs"]["weight"].rstrip("%")) for i in items), 100)
        for item in items:
            self.assertTrue(any(f.startswith("F1. ") for f in item["inputs"]["facts"]), item["id"])
            self.assertTrue(any(f.startswith("F") and "Applications" in f for f in item["inputs"]["facts"]))


class ConceptMapCheckTest(unittest.TestCase):
    INPUTS = {"course": "C", "prefix": "math-",
              "existing": ["# Algebra", "- alg-percent-basics: Percents - Parts of 100."],
              "blueprint": ["Domain 1.0 Money (100%): d", "Objective 1.1: Percent change (core). d",
                            "Objective 1.2: Interest (core). d"]}

    def output(self, **changes):
        out = {"notes": "", "new_concepts": [
            {"slug": "math-percent-change", "name": "Percent change", "short_definition": "s",
             "description": "d", "prerequisites": ["alg-percent-basics"]},
            {"slug": "math-simple-interest", "name": "Simple interest", "short_definition": "s",
             "description": "d", "prerequisites": ["math-percent-change"]},
        ], "objectives": [
            {"code": "1.1", "concepts": ["alg-percent-basics", "math-percent-change"]},
            {"code": "1.2", "concepts": ["math-simple-interest"]},
        ]}
        out.update(changes)
        return out

    def problems(self, out):
        pack = cb.find_pack("concept_map")
        self.assertEqual(cb.schema_problems(out, pack["output_schema"]), [])
        return cb.run_checks(pack, out, self.INPUTS)

    def test_good_map_passes(self):
        self.assertEqual(self.problems(self.output()), [])

    def test_each_problem(self):
        base = self.output()
        swapped = copy.deepcopy(base)
        swapped["objectives"].reverse()
        self.assertTrue(any("do not match the blueprint" in p for p in self.problems(swapped)))
        dropped = copy.deepcopy(base)
        dropped["objectives"].pop()
        self.assertTrue(any("missing ['1.2']" in p for p in self.problems(dropped)))
        unknown = copy.deepcopy(base)
        unknown["objectives"][1]["concepts"] = ["alg-made-up"]
        found = self.problems(unknown)
        self.assertTrue(any("unknown concepts ['alg-made-up']" in p for p in found))
        self.assertTrue(any("no objective uses: ['math-simple-interest']" in p for p in found))
        clash = copy.deepcopy(base)
        clash["new_concepts"][0]["slug"] = "alg-percent-basics"
        self.assertTrue(any("reuses an existing slug" in p for p in self.problems(clash)))
        prefix = copy.deepcopy(base)
        prefix["new_concepts"][1]["slug"] = "Interest_1"
        prefix["objectives"][1]["concepts"] = ["Interest_1"]
        self.assertTrue(any("does not start with 'math-'" in p for p in self.problems(prefix)))
        loop = copy.deepcopy(base)
        loop["new_concepts"][0]["prerequisites"] = ["math-simple-interest"]
        self.assertTrue(any("prerequisites loop" in p for p in self.problems(loop)))
        bad_prereq = copy.deepcopy(base)
        bad_prereq["new_concepts"][1]["prerequisites"] = ["math-nothing"]
        self.assertTrue(any("unknown or self prerequisites" in p for p in self.problems(bad_prereq)))
        empty = copy.deepcopy(base)
        empty["objectives"][0]["concepts"] = []
        self.assertTrue(any("0 concepts, expected 1 to 6" in p for p in self.problems(empty)))

    def test_inputs_match_the_approved_blueprint(self):
        build = ROOT / "content/builds/clep-college-mathematics"
        approved = yaml.safe_load((build / "blueprint.approved.yaml").read_text(encoding="utf-8"))
        self.assertEqual(approved["provenance"]["review_status"], "approved")
        self.assertAlmostEqual(sum(d["weight"] for d in approved["domains"]), 1.0)
        codes = [o["code"] for d in approved["domains"] for o in d["objectives"]]
        item = cb.load_items(build / "inputs/concept_map.yaml")[0]
        self.assertEqual(re.findall(r"^Objective (\d+\.\d+):", cb._input_text(item["inputs"]["blueprint"]), re.M),
                         codes)
        # Every approved objective still covers only official lines of its domain.
        stage1 = {i["id"]: i for i in cb.load_items(build / "inputs/clep_blueprint.yaml")}
        for domain in approved["domains"]:
            given = set(re.findall(r"\b[FC]\d+\b", cb._input_text(stage1[domain["id"]]["inputs"]["facts"])))
            wanted = {c for c in given if c.startswith("F")}
            covered = {c for o in domain["objectives"] for c in o["covers"]}
            self.assertLessEqual(covered, given, domain["id"])
            self.assertLessEqual(wanted, covered, domain["id"])


class ApprovedConceptMapTest(unittest.TestCase):
    def test_approved_map_still_passes_its_checks(self):
        build = ROOT / "content/builds/clep-college-mathematics"
        approved = yaml.safe_load((build / "concept_map.approved.yaml").read_text(encoding="utf-8"))
        self.assertEqual(approved["provenance"]["review_status"], "approved")
        item = cb.load_items(build / "inputs/concept_map.yaml")[0]
        out = {k: approved[k] for k in ("new_concepts", "objectives", "notes")}
        out["objectives"] = [{"code": o["code"], "concepts": o["concepts"]} for o in approved["objectives"]]
        self.assertEqual(cb.concept_map_problems(out, item["inputs"], {"min_per_objective": 1}), [])


class LessonCheckTest(unittest.TestCase):
    INPUTS = {"course": "C", "objective": "4.6 Interest", "notes": "none", "reference": "r",
              "concepts": ["- math-a: A - a. Includes: a.", "- math-b: B - b. Includes: b."]}

    def question(self, slug, **changes):
        q = {"concept_slug": slug, "prompt": "p", "options": ["$60$", "$55$", "$20$", "$100$"], "correct_index": 0,
             "explanation": "e", "misconceptions": ["x", "y", "z"],
             "verify": {"expression": "80 - 20", "options": ["60", "55", "20", "100"]}}
        q.update(changes)
        return q

    def lesson(self, **changes):
        out = {"title": "t", "description": "d", "emoji": "x", "cognitive_level": "application",
               "terms": [{"term": "a", "definition": "d", "concept_slug": "math-a"},
                         {"term": "b", "definition": "d", "concept_slug": "math-b"}],
               "sections": [{"kind": k, "title": k, "text": "| a | b |\n|---|---|\n| 1 | 2 |" if k == "comparison_table" else "text"}
                            for k in cb.LESSON_SECTION_KINDS],
               "questions": [self.question("math-a"), self.question("math-b", verify=None)]}
        out.update(changes)
        return out

    def problems(self, out):
        pack = cb.find_pack("clep_lesson")
        self.assertEqual(cb.schema_problems(out, pack["output_schema"]), [])
        return cb.run_checks(pack, out, self.INPUTS)

    def test_good_lesson_passes(self):
        self.assertEqual(self.problems(self.lesson()), [])

    def test_each_problem(self):
        good = self.lesson()
        self.assertTrue(any("missing sections: ['pitfalls']" in p for p in self.problems(
            self.lesson(sections=[x for x in good["sections"] if x["kind"] != "pitfalls"]))))
        flat = copy.deepcopy(good)
        next(x for x in flat["sections"] if x["kind"] == "comparison_table")["text"] = "no table here"
        self.assertIn("comparison_table has no Markdown table", self.problems(flat))
        self.assertTrue(any("concepts with no question: ['math-b']" in p for p in self.problems(
            self.lesson(questions=[self.question("math-a")]))))
        self.assertTrue(any("not given: ['math-z']" in p for p in self.problems(
            self.lesson(questions=[self.question("math-a"), self.question("math-b"), self.question("math-z")]))))
        self.assertTrue(any("questions[1]: SymPy: the keyed option" in p for p in self.problems(
            self.lesson(questions=[self.question("math-a"), self.question("math-b", correct_index=2)]))))
        self.assertTrue(any("option lengths differ" in p for p in self.problems(self.lesson(questions=[
            self.question("math-a", verify=None, options=["a", "bb", "cc", "a much longer option"]),
            self.question("math-b")]))))
        self.assertTrue(any("7 questions" in p for p in self.problems(
            self.lesson(questions=[self.question("math-a")] * 6 + [self.question("math-b")]))))

    def test_shown_numbers_are_what_is_checked(self):
        # The keyed option shows $3.00; verify's copy of another option was rounded
        # differently. The shown numbers decide.
        q = self.question("math-a", options=["$\\$3.00$", "$\\$0.30$", "$\\$30.00$", "$\\$83.00$"],
                          verify={"expression": "round(1000*(1+Rational(8,100)/12)**12-1080)", "options": ["3", "0", "30", "83"]})
        self.assertEqual(self.problems(self.lesson(questions=[q, self.question("math-b")])), [])
        wrong = dict(q, options=["$\\$4.00$", "$\\$0.30$", "$\\$30.00$", "$\\$83.00$"])
        self.assertTrue(any("keyed option does not equal" in p for p in self.problems(
            self.lesson(questions=[wrong, self.question("math-b")]))))
        self.assertEqual(cb._sympy_value("round(Rational(1061675,1000), 2)"), cb._sympy_value("Rational(106168,100)"))

    def test_money_and_math_as_the_app_reads_them(self):
        self.assertEqual(cb.prose_in_math("Spend over $50, get free shipping. Spend $60 and pay."), [])
        self.assertEqual(cb.prose_in_math("It costs $\\$80$ and $x^2 + \\text{the rest}$ and $$A = P e^{rt}$$"), [])
        self.assertEqual(cb.prose_in_math("Pay $5 now and the rest later$ ok"), ["5 now and the rest later"])
        broken = self.lesson()
        broken["sections"][0]["text"] = "Pay $5 now and the rest later$ ok"
        self.assertTrue(any("words would show as math" in p for p in self.problems(broken)))

    def test_rounded_keys_and_new_functions(self):
        rounded = self.question("math-a", options=["$8.24\\%$", "$8.00\\%$", "$2.00\\%$", "$8.30\\%$"],
                                verify={"expression": "((1+Rational(8,100)/4)**4-1)*100", "options": ["8.2432", "8", "2", "8.3"]})
        self.assertEqual(self.problems(self.lesson(questions=[rounded, self.question("math-b")])), [])
        wrong = dict(rounded, options=["$8.25\\%$", "$8.00\\%$", "$2.00\\%$", "$8.30\\%$"])
        self.assertTrue(any("keyed option does not equal" in p for p in self.problems(
            self.lesson(questions=[wrong, self.question("math-b")]))))
        twin = dict(rounded, options=["$8.24\\%$", "$8.2\\%$", "$2.00\\%$", "$8.30\\%$"])
        self.assertTrue(any("another option also rounds" in p for p in self.problems(
            self.lesson(questions=[twin, self.question("math-b")]))))
        # The pilot's real error: 90 degrees keyed where the answer is 45.
        sector = self.question("math-a", options=["$45^\\circ$", "$180^\\circ$", "$60^\\circ$", "$90^\\circ$"], correct_index=3,
                               verify={"expression": "360*Rational(8,64)", "options": ["45", "180", "60", "90"]})
        self.assertTrue(any("keyed option does not equal" in p for p in self.problems(
            self.lesson(questions=[sector, self.question("math-b")]))))
        self.assertEqual([cb._sympy_value(t) for t in ("abs(4-11)", "gcd(60,90)", "lcm(8,12)")], [7, 30, 24])
        with self.assertRaises(ValueError):
            cb._sympy_value("len(divisors(20))")

    def test_option_length_as_seen(self):
        def length_problems(options):
            q = self.question("math-a", options=options, verify=None)
            return [p for p in self.problems(self.lesson(questions=[q, self.question("math-b")])) if "lengths" in p]
        self.assertEqual(length_problems(["$x=3$", "$x=-3$", "$x=15$", "$x=\\frac{15}{7}$"]), [])
        self.assertEqual(length_problems(["Infinitely many", "One", "None", "Two"]), [])
        self.assertTrue(length_problems(["4,725", "4,752 plus 1 is 4,753", "3,820", "5,126"]))
        self.assertTrue(length_problems(["The mean is $0$", "All values are equal", "Half the values are negative",
                                         "There is only one tall bar and others are short"]))

    def test_what_the_learner_sees(self):
        def found(**changes):
            q = self.question("math-a", verify=None, **changes)
            return self.problems(self.lesson(questions=[q, self.question("math-b")]))
        # The batch's real faults: equal fractions shown as two options, a blank note, a cut-off option.
        self.assertTrue(any("options 0 and 1 show the same number" in p for p in found(
            options=["$\\frac{2}{15}$", "$\\frac{6}{45}$", "$\\frac{4}{10}$", "$\\frac{1}{3}$"])))
        self.assertTrue(any("show the same number" in p for p in found(options=["$t=8$", "$t=5$", "$8$", "$t=10$"])))
        self.assertTrue(any("misconception is blank" in p for p in found(misconceptions=["", "y", "z"])))
        self.assertTrue(any("ends with '...'" in p for p in found(options=["Roll a 2; roll a 5 or 6...", "b", "c", "d"])))
        self.assertEqual(found(options=["$9$", "$6$", "$7$", "$10$"]), [], "property questions need no SymPy")
        self.assertEqual([str(cb.option_number(t)) for t in ("$\\tfrac73$", "$-\\frac{4}{3}$", "$x = -2.5$", "11 ft")],
                         ["7/3", "-4/3", "-5/2", "None"])

    def test_tables_and_drafting(self):
        self.assertEqual(cb.table_pipe_problems("| $P(A|B)$ | x |"), ["P(A|B)"])
        self.assertEqual(cb.table_pipe_problems("| Jacket ($\\$10$ profit) | $25\\%$ |"), [])
        self.assertEqual(cb.table_pipe_problems("| $P(A\\mid B)$ | $\\lvert x\\rvert$ |"), [])
        self.assertEqual(cb.table_pipe_problems("Outside a table $|x|$ is fine."), [])
        self.assertTrue(cb.DRAFT_REMARK.search("C(10,2)=45... wait, the box"))
        self.assertTrue(cb.DRAFT_REMARK.search("Wait: 1/8 of 360 is 45"))
        self.assertFalse(cb.DRAFT_REMARK.search("The average wait time is 5 minutes."))

    def test_repair_per_question(self):
        out = self.lesson(questions=[self.question("math-a", misconceptions=["", "x", "y", "z"]), self.question("math-b")])
        self.assertEqual(cb.repair_output(cb.find_pack("clep_lesson"), out),
                         ["questions[0]: dropped the keyed option's misconception slot"])
        self.assertEqual(self.problems(out), [])

    def test_lesson_inputs_cover_every_objective_and_concept(self):
        build = ROOT / "content/builds/clep-college-mathematics"
        approved = yaml.safe_load((build / "concept_map.approved.yaml").read_text(encoding="utf-8"))
        items = cb.load_items(build / "inputs/clep_lesson.yaml")
        self.assertEqual([i["id"] for i in items], [f"obj-{o['code'].replace('.', '-')}" for o in approved["objectives"]])
        for item, objective in zip(items, approved["objectives"]):
            self.assertEqual(re.findall(r"^- ([a-z0-9-]+):", cb._input_text(item["inputs"]["concepts"]), re.M),
                             objective["concepts"])
            self.assertIn("OpenStax", item["inputs"]["reference"])
        pilot = cb.load_items(build / "inputs/clep_lesson_pilot.yaml")
        self.assertTrue(all(p in items for p in pilot))


class ItemSetTest(unittest.TestCase):
    """Stage 4 packs (clep_practice, clep_check, clep_exam): a set of questions per objective."""

    INPUTS = {"course": "C", "objective": "O", "lesson": "L", "count": "2",
              "concepts": "- k-one: One - first\n- k-two: Two - second",
              "avoid": "- What is $2+2$?"}

    @staticmethod
    def question(concept, prompt, key=0, explanation="Because 3 + 4 = 7."):
        return {"concept_slug": concept, "prompt": prompt, "options": ["$7$", "$12$", "$1$", "$34$"],
                "correct_index": key, "explanation": explanation,
                "misconceptions": ["multiplied", "subtracted", "wrote digits side by side"],
                "difficulty": "foundational", "cognitive_level": "application",
                "verify": {"expression": "3+4", "options": ["7", "12", "1", "34"]}}

    def problems(self, items, every_concept=True, **inputs):
        pack = {"checks": [{"item_set": {"every_concept": every_concept, "option_length_ratio": 3.0}}]}
        return cb.run_checks(pack, {"items": items}, {**self.INPUTS, **inputs})

    def test_sound_set_passes(self):
        items = [self.question("k-one", "What is $3+4$?"), self.question("k-two", "Add $3$ and $4$.")]
        self.assertEqual(self.problems(items), [])

    def test_count_concepts_repeats_and_keys(self):
        one = self.question("k-one", "What is $3+4$?")
        self.assertIn("1 questions, asked for 2", self.problems([one]))
        self.assertIn("concepts with no question: ['k-two']", self.problems([one, one]))
        self.assertNotIn("concepts with no question: ['k-two']", self.problems([one, one], every_concept=False))
        self.assertIn("items[1]: the same question as items[0]", self.problems([one, one]))
        seen = self.problems([one, self.question("k-two", "What is $2 + 2$?")])
        self.assertIn("items[1]: repeats a question the learner has already seen", seen)
        stray = self.problems([one, self.question("k-three", "Add $3$ and $4$.")])
        self.assertIn("questions name concepts that were not given: ['k-three']", stray)
        wrong = self.problems([one, self.question("k-two", "Add $3$ and $4$.", key=1)])
        self.assertIn("items[1]: SymPy: the keyed option does not equal the answer", wrong)
        placed = self.problems([one, self.question("k-two", "Add $3$ and $4$.",
                                                   explanation="The first option is the sum.")])
        self.assertTrue(any("names an option by its place" in p for p in placed))

    def test_rounded_answer_written_with_words(self):
        q = self.question("k-one", "How far does a wheel of radius 13 in. roll in one turn?")
        q.update(options=["About 81.7 inches", "About 40.8 inches", "About 530.9 inches", "About 163.4 inches"],
                 verify={"expression": "2*pi*13", "options": ["81.7", "40.8", "530.9", "163.4"]})
        self.assertEqual(cb.question_problems(q, self.INPUTS, {}), [])
        q["correct_index"] = 1
        self.assertIn("SymPy: the keyed option does not equal the answer", cb.question_problems(q, self.INPUTS, {}))
        # The verify value must be the number the option shows.
        q.update(correct_index=0, options=["About 82 inches", "About 41 inches", "About 531 inches", "About 163 inches"])
        self.assertIn("SymPy: the keyed option does not equal the answer", cb.question_problems(q, self.INPUTS, {}))

    def test_repair_drops_the_keys_note_in_a_set(self):
        pack = {"checks": [{"item_set": {}}]}
        q = self.question("k-one", "What is $3+4$?", key=1)
        q["misconceptions"] = ["added wrong", "correct", "subtracted", "joined digits"]
        out = {"items": [q]}
        self.assertEqual(cb.repair_output(pack, out), ["items[0]: dropped the keyed option's misconception slot"])
        self.assertEqual(q["misconceptions"], ["added wrong", "subtracted", "joined digits"])

    def test_markup_outside_math_and_leftover_working(self):
        self.assertTrue(any("'{,}' is outside math" in p for p in cb.text_problems([("p", "She earns $2{,}400 a month.")])))
        self.assertTrue(any("is outside math" in p for p in cb.text_problems([("o", "$$90")])))
        self.assertTrue(any("is outside math" in p for p in cb.text_problems([("p", "A \\$400 desk.")])))
        self.assertEqual(cb.text_problems([("p", "It costs $\\$2{,}400$, or $20 a day.")]), [])
        self.assertTrue(any("drafting remark" in p for p in cb.text_problems([("e", "So x=1.5, which is not listed, so recheck.")])))

    def test_sound_questions_of_a_failed_set(self):
        items = [self.question("k-one", "A?"), self.question("k-two", "B?"), self.question("k-one", "C?")]
        record = {"status": "failed", "output": {"items": items},
                  "problems": ["items[1]: SymPy: the keyed option does not equal the answer", "4 questions, asked for 3"]}
        self.assertEqual([n for n, _ in cb.sound_questions(record)], [0, 2])
        record["problems"].append("concepts with no question: ['k-three']")
        self.assertEqual(cb.sound_questions(record), [])
        self.assertEqual(len(cb.sound_questions({"status": "accepted", "output": {"items": items}})), 3)

    def test_blind_items_split_a_set_into_questions(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "outputs" / "clep_check"
            out.mkdir(parents=True)
            items = [self.question("k-one", "What is $3+4$?"), self.question("k-two", "Add $3$ and $4$.")]
            (out / "obj-1-1.json").write_text(json.dumps({"item": "obj-1-1", "status": "accepted",
                                                          "output": {"items": items}}), encoding="utf-8")
            blind = cb.blind_items(Path(tmp), "clep_check")
        self.assertEqual([b["id"] for b in blind], ["clep_check-obj-1-1-q0", "clep_check-obj-1-1-q1"])
        self.assertEqual(blind[1]["inputs"]["prompt"], "Add $3$ and $4$.")
        self.assertTrue(blind[0]["inputs"]["options"].startswith("0. $7$\n1. $12$"))

    def test_college_math_stage4_inputs_are_current(self):
        sys.path.insert(0, str(ROOT / "tool"))
        import course_builder  # noqa: PLC0415

        course = course_builder.Course("clep-college-mathematics")
        build = course.build
        ledger = cb.load_ledger(build)
        for pack, text in course_builder.render_inputs(course).items():
            lessons = cb.load_items(build / "inputs/clep_lesson.yaml")
            items = cb.load_items(build / "inputs" / f"{pack}.yaml")
            self.assertEqual([i["id"] for i in items], [i["id"] for i in lessons])
            if course_builder.sent(course, pack):
                # Frozen once sent: the file is what the ledger says was sent.
                for item in items:
                    self.assertEqual(ledger["items"][f"{pack}:{item['id']}"]["inputs"], item["inputs"], item["id"])
                continue
            self.assertEqual((build / "inputs" / f"{pack}.yaml").read_text(encoding="utf-8").replace("\r\n", "\n"),
                             text, f"{pack}: run python tool/course_builder.py inputs")
        practice = cb.load_items(build / "inputs/clep_practice.yaml")
        for item in practice:
            seen = len(re.findall(r"^- ", item["inputs"]["avoid"], re.M))
            self.assertEqual(int(item["inputs"]["count"]) + seen,
                             course.counts["graded_per_objective"] + course.counts["spare"])


class CorrectionsTest(unittest.TestCase):
    OUTPUT = {"sections": [{"title": "Recap", "text": "x is 41.15 km"}], "terms": [{"term": "EE key", "definition": "d"}],
              "questions": [{"options": ["a", "b"], "correct_index": 1, "verify": {"expression": "1", "options": []}}]}

    def test_apply_text_and_fields(self):
        out = copy.deepcopy(self.OUTPUT)
        notes, problems = cb.apply_corrections(out, [
            {"batch": "abc", "at": "sections[title=Recap].text", "find": "41.15", "replace": "42.16", "reason": "r1"},
            {"batch": "abc", "at": "questions[0].correct_index", "set": 0, "reason": "r2"},
            {"batch": "abc", "at": "questions[0].verify.expression", "set": "2", "reason": "r3"},
            {"batch": "abc", "at": "terms[term=EE key].term", "set": "x10^n key", "reason": "r4"},
        ], "abc-123")
        self.assertEqual(problems, [])
        self.assertEqual(len(notes), 4)
        self.assertEqual(out["sections"][0]["text"], "x is 42.16 km")
        self.assertEqual((out["questions"][0]["correct_index"], out["questions"][0]["verify"]["expression"]), (0, "2"))
        self.assertEqual(out["terms"][0]["term"], "x10^n key")

    def test_stale_or_other_batch(self):
        out = copy.deepcopy(self.OUTPUT)
        notes, problems = cb.apply_corrections(out, [{"batch": "zzz", "at": "questions[0].correct_index", "set": 0}], "abc")
        self.assertTrue(notes[0].startswith("skipped"))
        self.assertEqual(out["questions"][0]["correct_index"], 1, "a regenerated item keeps its own text")
        _, problems = cb.apply_corrections(out, [{"batch": "abc", "at": "sections[0].text", "find": "nowhere", "replace": "x"}], "abc")
        self.assertTrue(problems and "no longer applies" in problems[0])

    def test_college_math_corrections_reproduce_the_saved_lessons(self):
        build = ROOT / "content/builds/clep-college-mathematics"
        corrections = cb.load_corrections(build, "clep_lesson")
        self.assertTrue(corrections)
        for item, entries in corrections.items():
            record = json.loads((build / "outputs/clep_lesson" / f"{item}.json").read_text(encoding="utf-8"))
            self.assertEqual(record["status"], "accepted", item)
            fixed = copy.deepcopy(record["raw_output"])
            cb.repair_output(cb.find_pack("clep_lesson"), fixed)
            notes, problems = cb.apply_corrections(fixed, entries, record["provenance"]["batch"])
            self.assertEqual(problems, [], item)
            self.assertEqual(fixed, record["output"], item)


class _Handler(http.server.BaseHTTPRequestHandler):
    seen: list = []

    def do_POST(self):  # noqa: N802 - http.server API
        body = json.loads(self.rfile.read(int(self.headers["content-length"])))
        _Handler.seen.append({"path": self.path, "apikey": self.headers.get("apikey"),
                              "auth": self.headers.get("Authorization"), "body": body})
        if body["action"] == "results":
            reply = {"batch": body["batch"], "cost_micros": 10, "succeeded": 1, "not_billed": 0,
                     "results": [{"custom_id": "a", "result": {"type": "succeeded"}}]}
            status = 200
        else:
            reply, status = {"code": "off"}, 503
        data = json.dumps(reply).encode("utf-8")
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


class CallTest(unittest.TestCase):
    def test_call_sends_the_key_both_ways_and_saves_results(self):
        server = http.server.HTTPServer(("127.0.0.1", 0), _Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        url = f"http://127.0.0.1:{server.server_port}"
        try:
            status, reply = cb.call_function("submit", {"label": "x", "requests": []}, url, "sb_secret_test")
            self.assertEqual((status, reply["code"]), (503, "off"))
            seen = _Handler.seen[-1]
            self.assertEqual(seen["path"], "/functions/v1/claude-builder")
            self.assertEqual(seen["apikey"], "sb_secret_test")
            self.assertEqual(seen["auth"], "Bearer sb_secret_test")
            with tempfile.TemporaryDirectory() as tmp:
                import os
                from unittest import mock

                env = {"SUPABASE_URL": url, "SUPABASE_SERVICE_ROLE_KEY": "sb_secret_test"}
                with mock.patch.dict(os.environ, env):
                    code = cb.main(["call", "results", "--batch", "b", "--out", tmp])
                self.assertEqual(code, 0)
                lines = (Path(tmp) / "results.jsonl").read_text(encoding="utf-8").splitlines()
                self.assertEqual(json.loads(lines[0])["custom_id"], "a")
                self.assertNotIn("results", json.loads((Path(tmp) / "summary.json").read_text(encoding="utf-8")))
        finally:
            server.shutdown()
            server.server_close()


class WorkflowTest(unittest.TestCase):
    def test_workflow_is_manual_gated_and_read_only(self):
        wf = yaml.safe_load((ROOT / ".github/workflows/claude-builder.yml").read_text(encoding="utf-8"))
        triggers = wf.get("on", wf.get(True))
        self.assertEqual(set(triggers), {"workflow_dispatch"})
        self.assertEqual(wf["permissions"], {"contents": "read"})
        job = wf["jobs"]["builder"]
        self.assertEqual(job["environment"], "supabase-production-deployment")
        self.assertIn("refs/heads/main", job["if"])
        text = json.dumps(job)
        self.assertNotIn("ANTHROPIC", text, "the workflow never holds the Anthropic key")


class RepositoryBuildsTest(unittest.TestCase):
    def test_committed_request_files_match_their_packs(self):
        for request in sorted((ROOT / "content" / "builds").glob("*/requests/*.json")):
            data = json.loads(request.read_text(encoding="utf-8"))
            self.assertRegex(data["label"], cb.LABEL.pattern)
            self.assertLessEqual(len(data["requests"]), cb.MAX_REQUESTS)
            ids = [r["custom_id"] for r in data["requests"]]
            self.assertEqual(len(ids), len(set(ids)), request)
            for r in data["requests"]:
                self.assertRegex(r["custom_id"], r"^[A-Za-z0-9_-]{1,64}$")
                p = r["params"]
                self.assertIn(p["model"], cb.MODELS)
                self.assertLessEqual(set(p), {"model", "max_tokens", "messages", "system", "thinking",
                                              "output_config", "stop_sequences", "cache_control", "metadata"})
            ledger = cb.load_ledger(request.parent.parent)
            file_pack, file_version = re.fullmatch(r"(.+)-v(\d+)-\d+\.json", request.name).groups()
            for r in data["requests"]:
                entry = next((e for e in ledger["items"].values() if e["custom_id"] == r["custom_id"]), None)
                if entry is None:
                    # Sent again with a newer pack version: the ledger keeps only the newer request.
                    newer = [e for e in ledger["items"].values() if e["pack"] == file_pack
                             and e["pack_version"] > int(file_version)
                             and r["custom_id"] == cb.custom_id({"id": file_pack, "version": int(file_version)}, e["item"])]
                    self.assertEqual(len(newer), 1, f"{request.name}: {r['custom_id']} is not in the ledger")
                    continue
                pack = cb.find_pack(entry["pack"])
                if pack["version"] == entry["pack_version"]:
                    self.assertEqual(cb.render_params(pack, entry["inputs"]), r["params"],
                                     f"{request.name}: {r['custom_id']} no longer matches its pack")

    def test_eval_set_shape(self):
        items = cb.load_items(ROOT / "content" / "evals" / "claude_builder_v1.yaml")
        self.assertEqual(len(items), 20)
        kinds = {}
        for item in items:
            kinds[item["kind"]] = kinds.get(item["kind"], 0) + 1
            for name in cb.find_pack("practice_mcq")["inputs"]:
                self.assertIn(name, item["inputs"], item["id"])
        self.assertEqual(kinds, {"math": 5, "conceptual": 5, "software": 5, "career": 5})


if __name__ == "__main__":
    unittest.main()
