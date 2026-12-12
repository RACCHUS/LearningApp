"""Build a course with the Claude content builder: inputs, banks, manifest, gaps and review.

Claude content builder plan (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §4). Everything a course
needs that is not in its approved build files is in content/builds/<slug>/course.yaml; this tool
is the same for every course. Read docs/content_intelligence/CONTENT_BUILDER_ISSUES.md before
changing it, and add an entry there with every change.

Commands (no model is called; Claude batches go through tool/claude_builder.py and the
owner-approved workflow):

    inputs          the stage 4/7 inputs per objective: practice, held-out checks, exam candidates.
                    One request per objective per pack. "Already seen" holds the lesson's own
                    questions (and, for checks and exam candidates, the accepted practice), so held-
                    out checks never repeat what learners see. Once a pack's batch is sent its inputs
                    file is frozen (the ledger holds what was sent).
    inputs --topup N
                    what is still missing after keeping only the sound, approved questions, asked for
                    with spares (TOPUP_FACTOR) so one round usually does it (issues B2).
    gaps            every shortfall in one report: graded practice, held-out checks, concepts with no
                    check, exam domains, questions waiting for review. Run it before rendering any
                    request.
    review-packet   every sound question with no review yet, written without its key for a blind
                    reviewer (a Claude Code subagent, $0), plus a separate keys file and the reviewer
                    prompt (issues E1).
    review-record   add a blind review to reviews/items.yaml: a question is approved when the reviewer's
                    answer is the key and nothing is flagged; anything else is listed for the session to
                    settle (never rejected or approved silently).
    banks           assemble the practice bank, the held-out bank and the practice exam from the sound,
                    reviewed questions (stable ids, keys spread over the four positions, checks that
                    overlap what learners see are dropped and listed in dropped.yaml).
    manifest        assemble content/<slug>.yaml from the approved blueprint and concept map, the
                    accepted lessons, the approved practice and the practice exam.

    python tool/course_builder.py inputs --course clep-college-mathematics [--check | --topup N]
    python tool/course_builder.py gaps --course clep-college-mathematics
    python tool/course_builder.py review-packet --course clep-college-mathematics --out DIR
    python tool/course_builder.py review-record --course clep-college-mathematics --packet DIR/review
    python tool/course_builder.py banks [--course SLUG] [--check]
    python tool/course_builder.py manifest [--course SLUG] [--check]

Without --course, inputs/banks/manifest run for every content/builds/*/course.yaml.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tool"))
import claude_builder as cb  # noqa: E402
import verify_held_out_items as ho  # noqa: E402

BUILDS = ROOT / "content/builds"
# Top-ups ask for this many times what is missing (rounded up): sets come back with a bad question
# or two, and each extra round costs an owner yes, a PR and a merge (issues B2).
TOPUP_FACTOR = 1.5


def load_yaml(path: Path):
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def dump(data) -> str:
    return yaml.safe_dump(data, sort_keys=False, allow_unicode=True, width=100)


class Course:
    """One course's build: its course.yaml and the paths and names derived from it."""

    def __init__(self, slug: str):
        self.build = BUILDS / slug
        path = self.build / "course.yaml"
        if not path.exists():
            raise SystemExit(f"{path.relative_to(ROOT)} not found: every built course needs one")
        self.cfg = load_yaml(path)
        if self.cfg["slug"] != slug:
            raise SystemExit(f"{path.relative_to(ROOT)}: slug is {self.cfg['slug']}, not {slug}")
        self.slug = slug
        self.manifest_rel = self.cfg["manifest"]
        self.manifest_path = ROOT / self.manifest_rel
        self.practice_path = ROOT / self.cfg["practice"]
        self.held_out_path = ROOT / self.cfg["held_out"]
        self.exam_path = self.build / "exam.yaml"
        self.reviews_path = self.build / "reviews/items.yaml"
        self.dropped_path = self.build / "dropped.yaml"
        self.packs = self.cfg["packs"]
        self.ids = self.cfg["ids"]
        self.counts = self.cfg["counts"]
        self.cite = self.cfg["cite"]

    def pack(self, kind: str) -> str:
        return self.packs[kind]

    def item_packs(self) -> tuple[str, str, str]:
        return self.packs["practice"], self.packs["check"], self.packs["exam"]

    def rel(self, path: Path) -> str:
        return path.relative_to(ROOT).as_posix()


def all_courses() -> list[Course]:
    return [Course(p.parent.name) for p in sorted(BUILDS.glob("*/course.yaml"))]


def objective_code(set_id: str) -> str:
    m = re.fullmatch(r"obj-(\d+)-(\d+)(?:-topup\d+)?", set_id)
    if not m:
        raise SystemExit(f"{set_id}: not an objective set")
    return f"{m.group(1)}.{m.group(2)}"


def write_or_check(files: dict[Path, str], check: bool, command: str) -> int:
    stale = 0
    for path, text in files.items():
        if check:
            current = path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.exists() else ""
            if current != text:
                print(f"{path.relative_to(ROOT).as_posix()} is out of date: run python tool/course_builder.py {command}")
                stale += 1
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8", newline="\n")
            print(f"wrote {path.relative_to(ROOT).as_posix()}")
    return 1 if stale else 0


# --------------------------------------------------------------------------- review state

def load_reviews(course: Course) -> dict:
    if not course.reviews_path.exists():
        return {}
    data = load_yaml(course.reviews_path) or {}
    return {r["source"]: r for r in data.get("questions") or []}


