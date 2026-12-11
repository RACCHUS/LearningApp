"""The civics course keeps the official USCIS questions and answers exactly.

content/uscis_civics_2025.yaml is built from USCIS form M-1778 (2025 civics test),
copied verbatim into data/source_texts/uscis-civics-2025-m1778.json (figure-it-out
plan FIO-13). This checks, with no network:

* the official file: 128 numbered questions, 20 marked for 65/20, and the 8
  whose answers change with elections or where you live;
* every question is a flashcard whose front is the official question, word for
  word, and whose back carries every official answer, word for word;
* every practice question's key is one of USCIS's answers for its question, and
  no wrong option is one of them;
* a question whose answer changes is never graded.
"""
from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
OFFICIAL = json.loads((REPO / "data/source_texts/uscis-civics-2025-m1778.json").read_text(encoding="utf-8"))
QUESTIONS = {q["number"]: q for q in OFFICIAL["questions"]}
MANIFEST = yaml.safe_load((REPO / "content/uscis_civics_2025.yaml").read_text(encoding="utf-8"))
PRACTICE = yaml.safe_load((REPO / "content/practice/uscis_civics_2025.yaml").read_text(encoding="utf-8"))
CHANGING = {23, 29, 30, 38, 39, 57, 61, 62}


def words(text: str) -> set[str]:
    return set(re.findall(r"[a-z0-9]+", text.lower()))


def flashcards() -> list[dict]:
    return [f for d in MANIFEST["domains"] for o in d["objectives"] for f in o.get("flashcards") or []]


def questions() -> list[dict]:
    return [q for d in MANIFEST["domains"] for o in d["objectives"] for lesson in o["lessons"]
            for q in lesson.get("questions") or []]


class OfficialListTests(unittest.TestCase):
    def test_list_is_complete(self):
        self.assertEqual(sorted(QUESTIONS), list(range(1, 129)))
        self.assertEqual(sum(q["asterisk"] for q in QUESTIONS.values()), 20)
        self.assertEqual({n for n, q in QUESTIONS.items() if q["answer_changes"]}, CHANGING)
        self.assertTrue(all(q["answers"] for q in QUESTIONS.values()))

    def test_source_pin_matches_manifest(self):
        release = MANIFEST["source_release"]
        self.assertEqual(release["sha256"], OFFICIAL["source"]["sha256"])
        self.assertEqual(release["source_url"], OFFICIAL["source"]["url"])


class FlashcardTests(unittest.TestCase):
    def test_every_question_word_for_word(self):
        cards = flashcards()
        fronts = [c["front"] for c in cards]
        self.assertEqual(sorted(fronts), sorted(q["question"] for q in QUESTIONS.values()))
        by_front = {c["front"]: c for c in cards}
        for n, q in QUESTIONS.items():
            back = by_front[q["question"]]["back"]
            for answer in q["answers"]:
                self.assertIn(answer, back, f"question {n}: official answer missing from the flashcard")
            self.assertEqual("65/20" in back, q["asterisk"], f"question {n}: 65/20 mark")


class PracticeTests(unittest.TestCase):
    def test_keys_are_official_answers(self):
        items = PRACTICE["items"]
        self.assertEqual(len(items), 128 - len(CHANGING))
        for item in items:
            n = item["official_question"]
            official = QUESTIONS[n]["answers"]
            self.assertEqual(item["id"], f"civ25-q{n:03d}")
            self.assertIn(item["official_answer"], official, item["id"])
            options = item["response_spec"]["options"]
            key = options[item["scoring_spec"]["correct_index"]]
            self.assertLessEqual(words(key), words(item["official_answer"]),
                                 f"{item['id']}: the key must restate the official answer")
            for i, option in enumerate(options):
                if i == item["scoring_spec"]["correct_index"]:
                    continue
                for answer in official:
                    self.assertFalse(words(option) <= words(answer),
                                     f"{item['id']}: wrong option {option!r} matches official answer {answer!r}")

    def test_changing_answers_are_never_graded(self):
        graded = {item["official_question"] for item in PRACTICE["items"]}
        self.assertFalse(graded & CHANGING)
        prompts = {q["question_text"] for q in questions()}
        for n in CHANGING:
            self.assertNotIn(QUESTIONS[n]["question"], prompts)

    def test_manifest_questions_come_from_the_practice_file(self):
        by_id = {item["id"]: item for item in PRACTICE["items"]}
        for q in questions():
            item = by_id[q["id"]]
            self.assertEqual(q["question_text"], item["prompt"])
            self.assertEqual(q["options"], item["response_spec"]["options"])
            self.assertEqual(q["correct_answer"], item["scoring_spec"]["correct_index"])


if __name__ == "__main__":
    unittest.main()
