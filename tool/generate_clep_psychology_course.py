#!/usr/bin/env python3
"""Authoring engine and builder for the complete CLEP Introductory Psychology Course Manifest.

Produces the comprehensive, 10-element compliant curriculum manifest with:
- 13 College Board Domains with reconciled decimal weights summing to 1.000
- Comprehensive instructional modules with OpenStax Psychology 1e citations
- 10 structural elements per lesson (Title, Objective, Terms, Exposition, Case, Schema, Misconceptions, Check, Rationales, Citation)
- Complete 95-question Haladyna-compliant assessment simulation pool matching official domain quotas
- Flashcards for spaced retrieval practice
- Reviewed practice questions from content/practice/clep_introductory_psychology.yaml
  (approved items only), appended to each objective's lesson questions
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import yaml

from tool.curriculum_clep_psychology.domain_01_history_methods import DOMAIN_01
from tool.curriculum_clep_psychology.domain_02_biological import DOMAIN_02
from tool.curriculum_clep_psychology.domain_03_sensation import DOMAIN_03
from tool.curriculum_clep_psychology.domain_04_consciousness import DOMAIN_04
from tool.curriculum_clep_psychology.domain_05_learning import DOMAIN_05
from tool.curriculum_clep_psychology.domain_06_cognition import DOMAIN_06
from tool.curriculum_clep_psychology.domain_07_motivation import DOMAIN_07
from tool.curriculum_clep_psychology.domain_08_development import DOMAIN_08
from tool.curriculum_clep_psychology.domain_09_personality import DOMAIN_09
from tool.curriculum_clep_psychology.domain_10_disorders import DOMAIN_10
from tool.curriculum_clep_psychology.domain_11_treatment import DOMAIN_11
from tool.curriculum_clep_psychology.domain_12_social import DOMAIN_12
from tool.curriculum_clep_psychology.domain_13_statistics import DOMAIN_13
from tool.curriculum_clep_psychology.formative_lesson_questions import FORMATIVE_QUESTIONS_BY_LESSON

ROOT = Path(__file__).resolve().parents[1]
OUTPUT_PATH = ROOT / "content/clep_introductory_psychology.yaml"
PRACTICE_PATH = ROOT / "content/practice/clep_introductory_psychology.yaml"
PRACTICE_ID_PATTERN = re.compile(r"^clep-psy-pr-[a-z0-9]+(?:-[a-z0-9]+)*$")

ALL_DOMAINS = [
    DOMAIN_01,
    DOMAIN_02,
    DOMAIN_03,
    DOMAIN_04,
    DOMAIN_05,
    DOMAIN_06,
    DOMAIN_07,
    DOMAIN_08,
    DOMAIN_09,
    DOMAIN_10,
    DOMAIN_11,
    DOMAIN_12,
    DOMAIN_13,
]


class CleanYamlDumper(yaml.SafeDumper):
    pass


def str_multiline_representer(dumper: yaml.SafeDumper, data: str):
    if "\n" in data:
        return dumper.represent_scalar("tag:yaml.org,2002:str", data, style="|")
    return dumper.represent_scalar("tag:yaml.org,2002:str", data)


CleanYamlDumper.add_representer(str, str_multiline_representer)


def is_practice(question: dict) -> bool:
    """A reviewed practice question (content/practice/), not a formative one."""
    return bool(PRACTICE_ID_PATTERN.match(str(question.get("id", ""))))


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
        if not PRACTICE_ID_PATTERN.match(str(item.get("id", ""))):
            raise ValueError(f"practice item id {item.get('id')!r} must start with clep-psy-pr-")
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
                "id": "college-board-clep-psyc-2026",
                "publisher": "College Board",
                "title": "CLEP Introductory Psychology Examination Guide",
                "version": "2026-11",
                "source_url": "https://clep.collegeboard.org/clep-exams/introductory-psychology",
                "retrieved_at": "2026-11-07T00:00:00Z",
                "license": "College Board Proprietary (Educational Reference Blueprint)",
                "license_name": "Proprietary Examination Blueprint",
                "rights_note": "Referenced under fair use for educational curriculum architecture and objective alignment. CLEP and College Board are registered trademarks of the College Board.",
                "metadata": {
                    "use": "reference",
                    "role": "blueprint_authority",
                    "bank": "simulation_exam",
                    "checksum_status": "unverified_remote_document",
                    "checksum_verification_note": "Online exam description page. No archived artifact is pinned; the earlier sha256 value was a placeholder and was removed (ingestion plan D-6, 2026-11-24).",
                    "total_domains": 13,
                    "exam_code": "CLEP-PSYC",
                    "passing_score": 50,
                    "scale": "20-80 (Diagnostic Reporting; Official Equating Proprietary to College Board)",
                    "time_limit_minutes": 90,
                    "question_count_approx": 95,
                    "practice_time_limit_minutes": 90,
                    "default_question_count": 95,
                    "recommending_body": "ACE",
                    "recommended_credits": 3,
                    "credit_disclaimer": "The American Council on Education (ACE) recommends 3 semester hours of college credit for a scaled score of 50. However, credit acceptance policies, minimum score thresholds, and course equivalencies are determined independently by each college or university registrar.",
                },
            },
            {
                "id": "openstax-psychology-1e",
                "publisher": "OpenStax / Rice University",
                "title": "Psychology (OpenStax 1st Edition)",
                "version": "1st Edition (2014)",
                "source_url": "https://openstax.org/books/psychology/pages/preface",
                "retrieved_at": "2026-11-20T00:00:00Z",
                "license": "Creative Commons Attribution 4.0 International (CC BY 4.0)",
                "license_name": "CC BY 4.0",
                "rights_note": "Senior Contributing Authors: Rose M. Spielman (Content Lead), Kathryn Dumper, William Jenkins, Arlene Lacombe, Marilyn Lovett, Marion Perlmutter (OpenStax, Rice University; from the 1st-edition preface). Instructional reference for concepts and section alignment. Re-pointed from Psychology 2e (CC BY-NC-SA 4.0) to the 1st edition by owner decision D-5 on 2026-11-24. Section citations were re-checked against the 1e table of contents and section text on 2026-12-01 (62 corrections; data/source_tocs/openstax-psychology-1e.json, tool/tests/test_clep_psychology_citations.py). The lessons are written independently, not adapted from either edition (verbatim-overlap audit 2026-11-25 against 1e and 2e: 0.06% of 8-word shingles, standard terms only; nothing taken from 2e).",
                "metadata": {
                    "use": "reference",
                    "use_evidence": "data/rights_audits/2026-11-25_clep_openstax.json",
                    "role": "instructional_reference",
                    "edition": "1st Edition",
                    "checksum_status": "unverified_remote_document",
                    "checksum_verification_note": "Online textbook. No archived artifact is pinned; the earlier sha256 value was a placeholder and was removed (ingestion plan D-6, 2026-11-24).",
                },
            },
        ],
        "target": {
            "slug": "clep-introductory-psychology",
            "title": "CLEP Introductory Psychology",
            # A College Board exam, not a certification (migration 20261207010000).
            "target_type": "standardized_exam",
            # What a learner usually needs first (figure-it-out plan §12.4).
            "needs_first": ["reading", "writing"],
            # 2026-R2 (2026-12-01): adds 150 AI-reviewed held-out checks
            # (content/held_out/clep_introductory_psychology.yaml). Held-out
            # checks attach per version, so publish them together.
            # 2026-R3 (2026-12-01): 62 OpenStax 1e section citations corrected;
            # lesson text and items unchanged.
            # 2026-R4 (2026-12-03): a crude memory aid in the memory lesson
            # replaced; nothing else changed.
            # 2026-R5 (2026-12-03): title and description no longer say "Official" or
            # "psychometrically grounded"; lessons and items unchanged.
            # 2026-R6 (2026-12-03): each held-out check is linked to the concept it
            # tests, not to all of its objective's; lessons and items unchanged.
            # 2026-R7 (2026-12-09): 105 AI-reviewed practice questions
            # (content/practice/clep_introductory_psychology.yaml) bring every
            # objective to 10 graded questions; nothing else changed.
            # 2026-R8 (2026-12-09): twelve new concepts for the 12 held-out checks
            # that fit none of their objective's concepts, each with a flashcard;
            # the checks link to them (content/held_out/reviews/diagnostic_batch_2026_12_09/).
            "version_code": "2026-R8",
            "version_title": "CLEP Introductory Psychology (2026)",
            "version_description": "Covers all 13 topic areas of the College Board's CLEP Introductory Psychology exam. Made by LearningApp, with references to OpenStax Psychology 1e. Not a College Board course.",
            # Content freshness plan: an official exam (V3), re-checked against
            # the College Board exam guide by mid-2027.
            "volatility_class": "V3",
            "review_by": "2027-06-30",
        },
        "stimuli": [
            {
                "id": "stim-experimental-design-sleep",
                "stimulus_type": "scenario",
                "title": "Sleep Deprivation and Memory Consolidation Study",
                "body": "A cognitive psychologist recruits 80 undergraduate participants to study the effect of sleep on declarative memory consolidation. Participants are randomly assigned to either an 8-hour sleep condition or an 8-hour awake condition following a paired-associate word learning task. Memory retention is assessed via cued recall the next morning.",
                "structured_data": {
                    "sample_size": 80,
                    "independent_variable": "Sleep condition (8-hour sleep vs. 8-hour wakefulness)",
                    "dependent_variable": "Percentage of paired-associate word pairs correctly recalled",
                    "design_type": "Between-subjects randomized experiment",
                },
                "citation": "College Board CLEP Introductory Psychology Objective 1.2 Methodology Blueprint",
            },
            {
                "id": "stim-split-brain-presentation",
                "stimulus_type": "scenario",
                "title": "Split-Brain Visual Chimeric Presentation Experiment",
                "body": "A patient whose corpus callosum was severed to treat intractable epilepsy participates in a tachistoscopic visual experiment. The word 'KEY' is flashed to the left visual field (LVF) for 150 ms, while the word 'RING' is simultaneously flashed to the right visual field (RVF). The patient is asked: (1) what word they saw, and (2) to retrieve the corresponding object with their left hand beneath an opaque screen.",
                "structured_data": {
                    "subject": "Severed corpus callosum split-brain patient",
                    "lvf_stimulus": "KEY (projects to right cerebral hemisphere)",
                    "rvf_stimulus": "RING (projects to left cerebral hemisphere)",
                    "language_hemisphere": "Left hemisphere (Broca/Wernicke areas intact)",
                },
                "citation": "College Board Objective 2.3 Sperry & Gazzaniga Split-Brain Paradigm",
            },
            {
                "id": "stim-classical-conditioning-extinction",
                "stimulus_type": "data_table",
                "title": "Conditioned Emotional Response Acquisition and Extinction Data",
                "body": "A laboratory conditioning protocol measures freezing behavior (in seconds per 30-second trial) in response to a 1000 Hz auditory tone paired with a mild foot shock during acquisition, followed by tone-alone trials during extinction.",
                "structured_data": {
                    "acquisition_trials": [2, 8, 18, 25, 28],
                    "extinction_trials": [26, 21, 14, 6, 1],
                    "spontaneous_recovery_trial_24h_later": 12,
                },
                "citation": "College Board Objective 5.1 Pavlovian Conditioning Paradigm",
            },
        ],
        "domains": ALL_DOMAINS,
    }

    practice = approved_practice_by_objective()
    # Populate formative questions and tag protected simulation assessment items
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
                # Then the objective's reviewed practice questions (one lesson per
                # objective), so each objective reaches 10 graded questions.
                l["questions"] = l["questions"] + practice.get(str(o.get("code")), [])

                # Tag all 95 simulation assessment items with explicit bank and protection metadata
                for item in l.get("assessment_items", []):
                    item["metadata"] = {
                        "bank": "simulation_exam",
                        "item_role": "summative_simulation",
                        "is_protected": True,
                        "exposure": "timed_exam_only",
                    }

    return manifest


def validate_manifest_invariants(manifest: dict):
    print("Validating manifest invariants...")
    domains = manifest.get("domains", [])
    assert len(domains) == 13, f"Expected 13 domains, got {len(domains)}"

    total_weight = sum(d.get("weight", 0.0) for d in domains)
    assert abs(total_weight - 1.0) < 0.001, f"Total weight must be 1.000, got {total_weight:.4f}"

    total_items = 0
    all_concept_slugs = set()
    key_distribution = {}

    expected_quotas = {
        "1.0": 11,
        "2.0": 9,
        "3.0": 7,
        "4.0": 5,
        "5.0": 8,
        "6.0": 9,
        "7.0": 5,
        "8.0": 8,
        "9.0": 7,
        "10.0": 8,
        "11.0": 6,
        "12.0": 9,
        "13.0": 3,
    }

    for d in domains:
        code = d.get("code")
        title = d.get("title")
        d_items = 0
        for obj in d.get("objectives", []):
            obj_slugs = {c["slug"] for c in obj.get("concepts", [])}
            for s in obj_slugs:
                assert s not in all_concept_slugs, f"Duplicate concept slug: {s}"
                all_concept_slugs.add(s)

            for les in obj.get("lessons", []):
                les_slugs = set(les.get("concept_slugs", []))
                leakage = les_slugs - obj_slugs
                assert not leakage, f"Concept leakage in lesson '{les.get('title')}': {leakage}"

                items = les.get("assessment_items", [])
                d_items += len(items)
                total_items += len(items)

                for item in items:
                    correct_idx = item["scoring_spec"]["correct_index"]
                    key_distribution[correct_idx] = key_distribution.get(correct_idx, 0) + 1

        exp_q = expected_quotas.get(code)
        assert d_items == exp_q, f"Domain {code} item count mismatch: expected {exp_q}, got {d_items}"
        print(f"  ✓ Domain {code:4s} ({title[:30]:30s}): weight={d.get('weight'):.3f}, quota={exp_q}, items={d_items}")

    assert total_items == 95, f"Expected exactly 95 simulation items, got {total_items}"

    total_formative_questions = 0
    for d in domains:
        for obj in d.get("objectives", []):
            for les in obj.get("lessons", []):
                q_list = [q for q in les.get("questions", []) if not is_practice(q)]
                assert len(q_list) == 2, f"Lesson '{les.get('title')}' expected 2 formative questions, got {len(q_list)}"
                total_formative_questions += len(q_list)

    assert total_formative_questions == 50, f"Expected 50 formative questions, got {total_formative_questions}"
    print(f"\nTotal Formative Questions: {total_formative_questions} items across 25 lessons")
    print(f"Total Simulation Pool: {total_items} items (100% quota compliance)")
    print(f"Total Blueprint Weight: {total_weight:.4f}")
    print(f"Key Distribution across 95 items: {sorted(key_distribution.items())}")

    max_key_count = max(key_distribution.values())
    assert max_key_count <= 33, f"Answer key position overrepresented: {key_distribution}"
    print("  ✓ Answer key position is well-balanced across all 4 options.")


def main():
    manifest = build_manifest()
    validate_manifest_invariants(manifest)

    print(f"\nWriting course manifest to {OUTPUT_PATH}...")
    with open(OUTPUT_PATH, "w", encoding="utf-8") as f:
        yaml.dump(manifest, f, Dumper=CleanYamlDumper, sort_keys=False, width=1000)

    print("Successfully generated content/clep_introductory_psychology.yaml!")


if __name__ == "__main__":
    main()