def left_out(course: Course) -> set[str]:
    """Sources the banks left out (a check overlapping what learners see) or the review did not
    approve."""
    out: set[str] = set()
    if course.dropped_path.exists():
        out |= {r["source"] for r in (load_yaml(course.dropped_path) or {}).get("held_out_dropped") or []}
    out |= {s for s, r in load_reviews(course).items() if r["verdict"] != "approved"}
    return out


def sound(course: Course, pack: str, objective_id: str, exclude: set[str] | None = None) -> list[dict]:
    """Every sound question for an objective: its set and any top-ups (<id>-topupN), less any
    the assembler left out and any the review did not approve."""
    dropped = left_out(course) if exclude is None else exclude
    out = []
    for path in sorted((course.build / "outputs" / pack).glob(f"{objective_id}*.json")):
        stem = path.stem
        if stem == objective_id or stem.startswith(f"{objective_id}-topup"):
            out += [q for n, q in cb.sound_questions(json.loads(path.read_text(encoding="utf-8")))
                    if f"{pack}:{stem}:q{n}" not in dropped]
    return out


# --------------------------------------------------------------------------- inputs

def lesson_summary(output: dict) -> str:
    by_kind = {}
    for section in output["sections"]:
        by_kind.setdefault(section["kind"], []).append(section["text"].strip())
    terms = "\n".join(f"- {t['term']}: {t['definition']}" for t in output["terms"])
    return (f"Key idea: {' '.join(by_kind.get('key_idea', []))}\n\n"
            f"Summary:\n{chr(10).join(by_kind.get('summary', []))}\n\nTerms:\n{terms}")


def one_line(text: str) -> str:
    return " ".join(str(text).split())


def accepted_prompts(course: Course, pack: str, item_id: str) -> list[str]:
    path = course.build / "outputs" / pack / f"{item_id}.json"
    if not path.exists():
        return []
    record = json.loads(path.read_text(encoding="utf-8"))
    return [q["prompt"] for q in record["output"]["items"]] if record.get("status") == "accepted" else []


def seen_math(course: Course, objective_id: str, prompts: list[str]) -> list[str]:
    """The longer expressions learners meet for this objective (its lesson and the given
    questions), which a check may not reuse (tool/verify_held_out_items.py)."""
    manifest = load_yaml(course.manifest_path)
    code = objective_id[4:].replace("-", ".")
    lessons = [lesson for d in manifest["domains"] for o in d["objectives"] if o["code"] == code
               for lesson in o["lessons"]]
    segs: list[str] = []
    for text in [ho._lesson_text(lesson) for lesson in lessons] + prompts:
        for seg in re.findall(r"(?<!\\)\$((?:\\\$|[^$])+?)(?<!\\)\$", text):
            if ho.math_segments(f"${seg}$") and seg not in segs:
                segs.append(seg)
    return segs


def sent(course: Course, pack: str) -> bool:
    ledger = cb.load_ledger(course.build)
    return any(e["pack"] == pack and e.get("status") != "pending" for e in ledger["items"].values())


# Top-ups ask again where earlier sets failed; the commonest repeat failure was two options of
# equal value written differently (issues A7).
DISTINCT_VALUES = ("\n\nEvery option must have a different value: no wrong option may equal the key or another "
                   "option when simplified (for example 10\\times10^5 and 1\\times10^6).")


# Held-out checks are dropped when they share a run of 8 words with the lesson (the lesson's own
# definition sentence, "a graph is symmetric about the x axis", is the usual culprit), which was
# only found after the batch was paid for and reviewed (issues C6).
NEW_WORDING = ("\n\nWord every question freshly: never reuse a run of 8 or more words from the lesson, "
               "including its definition sentences. For example, write \"the graph has x-axis symmetry\" "
               "or \"the graph is its own mirror image across the x-axis\", not \"a graph is symmetric "
               "about the x-axis\".")


def lesson_output(course: Course, objective_id: str) -> dict:
    return json.loads((course.build / "outputs" / course.pack("lesson") / f"{objective_id}.json").read_text(
        encoding="utf-8"))["output"]


def lesson_inputs(course: Course) -> list[dict]:
    return load_yaml(course.build / "inputs" / f"{course.pack('lesson')}.yaml")["items"]


def with_spares(short: int) -> int:
    return math.ceil(short * TOPUP_FACTOR)


def shortfalls(course: Course) -> list[dict]:
    """Per objective: how many graded practice and held-out checks are still missing, and which
    concepts have no check (after keeping only sound, approved questions)."""
    practice_pack, check_pack, _ = course.item_packs()
    exclude = left_out(course)
    out = []
    for item in lesson_inputs(course):
        oid = item["id"]
        lesson = lesson_output(course, oid)
        practice, checks = sound(course, practice_pack, oid, exclude), sound(course, check_pack, oid, exclude)
        concept_lines = list(item["inputs"]["concepts"])
        slugs = [re.match(r"- ([a-z0-9-]+):", line).group(1) for line in concept_lines]
        covered = {s: sum(q["concept_slug"] == s for q in checks) for s in slugs}
        out.append({
            "id": oid, "lesson": lesson, "item": item, "practice": practice, "checks": checks,
            "concept_lines": concept_lines, "slugs": slugs, "covered": covered,
            "practice_short": course.counts["graded_per_objective"] - len(lesson["questions"]) - len(practice),
            "checks_short": course.counts["checks_per_objective"] - len(checks),
            "uncovered": [s for s in slugs if not covered[s]],
        })
    return out


