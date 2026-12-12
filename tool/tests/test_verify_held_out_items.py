import copy
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify_held_out_items as v  # noqa: E402

DRAFT = v.DRAFTS / "open_openstax_college_algebra_1e_ch1.yaml"
REAL = yaml.safe_load(DRAFT.read_text(encoding="utf-8"))
PRE = yaml.safe_load((v.DRAFTS / "open_openstax_prealgebra_1e_ch6.yaml").read_text(encoding="utf-8"))
XL = yaml.safe_load((v.DRAFTS / "excel_fundamentals.yaml").read_text(encoding="utf-8"))
WORD = yaml.safe_load((v.DRAFTS / "word_fundamentals.yaml").read_text(encoding="utf-8"))
PPT = yaml.safe_load((v.DRAFTS / "powerpoint_fundamentals.yaml").read_text(encoding="utf-8"))
SHEETS = yaml.safe_load((v.DRAFTS / "google_sheets_fundamentals.yaml").read_text(encoding="utf-8"))


def item(iid):
    return copy.deepcopy(next(i for i in REAL["items"] if i["id"] == iid))


class ItemMathTests(unittest.TestCase):
    def test_the_real_drafts_pass(self):
        self.assertEqual(v.main(), 0)

    def test_wrong_numeric_key_fails(self):
        it = item("ca1e-ho-1-1-a")
        it["scoring_spec"]["correct_value"] = 17
        self.assertTrue(any("keyed 17" in p for p in v.check_item(it)))

    def test_wrong_keyed_option_fails(self):
        it = item("ca1e-ho-1-5-a")
        it["scoring_spec"]["correct_index"] = 0
        self.assertTrue(any("is not equal" in p for p in v.check_item(it)))

    def test_option_norm_keeps_decimal_points(self):
        self.assertNotEqual(v._option_norm(r"$4.2\times10^{8}$"), v._option_norm(r"$42\times10^{8}$"))
        self.assertEqual(v._option_norm("It is a diameter."), v._option_norm("it is a diameter"))

    def test_conceptual_options_differ_by_math_symbols(self):
        it = {"id": "x-ho-2", "interaction_type": "single_choice",
              "response_spec": {"options": ["$x>2$", "$x<2$", "$x\\ge 2$", "$x\\le 2$"]},
              "scoring_spec": {"correct_index": 0},
              "verify": {"conceptual": True, "key_rationale": "Dividing by a positive keeps the sign."}}
        self.assertEqual(v.check_item(it), [])
        it["response_spec"]["options"][1] = "$x > 2$."
        self.assertTrue(any("two options are the same" in p for p in v.check_item(it)))

    def test_only_items_the_ingest_loads_count(self):
        ok = {"review_status": "approved", "rights_review_status": "approved"}
        items = [{"id": "a", "review": ok}, {"id": "b", "review": dict(ok, review_status="rejected")},
                 {"id": "c", "review": dict(ok, review_status="pending")}, {"id": "d"}]
        self.assertEqual([i["id"] for i in v.loaded_items({"items": items})], ["a"])
        mapped = {"1.1": ["x", "y"]}
        data = {"target_slug": "t", "objective_concepts": mapped, "items": [
            {"id": "a", "interaction_type": "single_choice", "objective": "1.1", "concepts": ["x"], "review": ok},
            {"id": "b", "interaction_type": "single_choice", "objective": "1.1", "concepts": ["y"],
             "review": dict(ok, review_status="rejected")}]}
        problems = v.check_concept_depth([data], known_gaps={}, known_concept_gaps={})
        self.assertTrue(any("concept y has no single-choice" in p for p in problems), problems)
        # A known gap is allowed while open, and fails once it is covered.
        problems = v.check_concept_depth([data], known_gaps={}, known_concept_gaps={("t", "y"): "fix"})
        self.assertFalse(any("concept y has no" in p or "KNOWN_CONCEPT_GAPS" in p for p in problems), problems)
        problems = v.check_concept_depth([data], known_gaps={}, known_concept_gaps={("t", "x"): "fix"})
        self.assertTrue(any("remove it from KNOWN_CONCEPT_GAPS" in p for p in problems), problems)

    def test_difficulty_and_level_use_the_database_words(self):
        self.assertEqual(v.app_vocab("foundational", "understanding"), ("beginner", "comprehension"))
        self.assertEqual(v.app_vocab("advanced", "analysis"), ("advanced", "analysis"))
        bad = v.check_vocab({"id": "x", "difficulty": "foundational", "cognitive_level": "understanding"})
        self.assertEqual(len(bad), 2)
        self.assertEqual(v.check_vocab({"id": "x", "difficulty": "beginner", "cognitive_level": "comprehension"}), [])

    def test_shingles_keep_each_expression_whole(self):
        lesson = r"Is the graph of $y=f(x+2)$ moved left or right by two?"
        check = r"Is the graph of $y=f(-x)$ moved left or right by two?"
        self.assertEqual(v.shingles(check) & v.shingles(lesson), set())
        self.assertTrue(v.shingles(lesson) & v.shingles(lesson.replace("today", "now")))

    def test_math_segments_skip_notation_without_numbers(self):
        self.assertEqual(v.math_segments(r"Solve $f(x)=g(x)$ using $a^2+b^2=c^2$."), [])
        self.assertEqual(v.math_segments(r"Solve $f(x)=2x+13$."), ["f(x)=2x+13"])

    def test_math_segments_count_amounts_and_fractions_as_read(self):
        self.assertEqual(v.math_segments("It costs $\\$3{,}000$ and $\\frac{1}{3}$ of it."), [])
        self.assertEqual(v.math_segments("Use $N=N_0e^{-kt}$."), ["N=N_0e^{-kt}"])
        self.assertEqual(v.math_segments("So $\\frac{3x+1}{x-2}=5$."), ["\\frac{3x+1}{x-2}=5"])

    def test_math_segments_skip_money_and_degree_marks(self):
        self.assertEqual(v.math_segments(r"An angle of $35^\circ$ and $f(x)=3x+12$ cost $\$12.50$."), ["f(x)=3x+12"])
        self.assertEqual(v.math_segments(r"It costs $5. What is its value after $t$ years?"), [])
        # Notation without a number ($\overline{AB}+\overline{CD}$) is not counted.
        self.assertEqual(v.math_segments(r"Write $3.2\times10^{-4}$ and $\overline{AB}+\overline{CD}$."),
                         ["3.2\\times10^{-4}"])

    def test_rounded_key(self):
        it = {"id": "x-ho-1", "interaction_type": "single_choice",
              "response_spec": {"options": ["About 81.7 inches", "About 40.8 inches", "About 163.4 inches", "About 81 inches"]},
              "scoring_spec": {"correct_index": 0},
              "verify": {"expression": "2*pi*13", "round_to": 1, "options": ["81.7", "40.8", "163.4", "81"]}}
        self.assertEqual(v.check_item(it), [])
        it["verify"]["round_to"] = 0  # 82: now no option is the key
        self.assertTrue(any("is not equal" in p for p in v.check_item(it)))
        del it["verify"]["round_to"]  # exact 26*pi is none of the options
        self.assertTrue(any("is not equal" in p for p in v.check_item(it)))

    def test_a_second_correct_option_fails(self):
        it = item("ca1e-ho-1-4-d")
        it["verify"]["options"][0] = "x**2 - 8*x + 16"
        self.assertTrue(any("also correct" in p for p in v.check_item(it)))

    def test_same_value_distractor_must_really_be_equal(self):
        it = item("ca1e-ho-1-3-c")
        it["verify"]["same_value_distractors"] = [1, 2, 3]
        self.assertTrue(any("listed as same-value" in p for p in v.check_item(it)))

    def test_unlisted_same_value_distractor_fails(self):
        it = item("ca1e-ho-1-3-c")
        it["verify"]["same_value_distractors"] = [1]
        self.assertTrue(any("distractor 3" in p for p in v.check_item(it)))

    def test_special_checks(self):
        self.assertEqual(v.keyed_value(item("ca1e-ho-1-4-a")), 6)
        self.assertEqual(v.keyed_value(item("ca1e-ho-1-4-e")), 6)
        self.assertEqual(v.keyed_value(item("ca1e-ho-1-5-f")), 7)
        self.assertEqual(v.keyed_value(item("ca1e-ho-1-6-d")), 3)


