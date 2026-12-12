"""Assemble content/clep_college_mathematics.yaml from the content builder's approved files.

Claude content builder plan stage 8 (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §4):
a script, no model. It reads only owner-approved or accepted build files:

- content/builds/clep-college-mathematics/blueprint.approved.yaml (domains, objectives)
- content/builds/clep-college-mathematics/concept_map.approved.yaml (concepts per objective)
- content/builds/clep-college-mathematics/outputs/clep_lesson/*.json (accepted lessons,
  with the hand corrections in corrections/clep_lesson.yaml already applied on import)
- content/builds/clep-college-mathematics/inputs/clep_lesson.yaml (further-reading lines)
- content/practice/clep_college_mathematics.yaml (reviewed graded practice, D-14/D-16):
  approved items follow each lesson's own questions, copied exactly as written
- content/builds/clep-college-mathematics/exam.yaml (the 60 reviewed practice-exam
  questions, picked by tool/clep_math_item_banks.py at the blueprint's domain quotas):
  each becomes a protected simulation item of its objective's lesson

Concepts that other published courses already define are declared with
``canonical_concept`` and their existing words, so ingestion links to them and never
creates a duplicate or changes them. The held-out checks
(content/held_out/clep_college_mathematics.yaml) are loaded separately and never appear
here. Each concept gets one flashcard (its name and approved short definition) in the
objective that first teaches it.

Usage:
    python tool/generate_clep_mathematics_course.py          # write the manifest
    python tool/generate_clep_mathematics_course.py --check  # fail if it is out of date
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "content/builds/clep-college-mathematics"
OUTPUT_PATH = ROOT / "content/clep_college_mathematics.yaml"
# The courses whose concepts the approved concept map reuses (inputs/concept_map.yaml).
EXISTING_MANIFESTS = [
    "content/clep_college_algebra.yaml",
    "content/open_openstax_prealgebra_1e.yaml",
    "content/open_openstax_college_algebra_1e.yaml",
    "content/credit_reports_and_scores.yaml",
]
CM_BOOK = "https://openstax.org/books/contemporary-mathematics/pages/"
PRACTICE_PATH = ROOT / "content/practice/clep_college_mathematics.yaml"
EXAM_PATH = BUILD / "exam.yaml"
EXAM_QUESTIONS = 60
# What a simulation item carries into the manifest; verify, provenance and review stay in
# the bank files, which the checkers read.
SIM_FIELDS = ("id", "prompt", "interaction_type", "response_spec", "scoring_spec", "explanation",
              "difficulty", "cognitive_level", "citation", "concept_slugs")
# Flashcard backs for concepts whose short definition writes math as plain text. The
# definitions themselves are the approved concept map (or another course's words), so the
# cards say the same thing in the course's LaTeX (data/notation_profiles.yaml).
FLASHCARD_BACKS = {
    "alg-exponential-equations": r"Techniques for solving $b^u=b^v$ and $a^u=c$ using logarithms.",
    "math-exponential-growth-factor": r"Model growth or decay with $y=a\cdot b^t$, where $b$ is the factor per step.",
    "alg-growth-decay-models": r"Continuous compounding $A=Pe^{rt}$ and exponential decay $N(t)=N_0e^{-kt}$ models.",
    "math-compound-interest-formula": r"$A=P\left(1+\frac{r}{n}\right)^{nt}$ gives the amount after $n$ compoundings a year for $t$ years.",
    "math-pythagorean-theorem": r"In a right triangle, $a^2+b^2=c^2$, where $c$ is the hypotenuse.",
    "math-right-triangle-test": r"Three lengths form a right triangle if $a^2+b^2=c^2$ for the longest side $c$.",
    "math-circle-area": r"Area $=\pi r^2$.",
    "math-sector-area": r"Sector area $=\frac{\text{central angle}}{360}\times\pi r^2$.",
    "alg-absolute-value-definition": r"Algebraic definition: $|x|=x$ for $x\ge0$ and $|x|=-x$ for $x<0$.",
    "alg-scientific-notation": r"Expression of numbers in the form $a\times10^n$ where $1\le|a|<10$ and $n$ is an integer.",
}
PIPELINE_DIFFICULTY = {"foundational": "beginner"}
PIPELINE_LEVEL = {"understanding": "comprehension"}

# Lesson section kind -> manifest block. Explanations, examples, the real-world case,
# the table and the summary are Markdown; the key idea and the pitfalls are callouts.
CALLOUTS = {"key_idea": "key_concept", "pitfalls": "warning"}


def load_yaml(path: Path):
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def existing_concepts() -> dict[str, dict]:
    found: dict[str, dict] = {}
    for rel in EXISTING_MANIFESTS:
        manifest = load_yaml(ROOT / rel)
        for domain in manifest.get("domains") or []:
            for objective in domain.get("objectives") or []:
                for concept in objective.get("concepts") or []:
                    found.setdefault(concept["slug"], concept)
    return found


def lesson_record(code: str) -> dict:
    path = BUILD / "outputs/clep_lesson" / f"obj-{code.replace('.', '-')}.json"
    record = json.loads(path.read_text(encoding="utf-8"))
    if record.get("status") != "accepted":
        raise SystemExit(f"{path.name}: lesson is {record.get('status')}, not accepted")
    return record


def citation_for(code: str, reference: str) -> str:
    """The objective, then the further-reading sections in short form (no links in the citation)."""
    parts = []
    for ref in reference.split("; "):
        title = ref.split(", Section ", 1)
        if len(title) == 2:
            book = "OpenStax Contemporary Mathematics" if "Contemporary" in title[0] else "OpenStax College Algebra 1e"
            section = title[1].split(", http", 1)[0]
            parts.append(f"{book}, Section {section}")
    return f"College Board CLEP College Mathematics, objective {code}; further reading: " + "; ".join(parts)


def blocks_for(sections: list[dict]) -> list[dict]:
    blocks = []
    for n, section in enumerate(sections, 1):
        kind = section["kind"]
        if kind in CALLOUTS:
            blocks.append({"sort_order": n, "block_type": "callout",
                           "content": {"type": CALLOUTS[kind], "title": section["title"], "body": section["text"]}})
        else:
            blocks.append({"sort_order": n, "block_type": "markdown",
                           "content": {"text": f"### {section['title']}\n\n{section['text']}"}})
    return blocks


CA_BOOK = "https://openstax.org/books/college-algebra/pages/"
CA_SLUGS = {"2.6 Other Types of Equations": "2-6-other-types-of-equations",
            "3.5 Transformation of Functions": "3-5-transformation-of-functions",
            "6.6 Exponential and Logarithmic Equations": "6-6-exponential-and-logarithmic-equations",
            "6.7 Exponential and Logarithmic Models": "6-7-exponential-and-logarithmic-models"}


def further_reading_block(sort_order: int, reference: str) -> dict:
    """Links to the free textbook sections for this objective (link use only)."""
    lines = []
    for ref in reference.split("; "):
        head, section = ref.split(", Section ", 1)
        if "Contemporary" in head:
            name, url = section.split(", http", 1)
            lines.append(f"- [OpenStax Contemporary Mathematics, {name}](http{url}) (free online, CC BY-NC-SA 4.0)")
        else:
            lines.append(f"- [OpenStax College Algebra, {section}]({CA_BOOK}{CA_SLUGS[section]}) (free online, CC BY 4.0)")
    text = "### Further reading\n\nFree textbook sections on the same topic, if you want more examples:\n\n" + "\n".join(lines)
    return {"sort_order": sort_order, "block_type": "markdown", "content": {"text": text}}


# An explanation that names an option by its place ("the second option is the converse")
# keeps its question in the order Claude wrote it.
POSITIONAL = re.compile(r"(?i)\b(first|second|third|fourth|last)\s+(option|choice)|\boption\s+(one|two|three|four)\b")


def balance_answer_positions(questions: list[dict]) -> None:
    """Spread the keyed answers evenly over the four positions, in place.

    Claude put the answer first in about three questions of four. Each movable
    question gets the position used least so far (ties broken by a hash of its id,
    so the result is stable); the correct option moves there and the wrong options
    keep their order. Questions whose explanation names a position are left alone.
    """
    counts = [0, 0, 0, 0]
    movable = []
    for q in questions:
        if POSITIONAL.search(q["explanation"]) or len(q["options"]) != 4:
            counts[q["correct_answer"]] += 1
        else:
            movable.append(q)
    for q in movable:
        digest = hashlib.sha256(q["id"].encode("utf-8")).digest()
        order = sorted(range(4), key=lambda p: (counts[p], digest[p]))
        target = order[0]
        options = list(q["options"])
        correct = options.pop(q["correct_answer"])
        options.insert(target, correct)
        q["options"], q["correct_answer"] = options, target
        counts[target] += 1


def approved(item: dict) -> bool:
    review = item.get("review")
    return isinstance(review, dict) and review.get("review_status") == "approved"


def approved_practice_by_objective(path: Path = PRACTICE_PATH) -> dict[str, list[dict]]:
    """Approved practice items as lesson questions, grouped by objective code."""
    if not path.exists():
        return {}
    out: dict[str, list[dict]] = {}
    for item in (load_yaml(path) or {}).get("items") or []:
        if not approved(item):
            continue
        out.setdefault(str(item["objective"]), []).append({
            "id": item["id"],
            "question_text": item["prompt"],
            "options": list(item["response_spec"]["options"]),
            "correct_answer": item["scoring_spec"]["correct_index"],
            "explanation": item["explanation"],
            "concept_slugs": list(item["concept_slugs"]),
            "citation": item["citation"],
        })
    return out


def exam_items_by_objective(blueprint: dict, path: Path = EXAM_PATH) -> dict[str, list[dict]]:
    """The practice exam's simulation items, grouped by objective code (none until all 60
    are approved)."""
    if not path.exists():
        return {}
    questions = [q for q in (load_yaml(path) or {}).get("questions") or [] if approved(q)]
    if len(questions) != EXAM_QUESTIONS:
        return {}
    domain_of = {o["code"]: d["code"] for d in blueprint["domains"] for o in d["objectives"]}
    out: dict[str, list[dict]] = {}
    for q in questions:
        item = {key: q[key] for key in SIM_FIELDS}
        # The packs use the revised Bloom words; the manifest vocabulary is the pipeline's.
        item["difficulty"] = PIPELINE_DIFFICULTY.get(item["difficulty"], item["difficulty"])
        item["cognitive_level"] = PIPELINE_LEVEL.get(item["cognitive_level"], item["cognitive_level"])
        item["metadata"] = {
            "bank": "simulation_exam",
            "item_role": "summative_simulation",
            "is_protected": True,
            "exposure": "timed_exam_only",
            "domain_code": domain_of[str(q["objective"])],
        }
        out.setdefault(str(q["objective"]), []).append(item)
    return out


def build_manifest() -> dict:
    blueprint = load_yaml(BUILD / "blueprint.approved.yaml")
    concept_map = load_yaml(BUILD / "concept_map.approved.yaml")
    references = {i["id"]: i["inputs"]["reference"] for i in load_yaml(BUILD / "inputs/clep_lesson.yaml")["items"]}
    new = {c["slug"]: c for c in concept_map["new_concepts"]}
    reused = existing_concepts()
    by_objective = {o["code"]: o for o in concept_map["objectives"]}
    first_seen: dict[str, str] = {}
    practice = approved_practice_by_objective()
    exam = exam_items_by_objective(blueprint)

    def concept(slug: str, code: str) -> dict:
        first_seen.setdefault(slug, code)
        if slug in new:
            c = new[slug]
            return {"slug": slug, "name": c["name"], "short_definition": c["short_definition"],
                    "description": c["description"], "prerequisites": list(c.get("prerequisites") or []),
                    "citation": f"College Board CLEP College Mathematics, objective {first_seen[slug]}"}
        c = reused[slug]
        out = {"slug": slug, "canonical_concept": slug, "name": c["name"]}
        # Every field test/services/curriculum_manifest_test.dart compares across manifests.
        for key in ("emoji", "short_definition", "description", "prerequisites", "aliases", "citation"):
            if c.get(key):
                out[key] = c[key]
        return out

    domains = []
    for d_index, domain in enumerate(blueprint["domains"], 1):
        objectives = []
        for o_index, objective in enumerate(domain["objectives"], 1):
            code = objective["code"]
            slugs = by_objective[code]["concepts"]
            record = lesson_record(code)
            out = record["output"]
            reference = references[f"obj-{code.replace('.', '-')}"]
            prov = record["provenance"]
            fixes = len(record.get("corrections") or [])
            questions = []
            for q_index, q in enumerate(out["questions"], 1):
                questions.append({
                    "id": f"math-fmt-{code.replace('.', '-')}-{q_index}",
                    "question_text": q["prompt"],
                    "options": q["options"],
                    "correct_answer": q["correct_index"],
                    "explanation": q["explanation"],
                    "concept_slugs": [q["concept_slug"]],
                    "citation": f"College Board CLEP College Mathematics, objective {code}",
                })
            lesson = {
                "title": out["title"],
                "description": out["description"],
                "emoji": out["emoji"],
                # "ai-generated" (plan v1.2 D-16): the coverage view says "AI-written".
                "tags": ["clep-college-mathematics", domain["id"], "ai-generated"],
                "concept_slugs": list(slugs),
                "citation": citation_for(code, reference),
                "terms": [{"term": t["term"], "definition": t["definition"]} for t in out["terms"]],
                "blocks": blocks_for(out["sections"]) + [further_reading_block(len(out["sections"]) + 1, reference)],
                "questions": questions,
            }
            if exam.get(code):
                lesson["assessment_items"] = exam[code]
            concepts = [concept(s, code) for s in slugs]
            entry = {
                "code": code,
                "title": objective["title"],
                "description": objective["description"],
                "sort_order": o_index,
                "importance": objective["importance"],
                "citation": f"College Board CLEP College Mathematics, objective {code}",
                "concepts": concepts,
                "lessons": [lesson],
            }
            if practice or exam:
                # One card per concept, where the course first teaches it: its name and its
                # approved short definition.
                entry["flashcards"] = [{"front": c["name"], "back": FLASHCARD_BACKS.get(c["slug"], c["short_definition"]),
                                        "concept_slugs": [c["slug"]]}
                                       for c in concepts if first_seen[c["slug"]] == code]
            objectives.append(entry)
        domains.append({
            "code": domain["code"],
            "title": domain["title"],
            "description": domain["description"],
            "weight": domain["weight"],
            "sort_order": d_index,
            "importance": "core",
            "citation": f"College Board CLEP College Mathematics, {domain['title']} ({round(domain['weight'] * 100)}%)",
            "objectives": objectives,
        })

    balance_answer_positions([q for d in domains for o in d["objectives"] for l in o["lessons"] for q in l["questions"]])
    # Reviewed practice follows the lesson's own questions, exactly as written (its answer
    # positions were spread when the bank was assembled), so the practice checker can
    # match each item to the manifest.
    for d in domains:
        for o in d["objectives"]:
            o["lessons"][0]["questions"] += practice.get(o["code"], [])
    return {
        "source_releases": [
            {
                "id": "college-board-clep-math-2026",
                "publisher": "College Board",
                "title": "CLEP College Mathematics exam description",
                "version": "2026-12",
                "source_url": "https://clep.collegeboard.org/clep-exams/college-mathematics",
                "retrieved_at": "2026-12-11T00:00:00Z",
                "license": "College Board Proprietary (Educational Reference Blueprint)",
                "license_name": "Proprietary Examination Blueprint",
                "rights_note": "Referenced for objective alignment only; the domains and weights follow the official exam description. CLEP and College Board are registered trademarks of the College Board.",
                "metadata": {
                    "use": "reference",
                    "role": "blueprint_authority",
                    "checksum_status": "unverified_remote_document",
                    "checksum_verification_note": "Online exam description, read 2026-12-11 (content/builds/clep-college-mathematics/inputs/clep_blueprint.yaml).",
                    "total_domains": len(domains),
                    "exam_code": "CLEP-MATH",
                    "passing_score": 50,
                    "time_limit_minutes": 90,
                    "question_count_approx": 60,
                    "practice_time_limit_minutes": 90,
                    "default_question_count": 60,
                    "allowed_tools": ["calculator"],
                    "recommending_body": "ACE",
                    # From data/catalog/clep_official_catalog_2026.json (verified 2026-11-07).
                    "recommended_credits": 3,
                    "credit_disclaimer": "The American Council on Education (ACE) recommends 3 semester hours of college credit for a scaled score of 50. Each college decides its own credit policy, minimum score and course equivalency.",
                },
            },
            {
                "id": "openstax-contemporary-mathematics",
                "publisher": "OpenStax / Rice University",
                "title": "Contemporary Mathematics (OpenStax)",
                "version": "web edition, read 2026-12-12",
                "source_url": f"{CM_BOOK}preface",
                "retrieved_at": "2026-12-12T00:00:00Z",
                "license": "Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0)",
                "license_name": "CC BY-NC-SA 4.0",
                "rights_note": "Further reading only: lessons name its sections and link to them. None of its text is copied or adapted; the lessons were written independently by the content builder.",
                "metadata": {
                    "use": "link",
                    "role": "further_reading",
                    "cc_license": "CC BY-NC-SA 4.0",
                    "checksum_status": "unverified_remote_document",
                    "checksum_verification_note": "Section names from the book's table of contents, read 2026-12-12.",
                },
            },
            {
                "id": "openstax-college-algebra-1e",
                "publisher": "OpenStax / Rice University",
                "title": "College Algebra (OpenStax 1st Edition)",
                "version": "1st Edition (2015)",
                "source_url": "https://openstax.org/books/college-algebra/pages/preface",
                "retrieved_at": "2026-11-08T00:00:00Z",
                "license": "Creative Commons Attribution 4.0 International (CC BY 4.0)",
                "license_name": "CC BY 4.0",
                "rights_note": "Further reading for four objectives that Contemporary Mathematics does not cover. Section names only; no text adapted.",
                "metadata": {
                    "use": "reference",
                    "role": "further_reading",
                    "cc_license": "CC BY 4.0",
                    "checksum_status": "unverified_remote_document",
                },
            },
        ],
        "target": {
            "slug": "clep-college-mathematics",
            "title": "CLEP College Mathematics",
            "target_type": "standardized_exam",
            "needs_first": ["reading", "numbers", "open-openstax-prealgebra-1e"],
            # 2026-R1 (2026-12-12): 49 lessons from the Claude content builder, one per
            # objective, with formative questions.
            # 2026-R2 (2026-12-12): reviewed graded practice to 10 per objective and a
            # 60-question practice exam at the blueprint's domain weights; the held-out
            # checks (at least 6 per objective) load separately for the diagnostic.
            "version_code": "2026-R2" if practice or exam else "2026-R1",
            "version_title": "CLEP College Mathematics (2026)",
            "version_description": ("Lessons, graded practice and a 60-question practice exam for all 7 topic areas of the College Board's CLEP College Mathematics exam. "
                                    if practice or exam else "Lessons for all 7 topic areas of the College Board's CLEP College Mathematics exam. ")
            + "Made by LearningApp with AI help, with links to OpenStax Contemporary Mathematics for further reading. Not a College Board course.",
            "volatility_class": "V3",
            "review_by": "2027-06-30",
        },
        "domains": domains,
    }


class CleanDumper(yaml.SafeDumper):
    pass


def _str(dumper: yaml.SafeDumper, data: str):
    if "\n" in data:
        return dumper.represent_scalar("tag:yaml.org,2002:str", data, style="|")
    return dumper.represent_scalar("tag:yaml.org,2002:str", data)


CleanDumper.add_representer(str, _str)

HEADER = """# CLEP College Mathematics. GENERATED by tool/generate_clep_mathematics_course.py
# from content/builds/clep-college-mathematics/ (approved blueprint and concept map,
# accepted lessons with their hand corrections). Do not edit by hand: fix the build
# files or the corrections, then run the generator.
"""


def render() -> str:
    return HEADER + yaml.dump(build_manifest(), Dumper=CleanDumper, sort_keys=False, allow_unicode=True, width=100)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if the manifest is out of date")
    args = parser.parse_args()
    text = render()
    if args.check:
        current = OUTPUT_PATH.read_text(encoding="utf-8") if OUTPUT_PATH.exists() else ""
        if current.replace("\r\n", "\n") != text:
            print(f"{OUTPUT_PATH.relative_to(ROOT)} is out of date: run python tool/generate_clep_mathematics_course.py")
            return 1
        print(f"{OUTPUT_PATH.relative_to(ROOT)} is up to date")
        return 0
    OUTPUT_PATH.write_text(text, encoding="utf-8", newline="\n")
    print(f"wrote {OUTPUT_PATH.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