def topups(course: Course, n: int) -> dict[str, list[dict]]:
    practice_pack, check_pack, exam_pack = course.item_packs()
    base = {p: {i["id"]: i["inputs"] for i in load_yaml(course.build / "inputs" / f"{p}.yaml")["items"]}
            for p in course.item_packs()}
    out: dict[str, list[dict]] = {p: [] for p in course.item_packs()}
    exam_short = dict(((load_yaml(course.dropped_path) or {}).get("exam_short") or {})
                      if course.dropped_path.exists() else {})
    for row in shortfalls(course):
        oid = row["id"]
        seen_practice = [q["prompt"] for q in row["lesson"]["questions"]] + [q["prompt"] for q in row["practice"]]
        if row["practice_short"] > 0:
            out[practice_pack].append({"id": f"{oid}-topup{n}", "inputs": {
                **base[practice_pack][oid], "count": str(with_spares(row["practice_short"])),
                "avoid": "\n".join(f"- {one_line(p)}" for p in seen_practice) + DISTINCT_VALUES}})
        slugs, covered = row["slugs"], row["covered"]
        if row["checks_short"] > 0:
            # Ask about the concepts with fewest checks; the check pack wants each given concept asked.
            short = max(with_spares(row["checks_short"]), len(row["uncovered"]))
            chosen = sorted(slugs, key=lambda s: (covered[s], slugs.index(s)))[:short]
        else:
            # Enough checks, but a concept has none: ask only about those concepts, with spares.
            short = with_spares(len(row["uncovered"])) if row["uncovered"] else 0
            chosen = list(row["uncovered"])
        if short > 0:
            seen = seen_practice + [q["prompt"] for q in row["checks"]]
            found = seen_math(course, oid, seen)
            out[check_pack].append({"id": f"{oid}-topup{n}", "inputs": {
                **base[check_pack][oid], "count": str(short),
                "concepts": [line for line, s in zip(row["concept_lines"], slugs) if s in chosen],
                "avoid": "\n".join(f"- {one_line(p)}" for p in seen)
                + ("\n\nExpressions from the lesson and these questions; a check must not use any of them, "
                   "and must not repeat their wording:\n" + "\n".join(f"- ${m}$" for m in found) if found else "")
                + DISTINCT_VALUES + NEW_WORDING}})
    # Practice-exam domains short of their quota: one more candidate from each of the domain's
    # objectives with the fewest approved, until the shortfall (with spares) is asked for.
    ids_all = [i["id"] for i in lesson_inputs(course)]
    for domain, missing in sorted(exam_short.items()):
        prefix = f"obj-{str(domain).split('.')[0]}-"
        ids = sorted([i for i in ids_all if i.startswith(prefix)], key=lambda oid: len(sound(course, exam_pack, oid)))
        for oid in ids[:with_spares(int(missing))]:
            seen = [q["prompt"] for q in lesson_output(course, oid)["questions"]]
            seen += [q["prompt"] for q in sound(course, practice_pack, oid) + sound(course, exam_pack, oid)]
            out[exam_pack].append({"id": f"{oid}-topup{n}", "inputs": {
                **base[exam_pack][oid], "count": "1",
                "avoid": "\n".join(f"- {one_line(p)}" for p in seen) + DISTINCT_VALUES}})
    return out


def build_inputs(course: Course) -> dict[str, list[dict]]:
    practice_pack, check_pack, exam_pack = course.item_packs()
    spare = course.counts["spare"]
    out: dict[str, list[dict]] = {p: [] for p in course.item_packs()}
    for item in lesson_inputs(course):
        record = json.loads((course.build / "outputs" / course.pack("lesson") / f"{item['id']}.json").read_text(
            encoding="utf-8"))
        if record.get("status") != "accepted":
            raise SystemExit(f"{item['id']}: the lesson is not accepted")
        lesson = record["output"]
        prompts = [q["prompt"] for q in lesson["questions"]]
        later = prompts + accepted_prompts(course, practice_pack, item["id"])
        seen = "\n".join(f"- {one_line(p)}" for p in prompts)
        seen_later = "\n".join(f"- {one_line(p)}" for p in later)
        common = {
            "course": item["inputs"]["course"],
            "objective": item["inputs"]["objective"],
            "concepts": item["inputs"]["concepts"],
            "lesson": lesson_summary(lesson),
        }
        counts = {
            practice_pack: course.counts["graded_per_objective"] - len(lesson["questions"]) + spare,
            check_pack: course.counts["checks_per_objective"] + spare,
            exam_pack: course.counts["exam_per_objective"],
        }
        for pack in course.item_packs():
            avoid = seen if pack == practice_pack else seen_later
            out[pack].append({"id": item["id"], "inputs": {**common, "avoid": avoid, "count": str(counts[pack])}})
    return out


INPUTS_HEADER = """# GENERATED by tool/course_builder.py inputs from the accepted lessons and
# the lesson pack's inputs. Do not edit by hand.
"""


def render_inputs(course: Course) -> dict[str, str]:
    return {pack: INPUTS_HEADER + dump({"items": items}) for pack, items in build_inputs(course).items()}