class SpreadsheetAndOtherModesTests(unittest.TestCase):
    CELLS = {"C2": 20, "C3": 30, "C9": 90}

    def test_sheet_eval(self):
        self.assertEqual(v.sheet_eval("=SUM(C2:C9)", self.CELLS), 140)
        self.assertEqual(v.sheet_eval("=SUM(C2,C9)", self.CELLS), 110)
        self.assertEqual(v.sheet_eval("=C2*(C3-10)/2", self.CELLS), 200)
        self.assertEqual(v.sheet_eval("=$C$2+1", self.CELLS), 21)
        for bad in ("=C2:C9", "C2", "=FOO(C2)", "=SUM(C2", "=C2/0", "=2^3"):
            self.assertIsNone(v.sheet_eval(bad, self.CELLS), bad)

    def test_cells_in_range(self):
        self.assertEqual(v._cells_in("A1:B3"), ["A1", "A2", "A3", "B1", "B2", "B3"])
        self.assertEqual(len(v._cells_in("Z1:AB2")), 6)

    def test_spreadsheet_items_catch_a_wrong_key(self):
        it = copy.deepcopy(next(i for i in XL["items"] if i["id"] == "xl-ho-1-1-b"))
        self.assertEqual(v.check_item(it), [])
        it["scoring_spec"]["correct_index"] = 0
        self.assertTrue(v.check_item(it))
        it = copy.deepcopy(next(i for i in XL["items"] if i["id"] == "xl-ho-1-1-a"))
        it["scoring_spec"]["correct_value"] = 41
        self.assertTrue(any("keyed 41" in p for p in v.check_item(it)))

    def test_largest_zero_and_cell_ref_modes(self):
        for iid in ("pa1e-ho-6-1-f", "pa1e-ho-6-5-f"):
            it = copy.deepcopy(next(i for i in PRE["items"] if i["id"] == iid))
            self.assertEqual(v.check_item(it), [], iid)
            it["scoring_spec"]["correct_index"] = 1
            self.assertTrue(v.check_item(it), iid)
        it = copy.deepcopy(next(i for i in XL["items"] if i["id"] == "xl-ho-1-1-f"))
        it["scoring_spec"]["correct_index"] = 0
        self.assertTrue(any("valid cell references" in p for p in v.check_item(it)))

    def test_substitution_applies_to_options(self):
        it = next(i for i in PRE["items"] if i["id"] == "pa1e-ho-6-4-f")
        self.assertEqual(v.check_item(it), [])


