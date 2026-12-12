"""Assemble CLEP College Mathematics practice, held-out checks and the practice exam.

Claude content builder plan §4, stages 4 and 7. Reads the sound questions of every
clep_practice, clep_check and clep_exam set (claude_builder.sound_questions; top-ups are the
files <objective>-topupN.json) and writes:

- content/practice/clep_college_mathematics.yaml: graded practice, copied into the lessons by
  tool/generate_clep_mathematics_course.py and checked by tool/verify_practice_items.py;
- content/held_out/clep_college_mathematics.yaml: held-out checks, checked by
  tool/verify_held_out_items.py;
- content/builds/clep-college-mathematics/exam.yaml: the 60 practice-exam questions, picked by
  the exam's domain weights, for the course generator.

Every question gets a stable id from where it came from (its pack, set and place in the set),
so ids never change when another question is rejected. Options are reordered so the keys are
spread evenly; the item_set check already refused any explanation that names an option by its
place. A numeric question keeps its SymPy check (with `round_to` when its options show a rounded
number); any other question is `conceptual`, with its explanation as the reason the key is the
single best answer.

The review (decision D-16) is in content/builds/clep-college-mathematics/reviews/items.yaml:
one entry per question, by a model other than the author, with the blind answer
(blind_answer pack, Haiku 5.5) next to it. Only questions it approves are used. A question with
no review is written with review_status: pending, so verify_practice_items keeps it out of the
course.

    python tool/clep_math_item_banks.py           # write the three files
    python tool/clep_math_item_banks.py --check   # fail if one is out of date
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
sys.path.insert(0, str(ROOT / "tool"))
import claude_builder as cb  # noqa: E402
import verify_held_out_items as ho  # noqa: E402

BUILD = ROOT / "content/builds/clep-college-mathematics"
MANIFEST = "content/clep_college_mathematics.yaml"
PRACTICE = ROOT / "content/practice/clep_college_mathematics.yaml"
HELD_OUT = ROOT / "content/held_out/clep_college_mathematics.yaml"
EXAM = BUILD / "exam.yaml"
REVIEWS = BUILD / "reviews/items.yaml"
DROPPED = BUILD / "dropped.yaml"
AUTHOR = "ai-drafted-by-claude-sonnet-5-5"
EXAM_QUESTIONS = 60
PREFIX = {"clep_practice": "clep-math-pr", "clep_check": "clep-math-ho", "clep_exam": "math-sim"}


def letters(n: int) -> str:
    """a..z, then aa, ab, ..."""
    out = ""
    n += 1
    while n:
        n, r = divmod(n - 1, 26)
        out = chr(97 + r) + out
    return out


def objective_code(set_id: str) -> str:
    m = re.fullmatch(r"obj-(\d+)-(\d+)(?:-topup\d+)?", set_id)
    if not m:
        raise SystemExit(f"{set_id}: not an objective set")
    return f"{m.group(1)}.{m.group(2)}"


def questions(pack: str) -> list[dict]:
    """Every sound question of a pack, in a stable order, with its source and id."""
    rows = []
    paths = sorted((BUILD / "outputs" / pack).glob("obj-*.json"),
                   key=lambda p: (tuple(int(x) for x in objective_code(p.stem).split(".")), p.stem))
    per_objective: dict[str, int] = {}
    for path in paths:
        record = json.loads(path.read_text(encoding="utf-8"))
        code = objective_code(path.stem)
        # Ids count every question of the objective's sets in order, sound or not, so that a
        # later rejection never renames another question.
        start = per_objective.get(code, 0)
        per_objective[code] = start + len(record["output"]["items"])
        for n, q in cb.sound_questions(record):
            rows.append({
                "source": f"{pack}:{path.stem}:q{n}",
                "id": f"{PREFIX[pack]}-{code.replace('.', '-')}-{letters(start + n)}",
                "objective": code,
                "question": q,
                "batch": record["provenance"]["batch"],
                "model": record["provenance"]["model"],
            })
    return rows


def spread_keys(rows: list[dict]) -> None:
    """Move each key to a position so that the four positions are used evenly. The order comes
    from a hash of the id, so the result is the same on every run."""
    order = sorted(rows, key=lambda r: hashlib.sha256(r["id"].encode()).hexdigest())
    for rank, row in enumerate(order):
        q = row["question"]
        key, target = q["correct_index"], rank % 4
        options = list(q["options"])
        verify = dict(q["verify"]) if q.get("verify") else None
        options[key], options[target] = options[target], options[key]
        if verify:
            values = list(verify["options"])
            values[key], values[target] = values[target], values[key]
            verify["options"] = values
        # misconceptions name the wrong options in order; keep them with their options.
        wrong = [i for i in range(len(q["options"])) if i != key]
        notes = dict(zip(wrong, q["misconceptions"]))
        moved = {(target if i == key else key if i == target else i): note for i, note in notes.items()}
        row["options"] = options
        row["key"] = target
        row["verify_values"] = verify
        row["misconceptions"] = [moved[i] for i in range(len(options)) if i != target]


def exact(text: str) -> str:
    """Decimals as exact fractions (0.2 as Rational(2,10)), so 0.2*140 is 28, not 28.0000000."""
    return re.sub(r"(?<![\w.])(\d+)\.(\d+)(?![\w.])",
                  lambda m: f"Rational({int(m.group(1) + m.group(2))},{10 ** len(m.group(2))})", str(text))


def verify_block(row: dict) -> dict:
    """The held-out checker's form of the question's SymPy check. As in the builder's check, an
    option that is only a number is checked as the number it shows; `round_to` is set when the
    key shows the answer rounded."""
    import sympy

    q, values = row["question"], row["verify_values"]
    if not values:
        return {"conceptual": True, "key_rationale": q["explanation"]}
    options = []
    for shown, value in zip(row["options"], values["options"]):
        number = cb.option_number(shown)
        options.append(str(number) if number is not None else exact(value))
    block = {"expression": exact(values["expression"]), "options": options}
    shown = cb.shown_number(row["options"][row["key"]], str(values["options"][row["key"]]))
    answer = cb._sympy_value(block["expression"])
    if shown is not None and sympy.simplify(answer - shown[0]) != 0:
        block["round_to"] = shown[1]
    return block


def load_reviews() -> dict:
    if not REVIEWS.exists():
        return {}
    data = yaml.safe_load(REVIEWS.read_text(encoding="utf-8")) or {}
    return {r["source"]: r for r in data.get("questions") or []}


def review_block(row: dict, reviews: dict, meta: dict) -> dict:
    r = reviews.get(row["source"])
    if not r:
        return {"review_status": "pending"}
    return {
        "reviewer_kind": "ai",
        "reviewer_model": meta["reviewer_model"],
        "reviewer_ref": f"ai-review:{meta['reviewer_model']}",
        "reviewer_qualification": meta["method"],
        "reviewed_on": str(meta["reviewed_on"]),
        "review_status": "approved" if r["verdict"] == "approved" else "rejected",
        "rights_review_status": "approved",
    }


def item(row: dict, reviews: dict, meta: dict) -> dict:
    q = row["question"]
    out = {
        "id": row["id"],
        "objective": row["objective"],
        "concept_slugs": [q["concept_slug"]],
        "citation": f"College Board CLEP College Mathematics, objective {row['objective']} (alignment only; original item)",
        "interaction_type": "single_choice",
        "prompt": q["prompt"],
        "response_spec": {"options": row["options"]},
        "scoring_spec": {"correct_index": row["key"]},
        "explanation": q["explanation"],
        "difficulty": ho.app_vocab(q["difficulty"], q["cognitive_level"])[0],
        "cognitive_level": ho.app_vocab(q["difficulty"], q["cognitive_level"])[1],
        "verify": verify_block(row),
        "provenance": {"model": row["model"], "batch": row["batch"], "source": row["source"]},
    }
    if reviews:
        out["review"] = review_block(row, reviews, meta)
    return out


def objective_concepts() -> dict[str, list[str]]:
    approved = yaml.safe_load((BUILD / "concept_map.approved.yaml").read_text(encoding="utf-8"))
    return {o["code"]: list(o["concepts"]) for o in approved["objectives"]}


def exam_quota() -> dict[str, int]:
    """Each domain's share of the 60 practice-exam questions, by the blueprint's weights
    (largest remainder)."""
    blueprint = yaml.safe_load((BUILD / "blueprint.approved.yaml").read_text(encoding="utf-8"))
    exact = [(d["code"], EXAM_QUESTIONS * float(d["weight"])) for d in blueprint["domains"]]
    quota = {code: int(x) for code, x in exact}
    for code, _ in sorted(exact, key=lambda e: -(e[1] - int(e[1])))[:EXAM_QUESTIONS - sum(quota.values())]:
        quota[code] += 1
    return quota


def pick_exam(rows: list[dict], approved: set[str], short: dict | None = None) -> list[dict]:
    """The practice exam: each domain's share of 60 by the blueprint's weights (largest
    remainder), taken in turn from the domain's objectives so they are all asked about."""
    domains = yaml.safe_load((BUILD / "blueprint.approved.yaml").read_text(encoding="utf-8"))["domains"]
    quota = exam_quota()
    picked = []
    for d in domains:
        domain = str(d["code"]).split(".")[0]
        by_objective: dict[str, list[dict]] = {}
        for row in rows:
            if row["id"] in approved and row["objective"].split(".")[0] == domain:
                by_objective.setdefault(row["objective"], []).append(row)
        queues = [sorted(v, key=lambda r: hashlib.sha256(r["id"].encode()).hexdigest())
                  for _, v in sorted(by_objective.items(), key=lambda kv: [int(x) for x in kv[0].split(".")])]
        chosen = []
        while len(chosen) < quota[d["code"]] and any(queues):
            for queue in queues:
                if queue and len(chosen) < quota[d["code"]]:
                    chosen.append(queue.pop(0))
        if len(chosen) < quota[d["code"]]:
            if short is None:
                raise SystemExit(f"domain {d['code']}: {len(chosen)} approved exam questions, needs {quota[d['code']]}")
            short[d["code"]] = quota[d["code"]] - len(chosen)
        picked += chosen
    return picked


