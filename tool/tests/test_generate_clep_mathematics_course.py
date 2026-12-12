"""The CLEP College Mathematics manifest matches its build files and keeps its promises."""
from __future__ import annotations

import collections
import json
import re
import sys
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))

import generate_clep_mathematics_course as gen  # noqa: E402


def lessons(manifest):
    for domain in manifest["domains"]:
        for objective in domain["objectives"]:
            for lesson in objective["lessons"]:
                yield objective, lesson


class ManifestTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = (ROOT / "content/clep_college_mathematics.yaml").read_text(encoding="utf-8").replace("\r\n", "\n")
        cls.manifest = yaml.safe_load(cls.text)

    def test_generated_file_is_up_to_date(self):
        self.assertEqual(self.text, gen.render(), "run python tool/generate_clep_mathematics_course.py")

    def test_follows_the_approved_blueprint(self):
        blueprint = yaml.safe_load((gen.BUILD / "blueprint.approved.yaml").read_text(encoding="utf-8"))
        self.assertEqual([d["code"] for d in self.manifest["domains"]], [d["code"] for d in blueprint["domains"]])
        self.assertAlmostEqual(sum(d["weight"] for d in self.manifest["domains"]), 1.0)
        self.assertEqual([o["code"] for o, _ in lessons(self.manifest)],
                         [o["code"] for d in blueprint["domains"] for o in d["objectives"]])
        self.assertEqual(self.manifest["target"]["target_type"], "standardized_exam")

    def test_each_lesson_is_complete(self):
        ids = []
        for objective, lesson in lessons(self.manifest):
            declared = {c["slug"] for c in objective["concepts"]}
            self.assertGreaterEqual(len(lesson["blocks"]), 8, lesson["title"])
            self.assertTrue(lesson["blocks"][-1]["content"]["text"].startswith("### Further reading"))
            self.assertGreaterEqual(len(lesson["terms"]), 2)
            self.assertIn("ai-generated", lesson["tags"])
            self.assertTrue(lesson["citation"].startswith(f"College Board CLEP College Mathematics, objective {objective['code']}"))
            self.assertEqual(set(lesson["concept_slugs"]), declared)
            asked = set()
            for q in lesson["questions"]:
                ids.append(q["id"])
                self.assertEqual(len(q["options"]), 4)
                self.assertIn(q["correct_answer"], range(4))
                asked.update(q["concept_slugs"])
            self.assertEqual(asked, declared, f"{objective['code']}: every concept has a question")
        self.assertEqual(len(ids), len(set(ids)))
        self.assertTrue(all(re.fullmatch(r"math-fmt-\d-\d-\d|clep-math-pr-\d-\d-[a-z]+", i) for i in ids), ids)

    def test_answers_are_spread_over_positions(self):
        keys = collections.Counter(q["correct_answer"] for _, l in lessons(self.manifest) for q in l["questions"])
        total = sum(keys.values())
        self.assertTrue(all(count / total <= 0.30 for count in keys.values()), keys)

    def test_practice_exam_follows_the_domain_weights(self):
        items = [(d["code"], i) for d in self.manifest["domains"] for o in d["objectives"]
                 for l in o["lessons"] for i in l.get("assessment_items", [])]
        if not items:
            self.skipTest("no practice exam in this version")
        self.assertEqual(len(items), gen.EXAM_QUESTIONS)
        per_domain = collections.Counter(code for code, _ in items)
        for d in self.manifest["domains"]:
            self.assertLessEqual(abs(per_domain[d["code"]] - gen.EXAM_QUESTIONS * d["weight"]), 1, d["code"])
        for code, item in items:
            self.assertTrue(re.fullmatch(r"math-sim-\d-\d-[a-z]+", item["id"]), item["id"])
            self.assertEqual(item["metadata"], {"bank": "simulation_exam", "item_role": "summative_simulation",
                                                "is_protected": True, "exposure": "timed_exam_only", "domain_code": code})
            self.assertEqual(len(item["response_spec"]["options"]), 4)
            self.assertNotIn("review", item)

    def test_one_flashcard_per_concept(self):
        cards = [c for d in self.manifest["domains"] for o in d["objectives"] for c in o.get("flashcards", [])]
        if not cards:
            self.skipTest("no flashcards in this version")
        slugs = [c["concept_slugs"][0] for c in cards]
        declared = {c["slug"] for d in self.manifest["domains"] for o in d["objectives"] for c in o["concepts"]}
        self.assertEqual(sorted(slugs), sorted(declared))
        self.assertTrue(all(c["front"].strip() and c["back"].strip() for c in cards))

    def test_practice_is_copied_exactly(self):
        practice = gen.approved_practice_by_objective()
        for objective, lesson in lessons(self.manifest):
            merged = [q for q in lesson["questions"] if q["id"].startswith("clep-math-pr-")]
            self.assertEqual(merged, practice.get(objective["code"], []))

    def test_moving_the_answer_keeps_the_question_the_same(self):
        for objective, lesson in lessons(self.manifest):
            record = gen.lesson_record(objective["code"])
            for q, original in zip(lesson["questions"], record["output"]["questions"]):
                self.assertEqual(sorted(q["options"]), sorted(original["options"]))
                self.assertEqual(q["options"][q["correct_answer"]], original["options"][original["correct_index"]])
                if gen.POSITIONAL.search(original["explanation"]):
                    self.assertEqual(q["options"], original["options"], "an explanation that names a position keeps its order")

    def test_reused_concepts_link_to_the_existing_ones_unchanged(self):
        existing = gen.existing_concepts()
        approved = yaml.safe_load((gen.BUILD / "concept_map.approved.yaml").read_text(encoding="utf-8"))
        new = {c["slug"] for c in approved["new_concepts"]}
        for objective, _ in lessons(self.manifest):
            for c in objective["concepts"]:
                if c["slug"] in new:
                    self.assertNotIn("canonical_concept", c)
                    self.assertNotIn(c["slug"], existing, "a new concept must not reuse a published slug")
                else:
                    self.assertEqual(c["canonical_concept"], c["slug"])
                    for key in ("name", "emoji", "short_definition", "description", "prerequisites"):
                        self.assertEqual(c.get(key), existing[c["slug"]].get(key), f"{c['slug']}.{key}")

    def test_links_only_to_registered_sources(self):
        registry = json.loads((ROOT / "data/content_sources.json").read_text(encoding="utf-8"))
        prefixes = [p for s in registry["sources"] for p in s.get("url_prefixes") or []]
        for _, lesson in lessons(self.manifest):
            for url in re.findall(r"\]\((https?://[^)]+)\)", lesson["blocks"][-1]["content"]["text"]):
                self.assertTrue(any(url.startswith(p) for p in prefixes), url)

    def test_balance_leaves_positional_questions_alone(self):
        questions = [{"id": f"q{i}", "options": ["a", "b", "c", "d"], "correct_answer": 0,
                      "explanation": "The second option is the converse." if i == 0 else "Because."} for i in range(8)]
        gen.balance_answer_positions(questions)
        self.assertEqual(questions[0]["options"], ["a", "b", "c", "d"])
        self.assertEqual(sorted(collections.Counter(q["correct_answer"] for q in questions).values()), [2, 2, 2, 2])
        for q in questions:
            self.assertEqual(q["options"][q["correct_answer"]], "a")


if __name__ == "__main__":
    unittest.main()
