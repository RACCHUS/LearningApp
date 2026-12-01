"""CLEP Introductory Psychology cites real OpenStax Psychology 1e sections.

Until 2026-R3 (2026-12-01) many lesson, concept and item citations used
section numbers that do not match the 1e book: Milgram and Asch cited 12.3
(Attitudes and Persuasion) instead of 12.4, Rogers cited 11.4 (Learning
Approaches) instead of 11.5, biomedical therapy cited 16.3 (Treatment
Modalities) instead of 16.2, and so on; 62 were wrong. This test reads the
1e table of contents taken from OpenStax's own source repository
(data/source_tocs/openstax-psychology-1e.json) and checks that:

1. every cited section and chapter exists;
2. every "Section X.Y: Title" citation names that section's real title;
3. text that names a landmark topic cites a section where the 1e book
   actually discusses it (anchors checked against the 1e section text).
"""
import json
import re
import sys
import unittest
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tool"))

TOC = json.loads(
    (REPO / "data/source_tocs/openstax-psychology-1e.json").read_text(encoding="utf-8")
)
MANIFEST = REPO / "content/clep_introductory_psychology.yaml"
HELD_OUT = REPO / "content/held_out/clep_introductory_psychology.yaml"
BOOK = "OpenStax Psychology 1e"

# Landmark term -> 1e sections whose text discusses it. Each set was found by
# searching the 1e section text (2026-12-01); a citation of text naming the
# term must include one of them.
ANCHORS = {
    "milgram": {"12.4"},
    "asch": {"12.4"},
    "groupthink": {"12.4"},
    "social loafing": {"12.4"},
    "group polarization": {"12.4"},
    "festinger": {"12.3"},
    "cognitive dissonance": {"12.1", "12.3"},
    "fundamental attribution": {"12.1"},
    "bystander": {"12.1", "12.6", "12.7"},
    "collective unconscious": {"11.3"},
    "reciprocal determinism": {"11.4"},
    "unconditional positive regard": {"11.5", "16.2"},
    "mmpi": {"11.9"},
    "kohlberg": {"9.2"},
    "harlow": {"9.3"},
    "strange situation": {"9.3"},
    "teratogen": {"9.3"},
    "fetal alcohol": {"4.5", "9.3"},
    "suprachiasmatic": {"4.1"},
    "paradoxical": {"4.3"},
    "activation-synthesis": {"4.3"},
    "apnea": {"4.4"},
    "fovea": {"5.3"},
    "afterimage": {"5.3"},
    "good continuation": {"5.6"},
    "functional fixedness": {"7.3"},
    "availability heuristic": {"7.3"},
    "morpheme": {"7.2"},
    "tardive": {"16.2"},
    "systematic desensitization": {"16.2"},
    "split-brain": {"3.4"},
    "phineas": {"3.4"},
    "bobo": {"6.4"},
    "loftus": {"8.3"},
    "baddeley": {"8.1"},
    "yerkes": {"10.1"},
    "antisocial personality": {"15.10"},
    "posttraumatic": {"10.4", "15.6"},
}

SECTION_LIST = re.compile(r"Sections?\s+((?:\d+\.\d+)(?:\s*(?:,|&|and|,\s*&)\s*\d+\.\d+)*)")
TITLED = re.compile(r"Section (\d+\.\d+): ([^;()]+?)(?=\s*(?:;|\(|$))")
CHAPTER = re.compile(r"Chapter (\d+)")


def book_part(citation):
    """The part of a citation that refers to the 1e book."""
    i = citation.find(BOOK)
    return citation[i:] if i >= 0 else None


def cited(citation):
    """Sections and chapters a citation names."""
    part = book_part(citation)
    if part is None:
        return None, None
    sections = set()
    for group in SECTION_LIST.findall(part):
        sections.update(re.findall(r"\d+\.\d+", group))
    for sec, _ in TITLED.findall(part):
        sections.add(sec)
    return sections, set(CHAPTER.findall(part))


def walk(node, path=""):
    """Yield (path, node) for every dict with a citation."""
    if isinstance(node, dict):
        if isinstance(node.get("citation"), str):
            yield path, node
        for k, v in node.items():
            yield from walk(v, f"{path}/{k}")
    elif isinstance(node, list):
        for i, v in enumerate(node):
            yield from walk(v, f"{path}[{i}]")