CLEP = yaml.safe_load((v.DRAFTS / "clep_college_algebra.yaml").read_text(encoding="utf-8"))


def clep(iid):
    return copy.deepcopy(next(i for i in CLEP["items"] if i["id"] == iid))


class ClepModesTests(unittest.TestCase):
    """The CLEP College Algebra check kinds catch a moved or changed key."""

    def assert_caught(self, iid):
        it = clep(iid)
        self.assertEqual(v.check_item(it), [], iid)
        if it["interaction_type"] == "numeric_entry":
            it["scoring_spec"]["correct_value"] += 1
        else:
            it["scoring_spec"]["correct_index"] = (it["scoring_spec"]["correct_index"] + 1) % 4
        self.assertTrue(v.check_item(it), iid)

    def test_every_new_kind_catches_a_wrong_key(self):
        for iid in (
            "clepalg-ho-1-3-e",  # solution_set_of
            "clepalg-ho-1-4-e",  # inequality_of with inequality options
            "clepalg-ho-1-5-b",  # logarithms with substitution
            "clepalg-ho-2-1-d",  # passes_through
            "clepalg-ho-2-1-e",  # compound inequality, interval options
            "clepalg-ho-2-2-c",  # count_real_solutions_of
            "clepalg-ho-2-3-a",  # extraneous root removed
            "clepalg-ho-2-4-a",  # system
            "clepalg-ho-2-4-b",  # system_solve_for
            "clepalg-ho-2-4-c",  # system_count (infinitely many)
            "clepalg-ho-2-5-c",  # solution_set_of within a domain
            "clepalg-ho-3-1-b",  # domain_of
            "clepalg-ho-3-1-c",  # range_of
            "clepalg-ho-3-1-d",  # relations
            "clepalg-ho-3-2-f",  # composes_to
            "clepalg-ho-3-3-b",  # parity_of
            "clepalg-ho-3-3-c",  # functions want even
            "clepalg-ho-3-3-e",  # maximum_of
            "clepalg-ho-3-3-f",  # decreasing_where
            "clepalg-ho-3-5-a",  # inverse_of
            "clepalg-ho-3-5-c",  # functions want one_to_one
            "clepalg-ho-3-5-d",  # tuple options
            "clepalg-ho-3-6-b",  # vertical_asymptotes_of
            "clepalg-ho-3-6-d",  # oblique_asymptote_of
            "clepalg-ho-4-1-c",  # primes
            "clepalg-ho-4-1-d",  # rational_sets
            "clepalg-ho-4-2-e",  # complex_solution_set_of
            "clepalg-ho-4-3-e",  # sequences
            "clepalg-ho-4-4-d",  # coefficient_of
        ):
            self.assert_caught(iid)

    def test_sets_and_tuples_compare_by_value(self):
        self.assertTrue(v.same(v.expr("FiniteSet(1, 2)"), v.expr("FiniteSet(2, 1)")))
        self.assertFalse(v.same(v.expr("FiniteSet(1, 2)"), v.expr("FiniteSet(1)")))
        self.assertTrue(v.same(v.expr("x <= 3"), v.expr("Interval(-oo, 3)")))
        self.assertTrue(v.same(v.expr("(1, 2)"), v.expr("(1, 2)")))
        self.assertFalse(v.same(v.expr("(1, 2)"), v.expr("(2, 1)")))
        self.assertFalse(v.same(v.expr("FiniteSet(1)"), v.expr("1")))
        self.assertTrue(v.same(v.expr("oo"), v.expr("oo")))

    def test_monotonic_and_parity_helpers(self):
        self.assertTrue(v.strictly_monotonic("x**3 + 2"))
        self.assertFalse(v.strictly_monotonic("x**2 + 1"))
        self.assertFalse(v.strictly_monotonic("x**4 - x"))
        self.assertEqual(v.parity("x**3 - 4*x"), "odd")
        self.assertEqual(v.parity("x**4 - 3*x**2 + 1"), "even")
        self.assertEqual(v.parity("x**2 + x"), "neither")


