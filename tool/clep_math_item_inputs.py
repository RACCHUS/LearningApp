"""Write the stage 4 inputs for CLEP College Mathematics: practice, held-out checks, exam candidates.

Claude content builder plan §4 (stages 4 and 7). One request per objective for each pack:

- clep_practice: enough graded practice that the lesson's own questions plus these reach the 10
  per objective of tool/verify_practice_items.py, plus one spare;
- clep_check: 7 held-out checks (6 required by content/held_out/, plus one spare);
- clep_exam: 2 practice-exam candidates; the assembler picks 60 by domain weight.

Every input comes from LearningApp's own files: the concepts as the lesson pack saw them
(inputs/clep_lesson.yaml), a summary of the accepted lesson (its key idea, summary and terms) so
the questions stay inside what was taught, and the questions the learner can see as "already seen":
the lesson's own, and, once the practice batch is back, the accepted practice too. So the checks and
exam candidates are written in a separate run that sees the practice (plan §4: held-out checks never
repeat a practice question). No textbook text is used.

Once a pack's batch has been sent, its inputs file is frozen: it records what was sent (the
ledger holds the same inputs), so it is no longer rewritten or compared with a fresh render.

Top-ups: `--topup N` writes inputs/<pack>_topupN.yaml for objectives still short after keeping
only the sound questions (claude_builder.sound_questions): practice below 10 graded items with
the lesson's questions, checks below 6, or a concept with no check. Each top-up asks for exactly
what is missing, and its "Already seen" list holds every sound question of that objective so far.

    python tool/clep_math_item_inputs.py             # write the inputs of packs not yet sent
    python tool/clep_math_item_inputs.py --check     # fail if one of those is out of date
    python tool/clep_math_item_inputs.py --topup 1   # write the top-up inputs
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tool"))
import claude_builder as cb  # noqa: E402

BUILD = ROOT / "content/builds/clep-college-mathematics"
GRADED_PER_OBJECTIVE = 10  # tool/verify_practice_items.py min_practice_per_objective
SPARE = 1
CHECKS_PER_OBJECTIVE = 6 + SPARE  # content/held_out/ min_items_per_objective
EXAM_PER_OBJECTIVE = 2
PACKS = ("clep_practice", "clep_check", "clep_exam")


def lesson_summary(output: dict) -> str:
    by_kind = {}
    for section in output["sections"]:
        by_kind.setdefault(section["kind"], []).append(section["text"].strip())
    terms = "\n".join(f"- {t['term']}: {t['definition']}" for t in output["terms"])
    return (f"Key idea: {' '.join(by_kind.get('key_idea', []))}\n\n"
            f"Summary:\n{chr(10).join(by_kind.get('summary', []))}\n\nTerms:\n{terms}")


def one_line(text: str) -> str:
    return " ".join(str(text).split())


def accepted_prompts(pack: str, item_id: str) -> list[str]:
    path = BUILD / "outputs" / pack / f"{item_id}.json"
    if not path.exists():
        return []
    record = json.loads(path.read_text(encoding="utf-8"))
    return [q["prompt"] for q in record["output"]["items"]] if record.get("status") == "accepted" else []


def sound(pack: str, objective_id: str) -> list[dict]:
    """Every sound question for an objective: its set and any top-ups (<id>-topupN), less any
    the assembler left out (content/builds/.../dropped.yaml: a check that overlaps what
    learners see) and any the review did not approve (reviews/items.yaml)."""
    dropped_path = BUILD / "dropped.yaml"
    dropped = {r["source"] for r in (yaml.safe_load(dropped_path.read_text(encoding="utf-8")) or {}).get(
        "held_out_dropped") or []} if dropped_path.exists() else set()
    reviews_path = BUILD / "reviews/items.yaml"
    if reviews_path.exists():
        dropped |= {r["source"] for r in (yaml.safe_load(reviews_path.read_text(encoding="utf-8")) or {}).get(
            "questions") or [] if r["verdict"] != "approved"}
    out = []
    for path in sorted((BUILD / "outputs" / pack).glob(f"{objective_id}*.json")):
        stem = path.stem
        if stem == objective_id or stem.startswith(f"{objective_id}-topup"):
            out += [q for n, q in cb.sound_questions(json.loads(path.read_text(encoding="utf-8")))
                    if f"{pack}:{stem}:q{n}" not in dropped]
    return out


def seen_math(objective_id: str, prompts: list[str]) -> list[str]:
    """The longer expressions learners meet for this objective (its lesson and the given
    questions), which a check may not reuse (tool/verify_held_out_items.py)."""
    import verify_held_out_items as ho

    manifest = yaml.safe_load((ROOT / "content/clep_college_mathematics.yaml").read_text(encoding="utf-8"))
    code = objective_id[4:].replace("-", ".")
    lessons = [lesson for d in manifest["domains"] for o in d["objectives"] if o["code"] == code
               for lesson in o["lessons"]]
    segs: list[str] = []
    for text in [ho._lesson_text(lesson) for lesson in lessons] + prompts:
        for seg in re.findall(r"(?<!\\)\$((?:\\\$|[^$])+?)(?<!\\)\$", text):
            if ho.math_segments(f"${seg}$") and seg not in segs:
                segs.append(seg)
    return segs


def sent(pack: str) -> bool:
    ledger = cb.load_ledger(BUILD)
    return any(e["pack"] == pack and e.get("status") != "pending" for e in ledger["items"].values())


# Top-ups ask again where earlier sets failed; the commonest repeat failure was two options of
# equal value written differently (10\\times10^5 next to 1\\times10^6).
DISTINCT_VALUES = ("\n\nEvery option must have a different value: no wrong option may equal the key or another "
                   "option when simplified (for example 10\\times10^5 and 1\\times10^6).")


def topups(n: int) -> dict[str, list[dict]]:
    lesson_inputs = yaml.safe_load((BUILD / "inputs/clep_lesson.yaml").read_text(encoding="utf-8"))["items"]
    base = {p: {i["id"]: i["inputs"] for i in yaml.safe_load(
        (BUILD / "inputs" / f"{p}.yaml").read_text(encoding="utf-8"))["items"]} for p in ("clep_practice", "clep_check")}
    out: dict[str, list[dict]] = {"clep_practice": [], "clep_check": [], "clep_exam": []}
    base["clep_exam"] = {i["id"]: i["inputs"] for i in yaml.safe_load(
        (BUILD / "inputs/clep_exam.yaml").read_text(encoding="utf-8"))["items"]}
    dropped_path = BUILD / "dropped.yaml"
    exam_short = dict(((yaml.safe_load(dropped_path.read_text(encoding="utf-8")) or {}).get("exam_short") or {})
                      if dropped_path.exists() else {})
    for item in lesson_inputs:
        oid = item["id"]
        lesson = json.loads((BUILD / "outputs/clep_lesson" / f"{oid}.json").read_text(encoding="utf-8"))["output"]
        practice, checks = sound("clep_practice", oid), sound("clep_check", oid)
        concept_lines = list(item["inputs"]["concepts"])
        slugs = [re.match(r"- ([a-z0-9-]+):", line).group(1) for line in concept_lines]
        seen_practice = [q["prompt"] for q in lesson["questions"]] + [q["prompt"] for q in practice]
        short = GRADED_PER_OBJECTIVE - len(lesson["questions"]) - len(practice)
        if short > 0:
            out["clep_practice"].append({"id": f"{oid}-topup{n}", "inputs": {
                **base["clep_practice"][oid], "count": str(short),
                "avoid": "\n".join(f"- {one_line(p)}" for p in seen_practice) + DISTINCT_VALUES}})
        covered = {s: sum(q["concept_slug"] == s for q in checks) for s in slugs}
        missing = [s for s in slugs if not covered[s]]
        short = max(CHECKS_PER_OBJECTIVE - 1 - len(checks), len(missing))
        if short > 0:
            # Ask about the concepts with fewest checks; the check pack wants each given concept asked.
            chosen = sorted(slugs, key=lambda s: (covered[s], slugs.index(s)))[:short]
            seen = seen_practice + [q["prompt"] for q in checks]
            math = seen_math(oid, seen)
            out["clep_check"].append({"id": f"{oid}-topup{n}", "inputs": {
                **base["clep_check"][oid], "count": str(short),
                "concepts": [line for line, s in zip(concept_lines, slugs) if s in chosen],
                "avoid": "\n".join(f"- {one_line(p)}" for p in seen)
                + ("\n\nExpressions from the lesson and these questions; a check must not use any of them, "
                   "and must not repeat their wording:\n" + "\n".join(f"- ${m}$" for m in math) if math else "")
                + DISTINCT_VALUES}})
    # Practice-exam domains short of their quota: one more candidate (with a spare) from each of
    # the domain's objectives with the fewest approved, until the shortfall plus one is asked for.
    for domain, missing in sorted(exam_short.items()):
        prefix = f"obj-{str(domain).split('.')[0]}-"
        ids = [i["id"] for i in lesson_inputs if i["id"].startswith(prefix)]
        ids = sorted(ids, key=lambda oid: len(sound("clep_exam", oid)))  # stable: outline order breaks ties
        for oid in ids[:int(missing) + 1]:
            seen = [q["prompt"] for q in json.loads((BUILD / "outputs/clep_lesson" / f"{oid}.json").read_text(
                encoding="utf-8"))["output"]["questions"]]
            seen += [q["prompt"] for q in sound("clep_practice", oid) + sound("clep_exam", oid)]
            out["clep_exam"].append({"id": f"{oid}-topup{n}", "inputs": {
                **base["clep_exam"][oid], "count": "1",
                "avoid": "\n".join(f"- {one_line(p)}" for p in seen) + DISTINCT_VALUES}})
    return out


def build_items() -> dict[str, list[dict]]:
    lesson_inputs = yaml.safe_load((BUILD / "inputs/clep_lesson.yaml").read_text(encoding="utf-8"))["items"]
    out: dict[str, list[dict]] = {p: [] for p in PACKS}
    for item in lesson_inputs:
        record = json.loads((BUILD / "outputs/clep_lesson" / f"{item['id']}.json").read_text(encoding="utf-8"))
        if record.get("status") != "accepted":
            raise SystemExit(f"{item['id']}: the lesson is not accepted")
        lesson = record["output"]
        prompts = [q["prompt"] for q in lesson["questions"]]
        later = prompts + accepted_prompts("clep_practice", item["id"])
        seen = "\n".join(f"- {one_line(p)}" for p in prompts)
        seen_later = "\n".join(f"- {one_line(p)}" for p in later)
        common = {
            "course": item["inputs"]["course"],
            "objective": item["inputs"]["objective"],
            "concepts": item["inputs"]["concepts"],
            "lesson": lesson_summary(lesson),
        }
        counts = {
            "clep_practice": GRADED_PER_OBJECTIVE - len(lesson["questions"]) + SPARE,
            "clep_check": CHECKS_PER_OBJECTIVE,
            "clep_exam": EXAM_PER_OBJECTIVE,
        }
        for pack in PACKS:
            avoid = seen if pack == "clep_practice" else seen_later
            out[pack].append({"id": item["id"], "inputs": {**common, "avoid": avoid, "count": str(counts[pack])}})
    return out


HEADER = """# GENERATED by tool/clep_math_item_inputs.py from the accepted lessons and
# inputs/clep_lesson.yaml. Do not edit by hand.
"""


def render() -> dict[str, str]:
    return {pack: HEADER + yaml.safe_dump({"items": items}, sort_keys=False, allow_unicode=True, width=100)
            for pack, items in build_items().items()}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if an inputs file is out of date")
    parser.add_argument("--topup", type=int, help="write top-up inputs number N")
    args = parser.parse_args()
    if args.topup:
        for pack, items in topups(args.topup).items():
            if not items:
                continue
            path = BUILD / "inputs" / f"{pack}_topup{args.topup}.yaml"
            path.write_text(f"# GENERATED by tool/clep_math_item_inputs.py --topup {args.topup}: what is still missing\n"
                            "# after keeping only the sound questions. Do not edit by hand.\n"
                            + yaml.safe_dump({"items": items}, sort_keys=False, allow_unicode=True, width=100),
                            encoding="utf-8", newline="\n")
            print(f"wrote {path.relative_to(ROOT)}: " + ", ".join(f"{i['id']} x{i['inputs']['count']}" for i in items))
        return 0
    stale = 0
    for pack, text in render().items():
        if sent(pack):
            continue  # frozen: the ledger records what was sent
        path = BUILD / "inputs" / f"{pack}.yaml"
        if args.check:
            current = path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.exists() else ""
            if current != text:
                print(f"{path.relative_to(ROOT)} is out of date: run python tool/clep_math_item_inputs.py")
                stale += 1
        else:
            path.write_text(text, encoding="utf-8", newline="\n")
            print(f"wrote {path.relative_to(ROOT)}")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