def cmd_inputs(course: Course, check: bool, topup: int | None) -> int:
    if topup:
        for pack, items in topups(course, topup).items():
            if not items:
                continue
            path = course.build / "inputs" / f"{pack}_topup{topup}.yaml"
            path.write_text(f"# GENERATED by tool/course_builder.py inputs --topup {topup}: what is still missing\n"
                            "# after keeping only the sound questions. Do not edit by hand.\n" + dump({"items": items}),
                            encoding="utf-8", newline="\n")
            print(f"wrote {course.rel(path)}: " + ", ".join(f"{i['id']} x{i['inputs']['count']}" for i in items))
        return 0
    files = {course.build / "inputs" / f"{pack}.yaml": text
             for pack, text in render_inputs(course).items() if not sent(course, pack)}
    return write_or_check(files, check, f"inputs --course {course.slug}")


# --------------------------------------------------------------------------- gaps

def cmd_gaps(course: Course) -> int:
    """Print every shortfall; exit 1 if anything is missing."""
    rows = shortfalls(course)
    reviews = load_reviews(course)
    missing = 0
    lines = []
    for row in rows:
        problems = []
        if row["practice_short"] > 0:
            problems.append(f"practice -{row['practice_short']}")
        if row["checks_short"] > 0:
            problems.append(f"checks -{row['checks_short']}")
        if row["uncovered"]:
            problems.append("no check on " + ", ".join(row["uncovered"]))
        if problems:
            missing += 1
            lines.append(f"  {row['id']}: " + "; ".join(problems))
    exam_short = ((load_yaml(course.dropped_path) or {}).get("exam_short") or {}) if course.dropped_path.exists() else {}
    unreviewed = sum(1 for pack in course.item_packs()
                     for path in (course.build / "outputs" / pack).glob("obj-*.json")
                     for n, _ in cb.sound_questions(json.loads(path.read_text(encoding="utf-8")))
                     if f"{pack}:{path.stem}:q{n}" not in reviews)
    print(f"{course.slug}: {len(rows)} objectives")
    print("\n".join(lines) if lines else "  every objective has its practice, checks and concept coverage")
    if exam_short:
        print("  practice exam short: " + ", ".join(f"domain {d} -{n}" for d, n in sorted(exam_short.items())))
    print(f"  sound questions with no review yet: {unreviewed}"
          + (" (run review-packet, then banks)" if unreviewed else ""))
    if missing or exam_short or unreviewed:
        print("  next: review what is waiting, rebuild the banks, then inputs --topup N for the rest")
        return 1
    return 0


# --------------------------------------------------------------------------- review

REVIEW_PROMPT = """You are a blind reviewer of multiple-choice questions for {title} (adult learners). The
answer keys are deliberately withheld.

Input: {packet}, a JSON list of {{source, objective, prompt, options}}. Text uses $...$ for LaTeX math.
Plain "$40" in a sentence (a lone dollar sign followed by digits) is shown as money by the app and is
fine. Do flag markup that would show as typed outside math (e.g. "{{,}}", "\\$", "$$90"), garbled
characters, or stray non-answer words.

For EVERY question: solve it yourself, independently, using Python (sympy or plain arithmetic) via
the Bash tool for anything numeric rather than mental math. Then decide:
- answer_index: the 0-based index of the single correct option; -1 if none or more than one is correct.
- flags: any of "none_correct", "multiple_correct", "ambiguous", "unclear", "rendering", "level". Empty if fine.
- note: one short line (the key computation, and the reason for any flag).

Write {review} as a JSON list of {{source, answer_index, flags, note}}, one per input question, in the
same order. Do not read any other file in that folder (in particular not the keys file). Reply with
the count reviewed and the sources you flagged."""


def cmd_review_packet(course: Course, out: Path) -> int:
    reviews = load_reviews(course)
    packet, keys = [], {}
    for pack in course.item_packs():
        for path in sorted((course.build / "outputs" / pack).glob("obj-*.json")):
            for n, q in cb.sound_questions(json.loads(path.read_text(encoding="utf-8"))):
                source = f"{pack}:{path.stem}:q{n}"
                if source in reviews:
                    continue
                packet.append({"source": source, "objective": objective_code(path.stem),
                               "prompt": q["prompt"], "options": q["options"]})
                keys[source] = {"key": q["correct_index"]}
    if not packet:
        print("every sound question has a review")
        return 0
    out.mkdir(parents=True, exist_ok=True)
    (out / "review.json").write_text(json.dumps(packet, indent=1, ensure_ascii=False), encoding="utf-8")
    (out / "keys.json").write_text(json.dumps(keys, indent=1), encoding="utf-8")
    prompt = REVIEW_PROMPT.format(title=course.cfg["title"], packet=(out / "review.json").as_posix(),
                                  review=(out / "review_result.json").as_posix())
    (out / "reviewer_prompt.txt").write_text(prompt, encoding="utf-8")
    print(f"{len(packet)} questions to review: {(out / 'review.json').as_posix()}")
    print(f"give a reviewer subagent (a model other than the author) {(out / 'reviewer_prompt.txt').as_posix()}")
    print(f"then: python tool/course_builder.py review-record --course {course.slug} --packet {(out / 'review').as_posix()}")
    return 0