class ReviewTests(unittest.TestCase):
    def approved(self, **changes):
        review = {"reviewer_ref": "reviewer-001", "reviewer_qualification": "Certified math teacher",
                  "reviewed_on": "2026-11-20", "review_status": "approved",
                  "rights_review_status": "approved", "reviewer_kind": "human", **changes}
        it = item("ca1e-ho-1-1-a")
        it["review"] = review
        return v.check_review(it, "ai-drafted-by-claude")

    def test_a_complete_approval_passes(self):
        self.assertEqual(self.approved(), [])

    def test_no_review_is_fine_until_approval(self):
        self.assertEqual(v.check_review(item("ca1e-ho-1-1-a"), "ai-drafted-by-claude"), [])

    def test_the_author_cannot_approve(self):
        self.assertTrue(any("cannot be the author" in p for p in self.approved(reviewer_ref="AI-Drafted-by-Claude")))

    def test_approval_needs_qualification_rights_and_a_past_date(self):
        self.assertTrue(any("qualification" in p for p in self.approved(reviewer_qualification="")))
        self.assertTrue(any("rights_review_status" in p for p in self.approved(rights_review_status="pending")))
        self.assertTrue(any("YYYY-MM-DD" in p for p in self.approved(reviewed_on="last week")))
        self.assertTrue(any("future" in p for p in self.approved(reviewed_on="2999-01-01")))


class AiReviewTests(ReviewTests):
    def test_an_ai_review_needs_its_model(self):
        self.assertTrue(any("reviewer_model" in p for p in self.approved(reviewer_kind="ai")))
        self.assertEqual(self.approved(reviewer_kind="ai", reviewer_model="claude-sonnet-5-5",
                                       reviewer_ref="ai-review:claude-sonnet-5-5"), [])

    def test_the_kind_is_required(self):
        self.assertTrue(any("reviewer_kind" in p for p in self.approved(reviewer_kind=None)))
        self.assertTrue(any("reviewer_kind" in p for p in self.approved(reviewer_kind="robot")))