def not_held_out(check: dict, seen: list[dict]) -> str | None:
    """Why a check is not held out from what learners see (the lessons, practice and the
    practice exam), by the rules of tool/verify_held_out_items.py, or None."""
    manifest = yaml.safe_load((ROOT / MANIFEST).read_text(encoding="utf-8"))
    global _SEEN
    if _SEEN is None:
        lessons = [lesson for d in manifest["domains"] for o in d["objectives"] for lesson in o["lessons"]]
        prompts = {ho._norm(q.get("question_text", "")) for lesson in lessons for q in lesson.get("questions") or []}
        prompts |= {ho._norm(r["question"]["prompt"]) for r in seen}
        math = "\n".join(ho._lesson_text(lesson) for lesson in lessons) + "\n" + "\n".join(
            ho._math_norm(r["question"]["prompt"]) for r in seen)
        words: set = set()
        for lesson in lessons:
            for text in ho._all_strings(lesson):
                words |= ho.shingles(text)
        for r in seen:
            for text in [r["question"]["prompt"], r["question"]["explanation"], *r["question"]["options"]]:
                words |= ho.shingles(text)
        # tool/verify_practice_items.py also looks the other way: a practice expression found
        # anywhere in a check's prompt, even written as plain text ("P(B) = 0.2").
        segs = {seg for r in seen for seg in ho.math_segments(r["question"]["prompt"])}
        _SEEN = (prompts, math, words, segs)
    prompts, math, words, segs = _SEEN
    prompt = check["question"]["prompt"]
    if ho._norm(prompt) in prompts:
        return "repeats a question learners see"
    for seg in ho.math_segments(prompt):
        if seg in math:
            return f"reuses ${seg}$ from what learners see"
    normalized = ho._math_norm(prompt)
    for seg in sorted(segs):
        if seg in normalized:
            return f"contains ${seg}$ from what learners see"
    if not check["question"].get("verify"):
        shared = ho.shingles(prompt) & words
        if shared:
            return f"shares the words '{' '.join(sorted(shared)[0])}' with what learners see"
    return None