def cmd_review_record(course: Course, packet: Path) -> int:
    """Approve agreements; list disagreements and flags for the session to settle by hand in
    reviews/items.yaml (verdict approved or rejected, with a note)."""
    folder = packet.parent
    keys = json.loads((folder / "keys.json").read_text(encoding="utf-8"))
    result = {r["source"]: r for r in json.loads((folder / "review_result.json").read_text(encoding="utf-8"))}
    if set(result) != set(keys):
        raise SystemExit(f"the review covers {len(result)} questions, the packet {len(keys)}")
    doc = load_yaml(course.reviews_path) if course.reviews_path.exists() else {"review": {}, "questions": []}
    have = {q["source"] for q in doc["questions"]}
    added, settle = 0, []
    for source, key in keys.items():
        r = result[source]
        if source in have:
            continue
        if r["answer_index"] == key["key"] and not r["flags"]:
            doc["questions"].append({"source": source, "verdict": "approved",
                                     "reviewer_answer_index": r["answer_index"], "reviewer_flags": [],
                                     "blind_answer_index_original_order": None, "note": r["note"]})
            added += 1
        else:
            settle.append(f"  {source}: key {key['key']}, reviewer {r['answer_index']} {r['flags']} - {r['note']}")
    course.reviews_path.parent.mkdir(parents=True, exist_ok=True)
    course.reviews_path.write_text(
        f"# Review of every {course.cfg['title']} practice, check and exam question (D-16). "
        "See tool/course_builder.py.\n" + yaml.safe_dump(doc, sort_keys=False, allow_unicode=True, width=110),
        encoding="utf-8", newline="\n")
    print(f"approved {added}; to settle by hand: {len(settle)}")
    if settle:
        print("\n".join(settle))
    return 1 if settle else 0


# --------------------------------------------------------------------------- banks

def letters(n: int) -> str:
    """a..z, then aa, ab, ..."""
    out = ""
    n += 1
    while n:
        n, r = divmod(n - 1, 26)
        out = chr(97 + r) + out
    return out


def questions(course: Course, pack: str, prefix: str) -> list[dict]:
    """Every sound question of a pack, in a stable order, with its source and id."""
    rows = []
    paths = sorted((course.build / "outputs" / pack).glob("obj-*.json"),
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
                "id": f"{prefix}-{code.replace('.', '-')}-{letters(start + n)}",
                "objective": code,
                "question": q,
                "batch": record["provenance"]["batch"],
                "model": record["provenance"]["model"],
            })
    return rows


def spread_keys(rows: list[dict], locked: dict[str, int] | None = None) -> dict[str, int]:
    """Move each key to a position so that the four positions are used evenly (issues A10).

    A question keeps the position it was given the first time (``locked``, from
    key_positions.json): adding or dropping other questions must never reorder the options of a
    question learners may already have seen (issues D5). A new question takes the position used
    least so far, ties broken by a hash of its id. Returns every question's position."""
    locked = dict(locked or {})
    counts = [0, 0, 0, 0]
    for row in rows:
        if row["id"] in locked:
            counts[locked[row["id"]]] += 1
    positions: dict[str, int] = {}
    for row in sorted(rows, key=lambda r: hashlib.sha256(r["id"].encode()).hexdigest()):
        if row["id"] in locked:
            positions[row["id"]] = locked[row["id"]]
        else:
            digest = hashlib.sha256(row["id"].encode()).digest()
            positions[row["id"]] = min(range(4), key=lambda p: (counts[p], digest[p]))
            counts[positions[row["id"]]] += 1
    for row in rows:
        q = row["question"]
        key, target = q["correct_index"], positions[row["id"]]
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
    return positions


def exact(text: str) -> str:
    """Decimals as exact fractions (0.2 as Rational(2,10)), so 0.2*140 is 28, not 28.0000000."""
    return re.sub(r"(?<![\w.])(\d+)\.(\d+)(?![\w.])",
                  lambda m: f"Rational({int(m.group(1) + m.group(2))},{10 ** len(m.group(2))})", str(text))


def verify_block(row: dict) -> dict:
    """The held-out checker's form of the question's SymPy check (issues A4)."""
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


def bank_item(course: Course, row: dict, reviews: dict, meta: dict) -> dict:
    q = row["question"]
    difficulty, level = ho.app_vocab(q["difficulty"], q["cognitive_level"])  # issues F1
    out = {
        "id": row["id"],
        "objective": row["objective"],
        "concept_slugs": [q["concept_slug"]],
        "citation": f"{course.cite}, objective {row['objective']} (alignment only; original item)",
        "interaction_type": "single_choice",
        "prompt": q["prompt"],
        "response_spec": {"options": row["options"]},
        "scoring_spec": {"correct_index": row["key"]},
        "explanation": q["explanation"],
        "difficulty": difficulty,
        "cognitive_level": level,
        "verify": verify_block(row),
        "provenance": {"model": row["model"], "batch": row["batch"], "source": row["source"]},
    }
    if reviews:
        out["review"] = review_block(row, reviews, meta)
    return out


def objective_concepts(course: Course) -> dict[str, list[str]]:
    approved = load_yaml(course.build / "concept_map.approved.yaml")
    return {o["code"]: list(o["concepts"]) for o in approved["objectives"]}


def exam_quota(course: Course) -> dict[str, int]:
    """Each domain's share of the practice exam by the blueprint's weights (largest remainder)."""
    total = course.counts["exam_questions"]
    blueprint = load_yaml(course.build / "blueprint.approved.yaml")
    shares = [(d["code"], total * float(d["weight"])) for d in blueprint["domains"]]
    quota = {code: int(x) for code, x in shares}
    for code, _ in sorted(shares, key=lambda e: -(e[1] - int(e[1])))[:total - sum(quota.values())]:
        quota[code] += 1
    return quota


def pick_exam(course: Course, rows: list[dict], approved: set[str], short: dict | None = None) -> list[dict]:
    """The practice exam: each domain's share by the blueprint's weights, taken in turn from the
    domain's objectives so they are all asked about."""
    domains = load_yaml(course.build / "blueprint.approved.yaml")["domains"]
    quota = exam_quota(course)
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


