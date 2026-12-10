#!/usr/bin/env python3
"""Authoring engine and builder for the complete CLEP College Algebra Course Manifest.

Produces the comprehensive, 10-element compliant curriculum manifest with:
- 4 Official College Board Domains with weights summing to 1.000 (15, 15, 18, 12)
- Comprehensive instructional modules with OpenStax College Algebra 1e (CC BY 4.0) citations
- 10 structural elements per lesson (Title, Objective, Terms, Exposition, Scenario, Schema/Table, Misconceptions, Check, Rationales, Citation)
- Complete 60-question Haladyna-compliant assessment simulation pool matching official domain quotas
- Flashcards for spaced retrieval practice
- Formative practice check-for-understanding questions
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import yaml

from tool.curriculum_clep_algebra.domain_01_algebraic_operations import DOMAIN_01
from tool.curriculum_clep_algebra.domain_02_equations_and_inequalities import DOMAIN_02
from tool.curriculum_clep_algebra.domain_03_functions_and_properties import DOMAIN_03
from tool.curriculum_clep_algebra.domain_04_number_systems_and_operations import DOMAIN_04
from tool.curriculum_clep_algebra.formative_lesson_questions import FORMATIVE_QUESTIONS_BY_LESSON
from tool.check_notation import wrap_bare_latex_option

OUTPUT_PATH = ROOT / "content/clep_college_algebra.yaml"
# Graded practice items (plan v1.2 D-14): written and reviewed in
# content/practice/, checked by tool/verify_practice_items.py. Only items whose
# independent review approved them are copied into the lessons.
PRACTICE_PATH = ROOT / "content/practice/clep_college_algebra.yaml"
PRACTICE_ID_PATTERN = re.compile(r"^clep-alg-pr-[a-z0-9]+(?:-[a-z0-9]+)*$")

ALL_DOMAINS = [
    DOMAIN_01,
    DOMAIN_02,
    DOMAIN_03,
    DOMAIN_04,
]


class CleanYamlDumper(yaml.SafeDumper):
    pass


def str_multiline_representer(dumper: yaml.SafeDumper, data: str):
    if "\n" in data:
        return dumper.represent_scalar("tag:yaml.org,2002:str", data, style="|")
    return dumper.represent_scalar("tag:yaml.org,2002:str", data)


CleanYamlDumper.add_representer(str, str_multiline_representer)


def approved_practice_by_objective(path: Path = PRACTICE_PATH) -> dict[str, list[dict]]:
    """Approved practice items as lesson questions, grouped by objective code."""
    if not path.exists():
        return {}
    data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    out: dict[str, list[dict]] = {}
    for item in data.get("items") or []:
        review = item.get("review")
        if not (isinstance(review, dict) and review.get("review_status") == "approved"):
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


def build_manifest() -> dict:
    manifest = {
        "source_releases": [
            {
                "id": "college-board-clep-alg-2026",
                "publisher": "College Board",
                "title": "CLEP College Algebra Examination Guide & Specification",
                "version": "2026-11",
                "source_url": "https://clep.collegeboard.org/clep-exams/college-algebra",
                "retrieved_at": "2026-11-08T00:00:00Z",
                "license": "College Board Proprietary (Educational Reference Blueprint)",
                "license_name": "Proprietary Examination Blueprint",
                "rights_note": "Referenced under fair use for educational curriculum architecture and objective alignment. CLEP and College Board are registered trademarks of the College Board.",
                "metadata": {
                    "use": "reference",
                    "role": "blueprint_authority",
                    "bank": "simulation_exam",
                    "checksum_status": "unverified_remote_document",
                    "checksum_verification_note": "Online specification blueprint. No offline cryptographic archive artifact pinned; verification based on official College Board domain percentages and time limits.",
                    "total_domains": 4,
                    "exam_code": "CLEP-ALG",
                    "passing_score": 50,
                    "scale": "20-80 (Diagnostic Reporting; Official Equating Proprietary to College Board)",
                    "time_limit_minutes": 90,
                    "question_count_approx": 60,
                    "practice_time_limit_minutes": 90,
                    "default_question_count": 60,
                    "allowed_tools": ["calculator"],
                    "recommending_body": "ACE",
                    "recommended_credits": 3,
                    "credit_disclaimer": "The American Council on Education (ACE) recommends 3 semester hours of college credit for a scaled score of 50. However, credit acceptance policies, minimum score thresholds, and course equivalencies are determined independently by each college or university registrar.",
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
                "rights_note": "Senior Contributing Author: Jay Abramson (OpenStax, Rice University). Cited for objective alignment and section reference; the lessons are written independently, not adapted from its text (verbatim-overlap audit 2026-11-25: 0.75% of 8-word shingles, standard terms and formulas only). Licensed under CC BY 4.0.",
                "metadata": {
                    "use": "reference",
                    "use_evidence": "data/rights_audits/2026-11-25_clep_openstax.json",
                    "role": "instructional_reference",
                    "edition": "1st Edition",
                    "cc_license": "CC BY 4.0",
                    "checksum_status": "unverified_remote_document",
                    "checksum_verification_note": "OpenStax 1st Edition instructional foundation licensed under CC BY 4.0. Note: OpenStax College Algebra 2e shifted to CC BY-NC-SA 4.0 (comparison URL: https://openstax.org/books/college-algebra-2e/pages/preface). Section citations point to the 1st edition; no text from either edition is adapted.",
                    "comparison_url_2e": "https://openstax.org/books/college-algebra-2e/pages/preface",
                },
            },
        ],
        "target": {
            "slug": "clep-college-algebra",
            "title": "CLEP College Algebra",
            # A College Board exam, not a certification (migration 20261207010000).
            "target_type": "standardized_exam",
            # What a learner usually needs first (figure-it-out plan §12.4).
            "needs_first": ["reading", "numbers", "open-openstax-prealgebra-1e"],
            # 2026-R2 (2026-11-30): adds 120 AI-reviewed held-out checks
            # (content/held_out/clep_college_algebra.yaml) and the ai-generated
            # tag. Held-out checks attach per version, so publish them together.
            # 2026-R3 (2026-12-03): title and description no longer say "Official" or
            # "psychometrically grounded"; lessons and items unchanged.
            # 2026-R4 (2026-12-03): each held-out check is linked to the concept it
            # tests, not to all of its objective's; lessons and items unchanged.
            # 2026-R5 (2026-12-03): 22 more held-out checks, for the 11 concepts the
            # diagnostic had no question about; lessons and items unchanged.
            # 2026-R6 (2026-12-08): 100 graded practice questions, five per
            # objective (content/practice/clep_college_algebra.yaml), so each
            # objective has 10 graded items (plan v1.2 D-14).
            # 2026-R7 (2026-12-09): seven new concepts for the 8 held-out checks
            # that fit none of their objective's concepts, each with a flashcard;
            # the checks link to them (content/held_out/reviews/diagnostic_batch_2026_12_09/).
            "version_code": "2026-R7",
            "version_title": "CLEP College Algebra (2026)",
            "version_description": "Covers all 4 topic areas of the College Board's CLEP College Algebra exam. Made by LearningApp, with references to OpenStax College Algebra 1e. Not a College Board course.",
            # Content freshness plan: an official exam (V3), re-checked against
            # the College Board exam guide by mid-2027.
            "volatility_class": "V3",
            "review_by": "2027-06-30",
        },
        "stimuli": [
            {
                "id": "stim-algebra-projectile-trajectory",
                "stimulus_type": "scenario",
                "title": "Kinematic Projectile Flight Modeling",
                "body": "A physics laboratory launches an experimental projectile from an elevated platform with an initial vertical velocity of 48 ft/sec from a height of 64 ft above the ground. The height function is h(t) = -16t^2 + 48t + 64, where h is in feet and t is elapsed time in seconds.",
                "structured_data": {
                    "initial_velocity_ft_per_sec": 48,
                    "initial_height_ft": 64,
                    "gravity_acceleration_ft_per_sec2": -32,
                    "equation": "h(t) = -16t^2 + 48t + 64",
                },
                "citation": "College Board CLEP College Algebra Objective 2.2 Quadratic Kinematics",
            },
            {
                "id": "stim-algebra-continuous-interest",
                "stimulus_type": "data_table",
                "title": "Continuous Compound Growth Comparison Schedule",
                "body": "A financial institution provides comparative growth projections for a principal deposit of $10,000 invested under continuous compound interest A(t) = 10000 e^(rt) across various interest rates over 10 years.",
                "structured_data": {
                    "principal": 10000,
                    "term_years": 10,
                    "rate_4_pct_balance": 14918.25,
                    "rate_6_pct_balance": 18221.19,
                    "rate_8_pct_balance": 22255.41,
                },
                "citation": "College Board CLEP College Algebra Objective 2.5 Exponential Growth Modeling",
            },
        ],
        "domains": ALL_DOMAINS,
    }

    # Populate formative questions and tag protected simulation assessment items
    practice = approved_practice_by_objective()
    for d in manifest["domains"]:
        for o in d.get("objectives", []):
            for l in o.get("lessons", []):
                # Provenance (plan v1.2 D-16 labels): the lesson prose is AI-written.
                # The coverage view shows "AI-written", never "Reviewed", and the
                # existing "Rate this lesson" chips apply to it.
                if "ai-generated" not in l.setdefault("tags", []):
                    l["tags"].append("ai-generated")
                # Attach 2 formative check-for-understanding questions per lesson
                title = l.get("title", "")
                l["questions"] = FORMATIVE_QUESTIONS_BY_LESSON.get(title, [])

                # Notation profile (plan v1.2 §8.9): an answer option that is a
                # bare LaTeX expression is wrapped in $...$ so it renders as math.
                for q in l["questions"]:
                    q["options"] = [wrap_bare_latex_option(o) for o in q.get("options", [])]
                for item in l.get("assessment_items", []):
                    spec = item.get("response_spec") or {}
                    if "options" in spec:
                        spec["options"] = [wrap_bare_latex_option(o) for o in spec["options"]]
                # Reviewed practice items follow the two lesson questions, copied
                # exactly as written (each objective has one lesson).
                l["questions"] = l["questions"] + practice.get(str(o.get("code")), [])

                # Tag all 60 simulation assessment items with explicit bank, protection, and domain metadata
                for item in l.get("assessment_items", []):
                    item["metadata"] = {
                        "bank": "simulation_exam",
                        "item_role": "summative_simulation",
                        "is_protected": True,
                        "exposure": "timed_exam_only",
                        "domain_code": d.get("code"),
                    }

    return manifest


def validate_manifest_invariants(manifest: dict):
    print("Validating manifest invariants...")
    domains = manifest.get("domains", [])
    assert len(domains) == 4, f"Expected 4 domains, got {len(domains)}"

    total_weight = sum(d.get("weight", 0.0) for d in domains)
    assert abs(total_weight - 1.0) < 0.001, f"Total weight must be 1.000, got {total_weight:.4f}"

    total_items = 0
    all_concept_slugs = set()
    key_distribution = {}

    expected_quotas = {
        "1.0": 15,
        "2.0": 15,
        "3.0": 18,
        "4.0": 12,
    }

    for d in domains:
        code = d["code"]
        domain_items = 0
        for o in d.get("objectives", []):
            for c in o.get("concepts", []):
                all_concept_slugs.add(c["slug"])
            for l in o.get("lessons", []):
                # Check 10 elements
                assert l.get("title"), "Lesson missing title"
                assert l.get("description"), "Lesson missing description"
                assert l.get("citation"), "Lesson missing citation"
                assert len(l.get("concept_slugs", [])) > 0, "Lesson missing concept_slugs"
                assert len(l.get("blocks", [])) >= 5, f"Lesson {l.get('title')} has fewer than 5 instructional blocks"
                assert len(l.get("terms", [])) >= 4, f"Lesson {l.get('title')} has fewer than 4 terms"
                formative = [q for q in l.get("questions", []) if not str(q.get("id", "")).startswith("clep-alg-pr-")]
                assert len(formative) == 2, f"Lesson {l.get('title')} does not have exactly 2 formative questions"

                items = l.get("assessment_items", [])
                domain_items += len(items)
                total_items += len(items)

                for itm in items:
                    idx = itm["scoring_spec"]["correct_index"]
                    key_distribution[idx] = key_distribution.get(idx, 0) + 1
                    opts = itm["response_spec"]["options"]
                    assert len(opts) == 4, f"Item has {len(opts)} options instead of 4"
                    for opt in opts:
                        assert "all of the above" not in opt.lower(), "Disallowed giveaway phrase"
                        assert "none of the above" not in opt.lower(), "Disallowed giveaway phrase"

        expected = expected_quotas[code]
        assert domain_items == expected, f"Domain {code} items {domain_items} != quota {expected}"

    assert total_items == 60, f"Expected 60 total simulation items, got {total_items}"

    # Verify key balance (no single position > 40%)
    for pos, count in key_distribution.items():
        ratio = count / total_items
        print(f"Key position {pos}: {count}/{total_items} ({ratio:.1%})")
        assert ratio <= 0.40, f"Position {pos} frequency {ratio:.1%} exceeds 40% balance threshold"

    validate_stable_ids(manifest)

    print(f"✅ Invariants verified: 4 domains, 20 lessons, {len(all_concept_slugs)} concepts, 60 protected simulation items.")


STABLE_ID_PATTERN = re.compile(r"^alg-(sim|fmt)-[a-z0-9]+(?:-[a-z0-9]+)*$")


def validate_stable_ids(manifest: dict):
    """Every simulation item and formative question carries an authored, unique ID.

    IDs are authored in tool/curriculum_clep_algebra (never only in the YAML),
    use the prefix alg-sim- (simulation) or alg-fmt- (formative), and are
    immutable: change an ID only when an item's meaning is replaced. Graded
    practice questions keep their content/practice IDs (clep-alg-pr-).
    """
    seen: dict[str, str] = {}
    counts = {"sim": 0, "fmt": 0}
    for d in manifest.get("domains", []):
        for o in d.get("objectives", []):
            for l in o.get("lessons", []):
                for kind, key in (("sim", "assessment_items"), ("fmt", "questions")):
                    for itm in l.get(key, []):
                        item_id = itm.get("id")
                        where = f"lesson {l.get('title')!r} {key}"
                        if key == "questions" and isinstance(item_id, str) and item_id.startswith("clep-alg-pr-"):
                            assert PRACTICE_ID_PATTERN.match(item_id), f"{where}: malformed practice id {item_id!r}"
                            assert item_id not in seen, f"{where}: duplicate id {item_id!r} (also in {seen[item_id]})"
                            seen[item_id] = where
                            continue
                        assert isinstance(item_id, str) and STABLE_ID_PATTERN.match(item_id), (
                            f"{where}: missing or malformed id {item_id!r}"
                        )
                        assert item_id.startswith(f"alg-{kind}-"), f"{where}: id {item_id!r} must start with alg-{kind}-"
                        assert item_id not in seen, f"{where}: duplicate id {item_id!r} (also in {seen[item_id]})"
                        seen[item_id] = where
                        counts[kind] += 1
    assert counts == {"sim": 60, "fmt": 40}, f"Expected 60 simulation + 40 formative IDs, got {counts}"


def main():
    print("Building CLEP College Algebra Course Manifest...")
    manifest = build_manifest()
    validate_manifest_invariants(manifest)

    print(f"Writing manifest to {OUTPUT_PATH}...")
    with open(OUTPUT_PATH, "w", encoding="utf-8") as f:
        yaml.dump(manifest, f, Dumper=CleanYamlDumper, default_flow_style=False, sort_keys=False, allow_unicode=True)

    print(f"Manifest written successfully ({OUTPUT_PATH.stat().st_size} bytes).")


if __name__ == "__main__":
    main()