class FileTests(unittest.TestCase):
    def check(self, data):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "x.yaml"
            p.write_text(yaml.safe_dump(data), encoding="utf-8")
            return v.check_file(p)

    def test_too_few_items_for_an_objective_fails(self):
        data = copy.deepcopy(REAL)
        data["items"] = [i for i in data["items"] if i["id"] != "ca1e-ho-1-2-f"]
        self.assertTrue(any("objective 1.2 has 5 items" in p for p in self.check(data)))

    def test_repeating_a_lesson_prompt_fails(self):
        manifest = v.published_manifest(REAL["source_release_id"])
        lesson_prompt = manifest["domains"][0]["objectives"][0]["lessons"][0]["assessment_items"][0]["prompt"]
        data = copy.deepcopy(REAL)
        data["items"][0]["prompt"] = lesson_prompt
        self.assertTrue(any("repeats a lesson prompt" in p for p in self.check(data)))

    def test_concept_map_must_match_the_manifest(self):
        data = copy.deepcopy(REAL)
        data["objective_concepts"]["1.3"] = ["some-other-concept"]
        self.assertTrue(any("objective_concepts[1.3]" in p for p in self.check(data)))

    def test_authoring_fields_are_required(self):
        data = copy.deepcopy(REAL)
        del data["author_ref"]
        data["ai_drafted"] = "yes"
        problems = self.check(data)
        self.assertTrue(any("author_ref is required" in p for p in problems))
        self.assertTrue(any("ai_drafted must be" in p for p in problems))

    def test_reusing_a_lesson_example_expression_fails(self):
        # The first draft of 1.5-a factored x^2 + 2x - 15, the lesson's own
        # Example 2; the independent AI review caught it (2026-11-24).
        data = copy.deepcopy(REAL)
        it = next(i for i in data["items"] if i["id"] == "ca1e-ho-1-5-a")
        it["prompt"] = "Factor $x^2 + 2x - 15$."
        self.assertTrue(any("reuses $x^2+2x-15$" in p for p in self.check(data)))

    def test_short_expressions_are_not_flagged(self):
        self.assertEqual(v.math_segments("Expand $(x - 4)^2$ and $(2x - 3)(x + 5)$."), ["(2x-3)(x+5)"])
        self.assertEqual(v.math_segments("Is $x^2 - 4$ prime?"), [])

    def test_duplicate_ids_fail(self):
        data = copy.deepcopy(REAL)
        data["items"][1]["id"] = data["items"][0]["id"]
        self.assertTrue(any("duplicate id" in p for p in self.check(data)))

    def test_answer_position_bias_fails(self):
        data = copy.deepcopy(REAL)
        for it in data["items"]:
            if it["interaction_type"] == "single_choice":
                opts = it["response_spec"]["options"]
                sym = it["verify"].get("options")
                k = it["scoring_spec"]["correct_index"]
                opts[0], opts[k] = opts[k], opts[0]
                if sym:
                    sym[0], sym[k] = sym[k], sym[0]
                    same = it["verify"].get("same_value_distractors") or []
                    it["verify"]["same_value_distractors"] = [k if s == 0 else s for s in same]
                if "irrational_index" in it["verify"]:
                    vals = it["verify"]["values"]
                    vals[0], vals[k] = vals[k], vals[0]
                    it["verify"]["irrational_index"] = 0
                it["scoring_spec"]["correct_index"] = 0
        self.assertTrue(any("option 0 keys" in p for p in self.check(data)))


if __name__ == "__main__":
    unittest.main()


PSY = yaml.safe_load((v.DRAFTS / "clep_introductory_psychology.yaml").read_text(encoding="utf-8"))


def psy(iid):
    return copy.deepcopy(next(i for i in PSY["items"] if i["id"] == iid))