def seen_index(course: Course, seen: list[dict]):
    """What learners see (the lessons, practice and the practice exam), indexed for not_held_out."""
    manifest = load_yaml(course.manifest_path)
    lessons = [lesson for d in manifest["domains"] for o in d["objectives"] for lesson in o["lessons"]]
    prompts = {ho._norm(q.get("question_text", "")) for lesson in lessons for q in lesson.get("questions") or []}
    prompts |= {ho._norm(r["question"]["prompt"]) for r in seen}
    math_text = "\n".join(ho._lesson_text(lesson) for lesson in lessons) + "\n" + "\n".join(
        ho._math_norm(r["question"]["prompt"]) for r in seen)
    words: set = set()
    for lesson in lessons:
        for text in ho._all_strings(lesson):
            words |= ho.shingles(text)
    for r in seen:
        for text in [r["question"]["prompt"], r["question"]["explanation"], *r["question"]["options"]]:
            words |= ho.shingles(text)
    # tool/verify_practice_items.py also looks the other way: a practice expression found
    # anywhere in a check's prompt, even written as plain text ("P(B) = 0.2") (issues C5).
    segs = {seg for r in seen for seg in ho.math_segments(r["question"]["prompt"])}
    return prompts, math_text, words, segs


def not_held_out(check: dict, index) -> str | None:
    """Why a check is not held out from what learners see, by the rules of
    tool/verify_held_out_items.py, or None (issues C1-C5)."""
    prompts, math_text, words, segs = index
    prompt = check["question"]["prompt"]
    if ho._norm(prompt) in prompts:
        return "repeats a question learners see"
    for seg in ho.math_segments(prompt):
        if seg in math_text:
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


def render_banks(course: Course) -> dict[Path, str]:
    reviews = load_reviews(course)
    meta = (load_yaml(course.reviews_path) or {}).get("review", {}) if course.reviews_path.exists() else {}
    practice_pack, check_pack, exam_pack = course.item_packs()
    prefixes = {practice_pack: course.ids["practice"], check_pack: course.ids["check"], exam_pack: course.ids["exam"]}
    banks = {pack: questions(course, pack, prefix) for pack, prefix in prefixes.items()}
    lock_path = course.build / "key_positions.json"
    locked = json.loads(lock_path.read_text(encoding="utf-8")) if lock_path.exists() else {}
    positions = {pack: spread_keys(rows, locked.get(pack)) for pack, rows in banks.items()}
    build_rel = course.rel(course.build)
    header = (f"# GENERATED by tool/course_builder.py banks from the accepted Claude batches\n"
              f"# ({build_rel}/outputs/) and the review in\n"
              f"# {build_rel}/reviews/items.yaml. Do not edit by hand.\n"
              "#\n")
    item = lambda r: bank_item(course, r, reviews, meta)  # noqa: E731
    practice = {
        "target_slug": course.slug,
        "manifest": course.manifest_rel,
        "min_practice_per_objective": course.counts["graded_per_objective"],
        "author_ref": course.cfg["author_ref"],
        "ai_drafted": True,
        "items": [item(r) for r in banks[practice_pack]],
    }
    approved_exam = {r["id"] for r in banks[exam_pack] if reviews.get(r["source"], {}).get("verdict") == "approved"}
    exam_short: dict = {}
    exam_rows = pick_exam(course, banks[exam_pack], approved_exam, exam_short) if approved_exam else []
    exam = {"questions": [item(r) for r in exam_rows]}
    # Checks must stay unseen: drop any that overlaps the lessons, the practice or the exam.
    index = seen_index(course, banks[practice_pack] + exam_rows)
    kept, dropped = [], []
    for r in banks[check_pack]:
        why = not_held_out(r, index)
        (dropped if why else kept).append((r, why))
    held_out = {
        "target_slug": course.slug,
        "source_release_id": course.cfg["source_releases"][0]["id"],
        "manifest": course.manifest_rel,
        "min_items_per_objective": course.counts["checks_per_objective"],
        "author_ref": course.cfg["author_ref"],
        "ai_drafted": True,
        "objective_concepts": objective_concepts(course),
        "items": [{**item(r), "concepts": [r["question"]["concept_slug"]]} for r, _ in kept],
    }
    report = {"exam_short": exam_short,
              "held_out_dropped": [{"id": r["id"], "source": r["source"], "reason": why} for r, why in dropped]}
    title = course.cfg["title"]
    return {
        course.practice_path: header + f"# Graded practice for {title}: original questions written by Claude\n"
                                       f"# Sonnet 5.5 (pack {practice_pack}), on top of each lesson's own questions. Lesson\n"
                                       "# practice only: never reuse one as a held-out check.\n" + dump(practice),
        course.held_out_path: header + f"# Held-out checks for {title} (pack {check_pack}): learners never see\n"
                                       "# them in a lesson or in practice; the diagnostic and readiness use them.\n"
                                       + dump(held_out),
        course.exam_path: header + f"# The {course.counts['exam_questions']} practice-exam questions (pack {exam_pack}), "
                                   "by domain weight.\n" + dump(exam),
        course.dropped_path: header + "# Sound questions left out, and why.\n" + dump(report),
        # Each question's answer position, fixed once given (issues D5). Generated; do not edit.
        lock_path: json.dumps({p: dict(sorted(v.items())) for p, v in sorted(positions.items())}, indent=1) + "\n",
    }


