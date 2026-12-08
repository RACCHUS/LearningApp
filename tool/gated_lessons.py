#!/usr/bin/env python3
"""Lessons behind a switch: check the source files and the database copy.

A lesson behind a feature switch (``content/gated_lessons/*.json``) is not
bundled with the app, because a bundled copy would ignore the switch. It lives
only in the database, where the switch publishes or hides its row
(``private.lesson_feature_gates``, migration ``20261213260000``). The JSON file
is the source of truth; a migration carries the database copy.

Checks, with no network:

* every tip (concept) has an evidence label, a freshness class, a check-by date
  and its sources (each with a citation, an https link and how it was read);
  the visible text says the label, as plan section 6.2 requires;
* every flashcard and practice question names the tip it rests on, and every
  question is a well-formed multiple choice item;
* the lesson's own check-by date is no later than its earliest tip's;
* the newest migration that seeds the lesson carries exactly the SQL this tool
  generates from the file, so an edited tip cannot be left stale in production.

Usage::

    python tool/gated_lessons.py            # check every file (CI)
    python tool/gated_lessons.py --sql content/gated_lessons/getting_the_job.json
                                            # print the SQL block for a new migration
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LESSON_DIR = Path("content") / "gated_lessons"
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
HTTPS = re.compile(r"^https://\S+$")
KEY = re.compile(r"^[a-z][a-z0-9_]*([.][a-z][a-z0-9_]*)+$")
CLASSES = {"V0", "V1", "V2", "V3"}
READ = {"full_text", "abstract", "official_page"}
# Evidence label -> the words the learner sees after "Evidence: ".
EVIDENCE = {
    "strong": "strong",
    "moderate": "moderate",
    "common_practice": "common practice",
    "official": "official",
}
BASE_TIME = "2026-12-08T00:00:00Z"


def _day(value: object) -> date | None:
    try:
        return date.fromisoformat(value) if isinstance(value, str) else None
    except ValueError:
        return None


def _text(value: object, low: int, high: int) -> bool:
    return isinstance(value, str) and low <= len(value.strip()) <= high


def validate(lesson: dict, where: str) -> list[str]:
    errors: list[str] = []
    for key in ("lesson_id", "feature_key", "title", "description", "freshness"):
        if key not in lesson:
            errors.append(f"{where}: missing {key}")
    if not UUID.match(str(lesson.get("lesson_id", ""))):
        errors.append(f"{where}: lesson_id must be a v4 UUID")
    if not KEY.match(str(lesson.get("feature_key", ""))):
        errors.append(f"{where}: feature_key must be a registry key such as learning.job_search_guide")
    if not _text(lesson.get("title"), 3, 80):
        errors.append(f"{where}: title needs 3-80 characters")

    ids: set[str] = set()

    def new_id(value: object, item: str) -> None:
        if not UUID.match(str(value)):
            errors.append(f"{item}: id must be a v4 UUID")
        elif value in ids or value == lesson.get("lesson_id"):
            errors.append(f"{item}: duplicate id {value}")
        else:
            ids.add(str(value))

    tips: dict[str, date | None] = {}
    concepts = lesson.get("concepts") or []
    if not concepts:
        errors.append(f"{where}: needs at least one tip (concepts)")
    for i, tip in enumerate(concepts):
        item = f"{where}: concepts[{i}]"
        new_id(tip.get("id"), item)
        if not _text(tip.get("concept_text"), 3, 120):
            errors.append(f"{item}: concept_text needs 3-120 characters")
        body = tip.get("example_text")
        label = tip.get("evidence")
        if label not in EVIDENCE:
            errors.append(f"{item}: evidence must be one of {sorted(EVIDENCE)}")
        elif not isinstance(body, str) or f"\n\nEvidence: {EVIDENCE[label]}" not in body:
            errors.append(f"{item}: example_text must end with a paragraph starting 'Evidence: {EVIDENCE[label]}'")
        if tip.get("freshness_class") not in CLASSES:
            errors.append(f"{item}: freshness_class must be one of {sorted(CLASSES)}")
        due = _day(tip.get("check_by"))
        if due is None:
            errors.append(f"{item}: check_by needs an ISO date")
        sources = tip.get("sources")
        if not isinstance(sources, list):
            errors.append(f"{item}: sources must be a list")
            sources = []
        if label != "common_practice" and not sources:
            errors.append(f"{item}: a {label} tip needs at least one source")
        for j, src in enumerate(sources):
            sw = f"{item}.sources[{j}]"
            if not isinstance(src, dict) or set(src) != {"citation", "url", "read"}:
                errors.append(f"{sw}: must be {{citation, url, read}}")
                continue
            if not _text(src["citation"], 10, 400):
                errors.append(f"{sw}: citation needs 10-400 characters")
            if not HTTPS.match(str(src["url"])):
                errors.append(f"{sw}: url must be https")
            if src["read"] not in READ:
                errors.append(f"{sw}: read must be one of {sorted(READ)}")
        if label != "common_practice" and sources and "Source" not in str(body):
            errors.append(f"{item}: example_text must name its source")
        tips[str(tip.get("id"))] = due

    for kind in ("terms", "questions"):
        for i, entry in enumerate(lesson.get(kind) or []):
            item = f"{where}: {kind}[{i}]"
            new_id(entry.get("id"), item)
            if entry.get("tip") not in tips:
                errors.append(f"{item}: tip must name one of this lesson's concepts")
    for i, term in enumerate(lesson.get("terms") or []):
        item = f"{where}: terms[{i}]"
        if not _text(term.get("term"), 2, 120) or not _text(term.get("definition"), 5, 400):
            errors.append(f"{item}: needs a term (2-120) and a definition (5-400)")
    questions = lesson.get("questions") or []
    if not questions:
        errors.append(f"{where}: needs practice questions")
    for i, q in enumerate(questions):
        item = f"{where}: questions[{i}]"
        options = q.get("options")
        if not _text(q.get("question_text"), 10, 400):
            errors.append(f"{item}: question_text needs 10-400 characters")
        if (not isinstance(options, list) or not 2 <= len(options) <= 6
                or any(not _text(o, 1, 300) for o in options)
                or len({o.strip() for o in options}) != len(options)):
            errors.append(f"{item}: needs 2-6 distinct, non-empty options")
            continue
        answer = q.get("correct_answer")
        if not isinstance(answer, int) or isinstance(answer, bool) or not 0 <= answer < len(options):
            errors.append(f"{item}: correct_answer must index one of the options")
        if not _text(q.get("explanation"), 10, 500):
            errors.append(f"{item}: explanation needs 10-500 characters")

    block = lesson.get("freshness") or {}
    lesson_due = _day(block.get("check_by"))
    earliest = min((d for d in tips.values() if d), default=None)
    if lesson_due and earliest and lesson_due > earliest:
        errors.append(f"{where}: freshness.check_by {lesson_due} is later than the earliest tip's check_by {earliest}")
    if any(t.get("freshness_class") == "V3" for t in concepts) and block.get("volatility_class") != "V3":
        errors.append(f"{where}: a lesson with an official rule (a V3 tip) must be V3")
    return errors


def _q(value: object) -> str:
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


def _ts(seconds: int) -> str:
    return f"(timestamptz {_q(BASE_TIME)} + interval '{seconds} seconds')"


def marker(lesson: dict) -> str:
    return f"-- BEGIN gated lesson {lesson['lesson_id']}"


def sql_block(lesson: dict, source: str) -> str:
    """The SQL that seeds or refreshes the lesson. Rows keep their ids, so
    learners' practice history stays attached when a tip is corrected. A new
    row starts public inside the migration's transaction (an ownerless lesson
    may be private only once it is gated); the closing sync sets the
    visibility its switch allows before anyone can see it. A refresh leaves
    the visibility alone."""
    lid = _q(lesson["lesson_id"])
    out = [
        marker(lesson),
        f"-- Generated by tool/gated_lessons.py from {source}. Do not edit by hand.",
        "INSERT INTO public.lessons (id, title, description, tags, emoji, user_id, visibility, created_at, updated_at)",
        f"VALUES ({lid}, {_q(lesson['title'])}, {_q(lesson['description'])},",
        f"  ARRAY[{', '.join(_q(t) for t in lesson.get('tags', []))}]::text[], {_q(lesson.get('emoji', '💼'))},"
        f" NULL, 'public', {_ts(0)}, {_ts(0)})",
        "ON CONFLICT (id) DO UPDATE SET title = EXCLUDED.title, description = EXCLUDED.description,",
        "  tags = EXCLUDED.tags, emoji = EXCLUDED.emoji, updated_at = now();",
    ]
    tables = {
        "concepts": ("concept_text", "example_text", "emoji"),
        "terms": ("term", "definition", "example", "emoji"),
    }
    for table, cols in tables.items():
        rows = lesson.get(table) or []
        keep = ", ".join(_q(r["id"]) for r in rows)
        out.append(f"DELETE FROM public.{table} WHERE lesson_id = {lid} AND id <> ALL (ARRAY[{keep}]::uuid[]);")
        if not rows:
            continue
        out.append(f"INSERT INTO public.{table} (id, lesson_id, {', '.join(cols)}, user_id, order_index, created_at) VALUES")
        values = []
        for n, r in enumerate(rows):
            cells = ", ".join(_q(r.get(c)) for c in cols)
            values.append(f"  ({_q(r['id'])}, {lid}, {cells}, NULL, {n}, {_ts(n + 1)})")
        out.append(",\n".join(values))
        sets = ", ".join(f"{c} = EXCLUDED.{c}" for c in cols)
        out.append(f"ON CONFLICT (id) DO UPDATE SET {sets}, order_index = EXCLUDED.order_index, updated_at = now();")
    rows = lesson.get("questions") or []
    keep = ", ".join(_q(r["id"]) for r in rows)
    out.append(f"DELETE FROM public.questions WHERE lesson_id = {lid} AND id <> ALL (ARRAY[{keep}]::uuid[]);")
    out.append("INSERT INTO public.questions (id, lesson_id, question_text, options, correct_answer, type, explanation,"
               " user_id, order_index, created_at) VALUES")
    values = []
    for n, r in enumerate(rows):
        options = _q(json.dumps(r["options"], ensure_ascii=False))
        values.append(f"  ({_q(r['id'])}, {lid}, {_q(r['question_text'])}, {options}::jsonb, {int(r['correct_answer'])},"
                      f" 'mcq', {_q(r['explanation'])}, NULL, {n}, {_ts(n + 1)})")
    out.append(",\n".join(values))
    out.append("ON CONFLICT (id) DO UPDATE SET question_text = EXCLUDED.question_text, options = EXCLUDED.options,"
               " correct_answer = EXCLUDED.correct_answer, explanation = EXCLUDED.explanation,"
               " order_index = EXCLUDED.order_index, updated_at = now();")
    out.append(f"INSERT INTO private.lesson_feature_gates (lesson_id, feature_key) VALUES ({lid}, {_q(lesson['feature_key'])})")
    out.append("ON CONFLICT (lesson_id) DO UPDATE SET feature_key = EXCLUDED.feature_key;")
    out.append(f"SELECT private.sync_gated_lessons({_q(lesson['feature_key'])});")
    out.append(f"-- END gated lesson {lesson['lesson_id']}")
    return "\n".join(out) + "\n"


def check_migration(root: Path, lesson: dict, source: str) -> list[str]:
    """The newest migration that seeds the lesson must carry its current SQL."""
    latest = None
    for path in sorted((root / "supabase" / "migrations").glob("*.sql")):
        if marker(lesson) in path.read_text(encoding="utf-8"):
            latest = path
    if latest is None:
        return [f"{source}: no migration seeds this lesson; add one with the output of --sql"]
    expected = sql_block(lesson, source)
    if expected not in latest.read_text(encoding="utf-8"):
        return [f"{latest.name}: the seed for {source} differs from the file; add a new migration with the output of "
                f"`python tool/gated_lessons.py --sql {source}` (migrations are append-only)"]
    return []


def collect(root: Path = ROOT) -> list[str]:
    errors: list[str] = []
    for path in sorted((root / LESSON_DIR).glob("*.json")):
        source = (LESSON_DIR / path.name).as_posix()
        try:
            lesson = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            errors.append(f"{source}: not valid JSON ({e})")
            continue
        found = validate(lesson, source)
        errors += found
        if not found:
            errors += check_migration(root, lesson, source)
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--sql", metavar="FILE", help="print the migration SQL for one lesson file")
    args = parser.parse_args(argv)
    if args.sql:
        path = (ROOT / args.sql).resolve()
        lesson = json.loads(path.read_text(encoding="utf-8"))
        errors = validate(lesson, args.sql)
        if errors:
            print("\n".join(errors), file=sys.stderr)
            return 1
        sys.stdout.buffer.write(sql_block(lesson, path.relative_to(ROOT).as_posix()).encode("utf-8"))
        return 0
    errors = collect()
    for error in errors:
        print(f"ERROR {error}")
    if not errors:
        count = len(list((ROOT / LESSON_DIR).glob("*.json")))
        print(f"gated lessons OK ({count} file{'s' if count != 1 else ''})")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