class ConceptualModeTests(unittest.TestCase):
    """Psychology items have no oracle: the verifier checks their structure,
    their independence from the lessons and that the key isn't given away."""

    check = FileTests.check

    def test_a_conceptual_item_passes(self):
        self.assertEqual(v.check_item(psy("cleppsy-ho-5-2-a")), [])

    def test_it_needs_a_key_rationale(self):
        it = psy("cleppsy-ho-5-2-a")
        it["verify"]["key_rationale"] = "because"
        self.assertTrue(any("key_rationale" in p for p in v.check_item(it)))

    def test_combined_and_duplicate_options_fail(self):
        it = psy("cleppsy-ho-5-2-a")
        it["response_spec"]["options"][(it["scoring_spec"]["correct_index"] + 1) % 4] = "All of the above"
        self.assertTrue(any("combines other options" in p for p in v.check_item(it)))
        it = psy("cleppsy-ho-5-2-a")
        opts = it["response_spec"]["options"]
        opts[(it["scoring_spec"]["correct_index"] + 1) % 4] = opts[it["scoring_spec"]["correct_index"]].upper()
        self.assertTrue(any("two options are the same" in p for p in v.check_item(it)))

    def test_it_must_be_single_choice_with_three_options(self):
        it = psy("cleppsy-ho-5-2-a")
        it["interaction_type"] = "numeric_entry"
        self.assertTrue(any("must be single_choice" in p for p in v.check_item(it)))
        it = psy("cleppsy-ho-5-2-a")
        k = it["scoring_spec"]["correct_index"]
        it["response_spec"]["options"] = [it["response_spec"]["options"][k], "Shaping"]
        it["scoring_spec"]["correct_index"] = 0
        self.assertTrue(any("at least 3 options" in p for p in v.check_item(it)))

    def test_an_eight_word_run_from_a_lesson_fails(self):
        manifest = v.published_manifest("", PSY["manifest"])
        lesson = manifest["domains"][0]["objectives"][0]["lessons"][0]
        sentence = next(s for s in v._all_strings(lesson) if len(v._words(s)) >= 12)
        data = copy.deepcopy(PSY)
        data["items"][0]["prompt"] = "In a new study, " + " ".join(v._words(sentence)[:10]) + "?"
        self.assertTrue(any("shares the words" in p for p in self.check(data)))

    def test_a_key_that_is_usually_longest_fails(self):
        data = copy.deepcopy(PSY)
        for it in data["items"]:
            k = it["scoring_spec"]["correct_index"]
            it["response_spec"]["options"][k] += " (this is clearly the most complete answer here)"
        self.assertTrue(any("longest option" in p for p in self.check(data)))

    def test_the_psychology_file_passes(self):
        self.assertEqual(self.check(copy.deepcopy(PSY)), [])