_SEEN = None


def render() -> dict[Path, str]:
    reviews = load_reviews()
    meta = (yaml.safe_load(REVIEWS.read_text(encoding="utf-8")) or {}).get("review", {}) if REVIEWS.exists() else {}
    banks = {pack: questions(pack) for pack in PREFIX}
    for rows in banks.values():
        spread_keys(rows)
    header = ("# GENERATED by tool/clep_math_item_banks.py from the accepted Claude batches\n"
              "# (content/builds/clep-college-mathematics/outputs/) and the review in\n"
              "# content/builds/clep-college-mathematics/reviews/items.yaml. Do not edit by hand.\n"
              "#\n")
    practice = {
        "target_slug": "clep-college-mathematics",
        "manifest": MANIFEST,
        "min_practice_per_objective": 10,
        "author_ref": AUTHOR,
        "ai_drafted": True,
        "items": [item(r, reviews, meta) for r in banks["clep_practice"]],
    }
    held_out = {
        "target_slug": "clep-college-mathematics",
        "source_release_id": "college-board-clep-math-2026",
        "manifest": MANIFEST,
        "min_items_per_objective": 6,
        "author_ref": AUTHOR,
        "ai_drafted": True,
        "objective_concepts": objective_concepts(),
        "items": [{**item(r, reviews, meta), "concepts": [r["question"]["concept_slug"]]}
                  for r in banks["clep_check"]],
    }
    approved_exam = {r["id"] for r in banks["clep_exam"]
                     if reviews.get(r["source"], {}).get("verdict") == "approved"}
    exam_short: dict = {}
    exam_rows = pick_exam(banks["clep_exam"], approved_exam, exam_short) if approved_exam else []
    exam = {"questions": [item(r, reviews, meta) for r in exam_rows]}
    # Checks must stay unseen: drop any that overlaps the lessons, the practice or the exam.
    global _SEEN
    _SEEN = None
    kept, dropped = [], []
    for r in banks["clep_check"]:
        why = not_held_out(r, banks["clep_practice"] + exam_rows)
        (dropped if why else kept).append((r, why))
    held_out["items"] = [{**item(r, reviews, meta), "concepts": [r["question"]["concept_slug"]]} for r, _ in kept]
    report = {"exam_short": exam_short,
              "held_out_dropped": [{"id": r["id"], "source": r["source"], "reason": why} for r, why in dropped]}
    dump = lambda data: yaml.safe_dump(data, sort_keys=False, allow_unicode=True, width=100)  # noqa: E731
    return {
        PRACTICE: header + "# Graded practice for CLEP College Mathematics: original questions written by Claude\n"
                           "# Sonnet 5.5 (pack clep_practice), on top of each lesson's own questions. Lesson\n"
                           "# practice only: never reuse one as a held-out check.\n" + dump(practice),
        HELD_OUT: header + "# Held-out checks for CLEP College Mathematics (pack clep_check): learners never see\n"
                           "# them in a lesson or in practice; the diagnostic and readiness use them.\n" + dump(held_out),
        EXAM: header + "# The 60 practice-exam questions (pack clep_exam), by domain weight.\n" + dump(exam),
        DROPPED: header + "# Sound questions left out, and why.\n" + dump(report),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    stale = 0
    for path, text in render().items():
        if args.check:
            current = path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.exists() else ""
            if current != text:
                print(f"{path.relative_to(ROOT)} is out of date: run python tool/clep_math_item_banks.py")
                stale += 1
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8", newline="\n")
            print(f"wrote {path.relative_to(ROOT)}")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