# --------------------------------------------------------------------------- manifest

# What a simulation item carries into the manifest; verify, provenance and review stay in the
# bank files, which the checkers read.
SIM_FIELDS = ("id", "prompt", "interaction_type", "response_spec", "scoring_spec", "explanation",
              "difficulty", "cognitive_level", "citation", "concept_slugs")
# Lesson section kind -> manifest block. Explanations, examples, the real-world case, the table
# and the summary are Markdown; the key idea and the pitfalls are callouts.
CALLOUTS = {"key_idea": "key_concept", "pitfalls": "warning"}
# An explanation that names an option by its place keeps its question in the order Claude wrote it.
POSITIONAL = re.compile(r"(?i)\b(first|second|third|fourth|last)\s+(option|choice)|\boption\s+(one|two|three|four)\b")


def existing_concepts(course: Course) -> dict[str, dict]:
    found: dict[str, dict] = {}
    for rel in course.cfg.get("reused_concepts_from") or []:
        manifest = load_yaml(ROOT / rel)
        for domain in manifest.get("domains") or []:
            for objective in domain.get("objectives") or []:
                for concept in objective.get("concepts") or []:
                    found.setdefault(concept["slug"], concept)
    return found


def lesson_record(course: Course, code: str) -> dict:
    path = course.build / "outputs" / course.pack("lesson") / f"obj-{code.replace('.', '-')}.json"
    record = json.loads(path.read_text(encoding="utf-8"))
    if record.get("status") != "accepted":
        raise SystemExit(f"{path.name}: lesson is {record.get('status')}, not accepted")
    return record


def _book(course: Course, head: str) -> dict:
    for book in course.cfg.get("further_reading") or []:
        if book["match"] in head:
            return book
    raise SystemExit(f"{course.slug}: no further_reading book matches {head!r} in course.yaml")


def citation_for(course: Course, code: str, reference: str) -> str:
    """The objective, then the further-reading sections in short form (no links in the citation)."""
    parts = []
    for ref in reference.split("; "):
        title = ref.split(", Section ", 1)
        if len(title) == 2:
            book = _book(course, title[0])
            section = title[1].split(", http", 1)[0]
            parts.append(f"{book.get('cite_name', book['name'])}, Section {section}")
    return f"{course.cite}, objective {code}; further reading: " + "; ".join(parts)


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


def further_reading_block(course: Course, sort_order: int, reference: str) -> dict:
    """Links to the free textbook sections for this objective (link use only)."""
    lines = []
    for ref in reference.split("; "):
        head, section = ref.split(", Section ", 1)
        book = _book(course, head)
        if ", http" in section:
            name, url = section.split(", http", 1)
            lines.append(f"- [{book['name']}, {name}](http{url}) (free online, {book['license']})")
        else:
            url = book["base_url"] + book["section_slugs"][section]
            lines.append(f"- [{book['name']}, {section}]({url}) (free online, {book['license']})")
    text = "### Further reading\n\nFree textbook sections on the same topic, if you want more examples:\n\n" + "\n".join(lines)
    return {"sort_order": sort_order, "block_type": "markdown", "content": {"text": text}}


