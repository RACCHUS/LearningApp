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

import course_builder as gen  # noqa: E402

COURSE = gen.Course("clep-college-mathematics")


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
        self.assertEqual(self.text, gen.render_manifest(COURSE), "run python tool/course_builder.py manifest")

    def test_follows_the_approved_blueprint(self):
        blueprint = yaml.safe_load((COURSE.build / "blueprint.approved.yaml").read_text(encoding="utf-8"))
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
        self.assertEqual(len(items), COURSE.counts["exam_questions"])
        per_domain = collections.Counter(code for code, _ in items)
        for d in self.manifest["domains"]:
            self.assertLessEqual(abs(per_domain[d["code"]] - COURSE.counts["exam_questions"] * d["weight"]), 1, d["code"])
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
        practice = gen.approved_practice_by_objective(COURSE.practice_path)
        for objective, lesson in lessons(self.manifest):
            merged = [q for q in lesson["questions"] if q["id"].startswith("clep-math-pr-")]
            self.assertEqual(merged, practice.get(objective["code"], []))

    def test_moving_the_answer_keeps_the_question_the_same(self):
        for objective, lesson in lessons(self.manifest):
            record = gen.lesson_record(COURSE, objective["code"])
            for q, original in zip(lesson["questions"], record["output"]["questions"]):
                self.assertEqual(sorted(q["options"]), sorted(original["options"]))
                self.assertEqual(q["options"][q["correct_answer"]], original["options"][original["correct_index"]])
                if gen.POSITIONAL.search(original["explanation"]):
                    self.assertEqual(q["options"], original["options"], "an explanation that names a position keeps its order")

    def test_reused_concepts_link_to_the_existing_ones_unchanged(self):
        existing = gen.existing_concepts(COURSE)
        approved = yaml.safe_load((COURSE.build / "concept_map.approved.yaml").read_text(encoding="utf-8"))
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


class EngineTest(unittest.TestCase):
    """The parts of the engine that are the same for every course."""

    def test_every_built_course_has_a_complete_config(self):
        for course in gen.all_courses():
            for key in ("slug", "title", "manifest", "practice", "held_out", "cite", "packs", "ids", "counts",
                        "author_ref", "target", "source_releases"):
                self.assertIn(key, course.cfg, f"{course.slug}: course.yaml needs {key}")
            for kind in ("lesson", "practice", "check", "exam"):
                self.assertIn(kind, course.packs, course.slug)
            for kind in ("lesson_question", "practice", "check", "exam"):
                self.assertIn(kind, course.ids, course.slug)

    def test_banks_and_inputs_are_current(self):
        for course in gen.all_courses():
            for path, text in gen.render_banks(course).items():
                current = path.read_text(encoding="utf-8").replace("\r\n", "\n")
                self.assertEqual(current, text, f"run python tool/course_builder.py banks --course {course.slug}")

    def test_topups_ask_with_spares(self):
        self.assertEqual([gen.with_spares(n) for n in (1, 2, 3, 4)], [2, 3, 5, 6])

    def test_answer_positions_never_move_once_given(self):
        def row(i):
            return {"id": f"q-{i}", "question": {"options": ["k", "a", "b", "c"], "correct_index": 0,
                                                 "misconceptions": ["a", "b", "c"]},
                    "options": ["k", "a", "b", "c"], "misconceptions": ["a", "b", "c"]}
        first = gen.spread_keys([row(i) for i in range(12)])
        self.assertEqual(sorted(collections.Counter(first.values()).values()), [3, 3, 3, 3])
        # Adding and dropping questions leaves every earlier question's position alone.
        rows = [row(i) for i in range(1, 20)]
        again = gen.spread_keys(rows, {k: v for k, v in first.items() if k != "q-0"})
        self.assertTrue(all(again[k] == first[k] for k in again if k in first and k != "q-0"))
        self.assertLessEqual(max(collections.Counter(again.values()).values())
                             - min(collections.Counter(again.values()).values()), 1)

    def test_gaps_report_only_the_known_gaps(self):
        """The finished course has no gap beyond those written down in KNOWN_CONCEPT_GAPS (each
        with its fix under way)."""
        import contextlib
        import io

        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            gen.cmd_gaps(COURSE)
        text = out.getvalue()
        reported = set(re.findall(r"no check on ([a-z0-9-]+)", text))
        known = {c for (slug, c) in gen.ho.KNOWN_CONCEPT_GAPS if slug == COURSE.slug}
        self.assertEqual(reported, known, text)
        self.assertNotIn("practice -", text)
        self.assertNotIn("checks -", text)
        self.assertIn("sound questions with no review yet: 0", text)

    def test_review_packet_and_record(self):
        import contextlib
        import io
        import shutil
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            build = Path(tmp) / "content/builds/demo-course"
            shutil.copytree(COURSE.build, build, ignore=shutil.ignore_patterns("reviews"))
            cfg = dict(COURSE.cfg, slug="demo-course")
            (build / "course.yaml").write_text(yaml.safe_dump(cfg), encoding="utf-8")
            old = gen.BUILDS
            gen.BUILDS = Path(tmp) / "content/builds"
            try:
                course = gen.Course("demo-course")
                with contextlib.redirect_stdout(io.StringIO()):
                    gen.cmd_review_packet(course, Path(tmp) / "packet")
                packet = json.loads((Path(tmp) / "packet/review.json").read_text(encoding="utf-8"))
                keys = json.loads((Path(tmp) / "packet/keys.json").read_text(encoding="utf-8"))
                self.assertTrue(packet)
                self.assertNotIn("correct_index", packet[0])
                self.assertIn("review_result.json", (Path(tmp) / "packet/reviewer_prompt.txt").read_text(encoding="utf-8"))
                # The reviewer agrees on all but one, which it flags: that one is listed, not decided.
                result = [{"source": q["source"], "answer_index": keys[q["source"]]["key"], "flags": [], "note": "ok"}
                          for q in packet]
                result[0] = dict(result[0], flags=["ambiguous"], note="two readings")
                (Path(tmp) / "packet/review_result.json").write_text(json.dumps(result), encoding="utf-8")
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    status = gen.cmd_review_record(course, Path(tmp) / "packet/review")
                self.assertEqual(status, 1)
                recorded = yaml.safe_load(course.reviews_path.read_text(encoding="utf-8"))["questions"]
                self.assertEqual(len(recorded), len(packet) - 1)
                self.assertNotIn(packet[0]["source"], {r["source"] for r in recorded})
                self.assertIn(packet[0]["source"], out.getvalue())
            finally:
                gen.BUILDS = old


if __name__ == "__main__":
    unittest.main()
