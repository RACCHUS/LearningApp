#!/usr/bin/env python3
"""CI guard: every fact-bearing file carries its dates and who checked it.

Content freshness plan, FR-2 (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md,
Parts 2 and 6). Checks, with no network:

* ``content/*.yaml`` course manifests: ``target.volatility_class`` (V0-V3);
  V3 also needs ``target.review_by``. The ingestion tool turns these into the
  check-by date the daily review job uses.
* ``data/seed_faqs/seed_faqs_manifest.json``: a ``freshness`` block on every
  built-in FAQ answer.
* ``assets/lessons/*.json``: a ``freshness`` block on every bundled lesson.
* ``content/gated_lessons/*.json``: the same block on every lesson kept behind
  a switch (its tips are checked by ``tool/gated_lessons.py``).
* The database copy of the seeded FAQs: the newest migration that defines
  ``public.seed_pilot_community_faqs`` must carry each seeded FAQ's current
  title and answer, so a corrected answer cannot be left stale in production.

A passed check-by date is not an error: overdue content stays visible to
learners with a note (owner decision, 2026-12-06), and failing CI on the
calendar would break unrelated work. ``--report`` lists what is overdue.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLASSES = {"V0", "V1", "V2", "V3"}
CHECKER_KINDS = {"ai", "person", "automatic"}
RESULTS = {"confirmed", "changed", "could_not_confirm"}
HTTPS = re.compile(r"^https://\S+$")


def _day(value: object, where: str, errors: list[str]) -> date | None:
    if isinstance(value, date):
        return value
    if not isinstance(value, str):
        errors.append(f"{where}: needs an ISO date (YYYY-MM-DD)")
        return None
    try:
        return date.fromisoformat(value)
    except ValueError:
        errors.append(f"{where}: {value!r} is not an ISO date (YYYY-MM-DD)")
        return None


def _text(value: object, low: int, high: int) -> bool:
    return isinstance(value, str) and low <= len(value.strip()) <= high


def check_block(block: object, where: str, today: date) -> tuple[list[str], date | None]:
    """Validates one ``freshness`` block. Returns (errors, check_by)."""
    errors: list[str] = []
    if not isinstance(block, dict):
        return [f"{where}: missing freshness block"], None
    unknown = set(block) - {"volatility_class", "added", "last_changed", "check_by", "checks"}
    if unknown:
        errors.append(f"{where}: unknown freshness keys {sorted(unknown)}")
    if block.get("volatility_class") not in CLASSES:
        errors.append(f"{where}: volatility_class must be one of {sorted(CLASSES)}")
    added = _day(block.get("added"), f"{where}.added", errors)
    changed = _day(block.get("last_changed"), f"{where}.last_changed", errors)
    check_by = _day(block.get("check_by"), f"{where}.check_by", errors)
    if added and changed and changed < added:
        errors.append(f"{where}: last_changed comes before added")
    checks = block.get("checks")
    if not isinstance(checks, list):
        errors.append(f"{where}.checks: must be a list (empty if never checked)")
        checks = []
    last_checked: date | None = None
    for i, check in enumerate(checks):
        cw = f"{where}.checks[{i}]"
        if not isinstance(check, dict):
            errors.append(f"{cw}: must be an object")
            continue
        unknown = set(check) - {"checked_at", "checker_kind", "checker_label", "method", "sources", "result"}
        if unknown:
            errors.append(f"{cw}: unknown keys {sorted(unknown)}")
        at = _day(check.get("checked_at"), f"{cw}.checked_at", errors)
        if at and at > today:
            errors.append(f"{cw}: a check cannot be in the future")
        if at and last_checked and at < last_checked:
            errors.append(f"{cw}: checks must be listed oldest first")
        if at:
            last_checked = at
        if check.get("checker_kind") not in CHECKER_KINDS:
            errors.append(f"{cw}: checker_kind must say who checked it: {sorted(CHECKER_KINDS)}")
        if not _text(check.get("checker_label"), 3, 120):
            errors.append(f"{cw}: checker_label needs 3-120 characters")
        if not _text(check.get("method"), 10, 500):
            errors.append(f"{cw}: method needs 10-500 characters")
        if check.get("result") not in RESULTS:
            errors.append(f"{cw}: result must be one of {sorted(RESULTS)}")
        sources = check.get("sources")
        if not isinstance(sources, list) or not 1 <= len(sources) <= 10:
            errors.append(f"{cw}: sources needs 1-10 entries")
            continue
        for j, src in enumerate(sources):
            sw = f"{cw}.sources[{j}]"
            if not isinstance(src, dict) or set(src) - {"title", "url"}:
                errors.append(f"{sw}: must be {{title, url?}}")
                continue
            if not _text(src.get("title"), 2, 300):
                errors.append(f"{sw}: title needs 2-300 characters")
            if "url" in src and not (isinstance(src["url"], str) and HTTPS.match(src["url"])):
                errors.append(f"{sw}: url must be https")
    floor = max(d for d in (last_checked, changed) if d) if (last_checked or changed) else None
    if check_by and floor and check_by <= floor:
        errors.append(f"{where}: check_by must come after the last check or change")
    return errors, check_by


def check_manifest(path: Path) -> list[str]:
    import yaml  # PyYAML: requirements-ci-tests.txt

    data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    target = data.get("target")
    if not isinstance(target, dict):
        return []
    errors: list[str] = []
    where = f"{path.relative_to(ROOT).as_posix()}: target"
    cls = target.get("volatility_class")
    if cls not in CLASSES:
        errors.append(f"{where}.volatility_class must be one of {sorted(CLASSES)} (V4 is linked, not authored)")
    if "review_by" in target or cls == "V3":
        if target.get("review_by") is None:
            errors.append(f"{where}.review_by: V3 regulated content needs a date tied to its source release")
        else:
            _day(target.get("review_by"), f"{where}.review_by", errors)
    return errors


def _sql_literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def check_seeded_faq_sql(root: Path, faqs: list) -> list[str]:
    """The newest seed migration must match the manifest for every FAQ it seeds."""
    latest = None
    for path in sorted((root / "supabase" / "migrations").glob("*.sql")):
        if "function public.seed_pilot_community_faqs" in path.read_text(encoding="utf-8"):
            latest = path
    if latest is None:
        return []
    sql = latest.read_text(encoding="utf-8")
    errors: list[str] = []
    for faq in faqs:
        if _sql_literal(str(faq.get("id"))) not in sql:
            continue
        expected = {
            "title": faq.get("title", ""),
            "body": faq.get("body_markdown", ""),
            "answer": f"{faq.get('answer_markdown', '')} Source: {faq.get('source_citation', '')}",
        }
        for field, value in expected.items():
            if _sql_literal(value) not in sql:
                errors.append(
                    f"{latest.name}: {faq.get('id')} {field} differs from seed_faqs_manifest.json; "
                    "add a migration that reseeds it (see 20261213090000_seed_faq_official_checks.sql)")
    return errors


def collect(root: Path = ROOT, today: date | None = None) -> tuple[list[str], list[str]]:
    """Returns (errors, overdue) for every fact-bearing file under ``root``."""
    today = today or date.today()
    errors: list[str] = []
    overdue: list[str] = []

    def note(where: str, check_by: date | None) -> None:
        if check_by and check_by <= today:
            overdue.append(f"{where}: due since {check_by.isoformat()}")

    for path in sorted((root / "content").glob("*.yaml")):
        errors += check_manifest(path)

    faqs_path = root / "data" / "seed_faqs" / "seed_faqs_manifest.json"
    faqs = json.loads(faqs_path.read_text(encoding="utf-8")).get("faqs", [])
    if not faqs:
        errors.append("seed_faqs_manifest.json: no FAQs found")
    for faq in faqs:
        where = f"seed_faqs_manifest.json: {faq.get('id', '?')}"
        errs, due = check_block(faq.get("freshness"), where, today)
        errors += errs
        note(where, due)
    errors += check_seeded_faq_sql(root, faqs)

    for path in sorted((root / "assets" / "lessons").glob("*.json")):
        where = f"assets/lessons/{path.name}"
        lesson = json.loads(path.read_text(encoding="utf-8"))
        errs, due = check_block(lesson.get("freshness"), where, today)
        errors += errs
        note(where, due)

    for path in sorted((root / "content" / "gated_lessons").glob("*.json")):
        where = f"content/gated_lessons/{path.name}"
        lesson = json.loads(path.read_text(encoding="utf-8"))
        errs, due = check_block(lesson.get("freshness"), where, today)
        errors += errs
        note(where, due)
    return errors, overdue


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--report", action="store_true", help="also list overdue items (never fails)")
    args = parser.parse_args(argv)
    errors, overdue = collect()
    if args.report:
        print(f"Overdue for a re-check: {len(overdue)}")
        for line in overdue:
            print(f"  {line}")
    if errors:
        for line in errors:
            print(f"::error::{line}")
        print(f"Content freshness FAILED: {len(errors)} problem(s). See docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md.")
        return 1
    print("Content freshness OK: every fact-bearing file has its dates and checker.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