def balance_answer_positions(questions: list[dict]) -> None:
    """Spread the keyed answers evenly over the four positions, in place.

    Claude put the answer first in about three questions of four. Each movable question gets the
    position used least so far (ties broken by a hash of its id, so the result is stable); the
    correct option moves there and the wrong options keep their order. Questions whose explanation
    names a position are left alone.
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


def approved_practice_by_objective(path: Path) -> dict[str, list[dict]]:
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


def exam_items_by_objective(course: Course, blueprint: dict, path: Path | None = None) -> dict[str, list[dict]]:
    """The practice exam's simulation items, grouped by objective code (none until every exam
    question is approved)."""
    path = course.exam_path if path is None else path
    if not path.exists():
        return {}
    questions = [q for q in (load_yaml(path) or {}).get("questions") or [] if approved(q)]
    if len(questions) != course.counts["exam_questions"]:
        return {}
    domain_of = {o["code"]: d["code"] for d in blueprint["domains"] for o in d["objectives"]}
    out: dict[str, list[dict]] = {}
    for q in questions:
        item = {key: q[key] for key in SIM_FIELDS}
        item["difficulty"], item["cognitive_level"] = ho.app_vocab(item["difficulty"], item["cognitive_level"])
        item["metadata"] = {
            "bank": "simulation_exam",
            "item_role": "summative_simulation",
            "is_protected": True,
            "exposure": "timed_exam_only",
            "domain_code": domain_of[str(q["objective"])],
        }
        out.setdefault(str(q["objective"]), []).append(item)
    return out


def source_releases(course: Course, total_domains: int) -> list[dict]:
    out = []
    for release in course.cfg["source_releases"]:
        release = json.loads(json.dumps(release))  # a copy
        meta = release.get("metadata") or {}
        if "total_domains" in meta:
            meta["total_domains"] = total_domains
        out.append(release)
    return out


def build_manifest(course: Course) -> dict:
    blueprint = load_yaml(course.build / "blueprint.approved.yaml")
    concept_map = load_yaml(course.build / "concept_map.approved.yaml")
    references = {i["id"]: i["inputs"]["reference"] for i in lesson_inputs(course)}
    new = {c["slug"]: c for c in concept_map["new_concepts"]}
    reused = existing_concepts(course)
    by_objective = {o["code"]: o for o in concept_map["objectives"]}
    first_seen: dict[str, str] = {}
    practice = approved_practice_by_objective(course.practice_path)
    exam = exam_items_by_objective(course, blueprint)
    backs = course.cfg.get("flashcard_backs") or {}
    cite = course.cite

    def concept(slug: str, code: str) -> dict:
        first_seen.setdefault(slug, code)
        if slug in new:
            c = new[slug]
            return {"slug": slug, "name": c["name"], "short_definition": c["short_definition"],
                    "description": c["description"], "prerequisites": list(c.get("prerequisites") or []),
                    "citation": f"{cite}, objective {first_seen[slug]}"}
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
            record = lesson_record(course, code)
            out = record["output"]
            reference = references[f"obj-{code.replace('.', '-')}"]
            questions = []
            for q_index, q in enumerate(out["questions"], 1):
                questions.append({
                    "id": f"{course.ids['lesson_question']}-{code.replace('.', '-')}-{q_index}",
                    "question_text": q["prompt"],
                    "options": q["options"],
                    "correct_answer": q["correct_index"],
                    "explanation": q["explanation"],
                    "concept_slugs": [q["concept_slug"]],
                    "citation": f"{cite}, objective {code}",
                })
            lesson = {
                "title": out["title"],
                "description": out["description"],
                "emoji": out["emoji"],
                # "ai-generated" (plan v1.2 D-16): the coverage view says "AI-written".
                "tags": [course.slug, domain["id"], "ai-generated"],
                "concept_slugs": list(slugs),
                "citation": citation_for(course, code, reference),
                "terms": [{"term": t["term"], "definition": t["definition"]} for t in out["terms"]],
                "blocks": blocks_for(out["sections"]) + [further_reading_block(course, len(out["sections"]) + 1, reference)],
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
                "citation": f"{cite}, objective {code}",
                "concepts": concepts,
                "lessons": [lesson],
            }
            if practice or exam:
                # One card per concept, where the course first teaches it: its name and its
                # approved short definition (in LaTeX where course.yaml gives one).
                entry["flashcards"] = [{"front": c["name"], "back": backs.get(c["slug"], c["short_definition"]),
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
            "citation": f"{cite}, {domain['title']} ({round(domain['weight'] * 100)}%)",
            "objectives": objectives,
        })

    balance_answer_positions([q for d in domains for o in d["objectives"] for l in o["lessons"] for q in l["questions"]])
    # Reviewed practice follows the lesson's own questions, exactly as written (its answer
    # positions were spread when the bank was assembled), so the practice checker can match
    # each item to the manifest.
    for d in domains:
        for o in d["objectives"]:
            o["lessons"][0]["questions"] += practice.get(o["code"], [])
    t = course.cfg["target"]
    full = bool(practice or exam)
    description = t["version_description"]
    return {
        "source_releases": source_releases(course, len(domains)),
        "target": {
            "slug": t["slug"],
            "title": t["title"],
            "target_type": t["target_type"],
            "needs_first": list(t.get("needs_first") or []),
            "version_code": t["version_code"]["full" if full else "lessons"],
            "version_title": t["version_title"],
            "version_description": description["full" if full else "lessons"] + description["suffix"],
            "volatility_class": t["volatility_class"],
            "review_by": str(t["review_by"]),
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


def render_manifest(course: Course) -> str:
    header = (f"# {course.cfg['title']}. GENERATED by tool/course_builder.py manifest\n"
              f"# from {course.rel(course.build)}/ (course.yaml, approved blueprint and concept map,\n"
              "# accepted lessons with their hand corrections, reviewed practice and exam). Do not edit by\n"
              "# hand: fix the build files or the corrections, then run the tool.\n")
    return header + yaml.dump(build_manifest(course), Dumper=CleanDumper, sort_keys=False, allow_unicode=True, width=100)


# --------------------------------------------------------------------------- main

def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("inputs", "banks", "manifest"):
        p = sub.add_parser(name)
        p.add_argument("--course", help="the course slug (default: every content/builds/*/course.yaml)")
        p.add_argument("--check", action="store_true", help="fail if a file is out of date")
        if name == "inputs":
            p.add_argument("--topup", type=int, help="write top-up inputs number N (needs --course)")
    p = sub.add_parser("gaps")
    p.add_argument("--course", required=True)
    p = sub.add_parser("review-packet")
    p.add_argument("--course", required=True)
    p.add_argument("--out", required=True, type=Path, help="a folder outside the repo (the scratchpad)")
    p = sub.add_parser("review-record")
    p.add_argument("--course", required=True)
    p.add_argument("--packet", required=True, type=Path, help="DIR/review, as review-packet printed it")
    args = parser.parse_args(argv)

    if args.command == "gaps":
        return cmd_gaps(Course(args.course))
    if args.command == "review-packet":
        return cmd_review_packet(Course(args.course), args.out)
    if args.command == "review-record":
        return cmd_review_record(Course(args.course), args.packet)
    courses = [Course(args.course)] if args.course else all_courses()
    status = 0
    for course in courses:
        if args.command == "inputs":
            if args.topup and not args.course:
                raise SystemExit("--topup needs --course")
            status |= cmd_inputs(course, args.check, args.topup)
        elif args.command == "banks":
            status |= write_or_check(render_banks(course), args.check, f"banks --course {course.slug}")
        else:
            status |= write_or_check({course.manifest_path: render_manifest(course)}, args.check,
                                     f"manifest --course {course.slug}")
    return status


if __name__ == "__main__":
    sys.exit(main())