class ItemConceptTests(unittest.TestCase):
    """Each item names the concepts it tests, so scores per concept differ."""

    SLUG = "software-excel-fundamentals"

    def item(self, **changes):
        it = copy.deepcopy(XL["items"][0])
        it.update(changes)
        return it

    def check(self, it):
        return v.check_item_concepts(it, XL["objective_concepts"])

    def test_every_item_of_the_real_courses_names_its_concepts(self):
        for data in (XL, WORD, PPT, SHEETS, CLEP, PSY):
            for it in data["items"]:
                self.assertTrue(it.get("concepts"), it["id"])

    def test_an_unnamed_item_is_refused(self):
        it = self.item()
        del it["concepts"]
        self.assertIn("same score", self.check(it)[0])

    def test_a_single_concept_objective_needs_no_names(self):
        it = self.item()
        del it["concepts"]
        self.assertEqual(v.check_item_concepts(it, {it["objective"]: ["only-one"]}), [])

    def test_bad_lists_are_refused(self):
        own = XL["items"][0]["concepts"][0]
        for bad in ([], None, own, [own, own], ["document-heading-styles"]):
            self.assertTrue(self.check(self.item(concepts=bad)), bad)

    def test_a_concept_with_one_servable_item_is_reported(self):
        data = copy.deepcopy(XL)
        keep = next(i for i in data["items"] if i["concepts"] == ["spreadsheet-cell-reference"])
        data["items"] = [i for i in data["items"]
                         if i is keep or i["concepts"] != ["spreadsheet-cell-reference"]]
        problems = v.check_concept_depth([data])
        self.assertEqual(len(problems), 1)
        self.assertIn("spreadsheet-cell-reference has 1 ", problems[0])

    def test_reach_counts_only_concepts_the_items_test(self):
        data = copy.deepcopy(XL)
        for it in data["items"]:
            it["concepts"] = ["spreadsheet-cell-reference"]
        self.assertEqual(v.diagnostic_reach([data])[self.SLUG][1], 1)

    def test_a_concept_the_diagnostic_cannot_ask_about_is_reported(self):
        # How College Algebra was published until 2026-R5: typed numbers only.
        data = copy.deepcopy(CLEP)
        for it in data["items"]:
            if "alg-polynomial-arithmetic" in it["concepts"]:
                it["interaction_type"] = "numeric_entry"
        problems = v.check_concept_depth([data])
        self.assertEqual(len(problems), 1)
        self.assertIn("alg-polynomial-arithmetic has no ", problems[0])
        self.assertEqual(v.check_concept_depth([data], known_gaps={data["target_slug"]: "test"}), [])

    def test_a_narrow_course_reports_a_missing_concept_once(self):
        data = copy.deepcopy(XL)
        data["items"] = [i for i in data["items"] if i["concepts"] != ["spreadsheet-cell-reference"]]
        self.assertEqual(len(v.check_concept_depth([data])), 1)

    def test_practice_exam_questions_do_not_count(self):
        # Both CLEP courses keep every lesson question for the practice exam.
        for data in (CLEP, PSY):
            served = sum(i["interaction_type"] in v.DIAGNOSTIC_TYPES for i in data["items"])
            self.assertEqual(v.diagnostic_reach([copy.deepcopy(data)])[data["target_slug"]][0], served)

    def test_a_wide_course_is_not_held_to_two_items_per_concept(self):
        # 60 concepts and eight questions: one sitting cannot reach each twice.
        self.assertEqual(v.check_concept_depth([copy.deepcopy(CLEP)]), [])


class DiagnosticReachTests(unittest.TestCase):
    """Checks a learner can actually take must reach the app's diagnostic."""

    def test_the_numbers_match_the_app(self):
        dart = (v.REPO / "lib/services/assessment/diagnostic_assessment_service.dart").read_text(encoding="utf-8")
        self.assertIn(f"defaultItemCount = {v.DIAGNOSTIC_ITEMS_ASKED};", dart)
        self.assertIn(f"minimumItemCount = {v.DIAGNOSTIC_MIN_ITEMS};", dart)
        self.assertIn(f"minimumConceptCount = {v.DIAGNOSTIC_MIN_CONCEPTS};", dart)

    def test_the_software_courses_reach_the_diagnostic(self):
        reach = v.diagnostic_reach([copy.deepcopy(d) for d in (XL, WORD, PPT, SHEETS)])
        for slug in ("software-excel-fundamentals", "software-word-fundamentals",
                     "software-powerpoint-fundamentals", "software-google-sheets-fundamentals"):
            items, concepts = reach[slug]
            self.assertGreaterEqual(items, v.DIAGNOSTIC_MIN_ITEMS, slug)
            self.assertGreaterEqual(concepts, v.DIAGNOSTIC_MIN_CONCEPTS, slug)

    def test_typed_number_items_do_not_count(self):
        # How Excel was first published: six checks, four of them numeric entry.
        data = copy.deepcopy(XL)
        for it in data["items"]:
            it["interaction_type"] = "numeric_entry"
        problems = v.check_diagnostic_reach([data], known_gaps={})
        self.assertTrue(any("learners could not take these checks" in p and "has 0 on" in p for p in problems))

    def test_a_listed_gap_is_not_reported_until_it_closes(self):
        data = copy.deepcopy(XL)
        for it in data["items"]:
            it["interaction_type"] = "numeric_entry"
        slug = data["target_slug"]
        self.assertEqual(v.check_diagnostic_reach([data], known_gaps={slug: "test"}), [])
        closed = v.check_diagnostic_reach([copy.deepcopy(XL)], known_gaps={slug: "test"})
        self.assertTrue(any("remove it from KNOWN_DIAGNOSTIC_GAPS" in p for p in closed))