def own_text(node):
    keys = ("name", "short_definition", "description", "prompt", "question_text")
    return " ".join(str(node.get(k, "")) for k in keys).lower()


def problems(doc):
    out = []
    for path, node in walk(doc):
        citation = node["citation"]
        sections, chapters = cited(citation)
        if sections is None:
            continue
        # A bare attribution ("OpenStax Psychology 1e, CC BY 4.0") names no
        # section and is not checked further.
        if not sections and not chapters:
            continue
        for s in sorted(sections):
            if s not in TOC["sections"]:
                out.append(f"{path}: Section {s} does not exist in 1e")
        for c in sorted(chapters):
            if c not in TOC["chapters"]:
                out.append(f"{path}: Chapter {c} does not exist in 1e")
        for s, title in TITLED.findall(book_part(citation)):
            real = TOC["sections"].get(s)
            # Short titles are fine ("Observational Learning" for
            # "Observational Learning (Modeling)").
            if real and not real.lower().startswith(title.strip().lower()):
                out.append(f"{path}: Section {s} is {real!r}, cited as {title.strip()!r}")
        # Lessons and objectives span several topics; anchors apply to the
        # concept, item or question that names the term.
        if "lessons" in node or "concepts" in node or "blocks" in node:
            continue
        text = own_text(node)
        for term, where in ANCHORS.items():
            if term in text and not (where & sections) and not (
                {w.split(".")[0] for w in where} & chapters
            ):
                out.append(
                    f"{path}: mentions {term!r} but cites {sorted(sections) or sorted(chapters)}; "
                    f"1e discusses it in {sorted(where)}"
                )
    return out


class TocTests(unittest.TestCase):
    def test_toc_is_the_1e_book(self):
        self.assertEqual(len(TOC["chapters"]), 16)
        self.assertEqual(TOC["sections"]["12.4"], "Conformity, Compliance, and Obedience")
        self.assertEqual(TOC["sections"]["16.2"], "Types of Treatment")

    def test_parses_section_lists(self):
        s, c = cited("OpenStax Psychology 1e, Section 15.7, 15.8, & 15.10")
        self.assertEqual(s, {"15.7", "15.8", "15.10"})
        s, c = cited("OpenStax Psychology 1e, Section 10.4 & Chapter 14")
        self.assertEqual((s, c), ({"10.4"}, {"14"}))
        s, _ = cited(
            "objective 1.1 (College Board); OpenStax Psychology 1e, Section 1.2: "
            "History of Psychology; Section 1.3: Contemporary Psychology (alignment only)"
        )
        self.assertEqual(s, {"1.2", "1.3"})

    def test_catches_a_wrong_section(self):
        bad = {"items": [{"prompt": "In Milgram's obedience study ...",
                          "citation": "OpenStax Psychology 1e, Section 12.3"}]}
        self.assertTrue(any("milgram" in p for p in problems(bad)))
        good = {"items": [{"prompt": "In Milgram's obedience study ...",
                           "citation": "OpenStax Psychology 1e, Section 12.4"}]}
        self.assertEqual(problems(good), [])

    def test_catches_a_wrong_title_and_a_missing_section(self):
        bad = {"items": [
            {"prompt": "x", "citation": "OpenStax Psychology 1e, Section 11.4: Humanistic Approaches"},
            {"prompt": "x", "citation": "OpenStax Psychology 1e, Section 16.9"},
        ]}
        found = problems(bad)
        self.assertTrue(any("is 'Learning Approaches'" in p for p in found), found)
        self.assertTrue(any("16.9 does not exist" in p for p in found), found)


class ContentTests(unittest.TestCase):
    def test_course_manifest_citations_match_the_book(self):
        doc = yaml.safe_load(MANIFEST.read_text(encoding="utf-8"))
        self.assertEqual(problems(doc), [])

    def test_held_out_citations_match_the_book(self):
        doc = yaml.safe_load(HELD_OUT.read_text(encoding="utf-8"))
        self.assertEqual(problems(doc), [])


if __name__ == "__main__":
    unittest.main()
