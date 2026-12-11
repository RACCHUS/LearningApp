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
* ``content/checklists/readiness_checklists.json`` (next-steps plan NS-1):
  the shape the database accepts, a check and a check-by date on every
  checklist, and the same JSON as the newest migration that publishes it.
* ``content/pathways/pathway_directory.json`` (NS-6, NS-7): the same for the
  pathway directory's sections, and every entry's link is a listed source.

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


def _dates(value: object, where: str, errors: list[str]) -> None:
    """Dates offered for reminders: 1-3 of {title (3-80), date (YYYY-MM-DD)}.

    The server's private.content_dates_valid applies the same rule."""
    if not isinstance(value, list) or not 1 <= len(value) <= 3:
        errors.append(f"{where}: needs 1-3 dates")
        return
    for k, item in enumerate(value):
        dw = f"{where}[{k}]"
        if not isinstance(item, dict) or set(item) != {"title", "date"}:
            errors.append(f"{dw}: needs exactly title and date")
            continue
        if not _text(item.get("title"), 3, 80):
            errors.append(f"{dw}: title needs 3-80 characters")
        raw = item.get("date")
        try:
            ok = isinstance(raw, str) and len(raw) == 10 and date.fromisoformat(raw).isoformat() == raw
        except ValueError:
            ok = False
        if not ok:
            errors.append(f"{dw}: date must be YYYY-MM-DD")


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


CHECKLIST_TARGET_TYPES = {
    "career", "academic_program", "certification", "professional_license",
    "licensure_exam", "standardized_exam", "curriculum_standard", "course",
}
CHECKLIST_CONDITIONS = {"under_18", "federal_job"}
SLUG = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
CHECKLISTS = Path("content") / "checklists" / "readiness_checklists.json"
PUBLISH_BLOCK = re.compile(
    r"public\.publish_readiness_checklists\(\$manifest\$(.*?)\$manifest\$::jsonb\)", re.S)


def _sources(value: object, where: str, errors: list[str], low: int = 0) -> list[dict]:
    if not isinstance(value, list) or not low <= len(value) <= 10:
        errors.append(f"{where}: needs {low}-10 sources")
        return []
    for j, src in enumerate(value):
        sw = f"{where}[{j}]"
        if not isinstance(src, dict) or set(src) != {"title", "url"}:
            errors.append(f"{sw}: must be {{title, url}}")
            continue
        if not _text(src.get("title"), 2, 300):
            errors.append(f"{sw}: title needs 2-300 characters")
        if not (isinstance(src.get("url"), str) and HTTPS.match(src["url"])):
            errors.append(f"{sw}: url must be https")
    return [s for s in value if isinstance(s, dict)]


def check_checklists(root: Path, today: date) -> tuple[list[str], list[str]]:
    """Readiness checklists: shape, check, check-by date and the migration copy."""
    path = root / CHECKLISTS
    if not path.exists():
        return [], []
    name = CHECKLISTS.as_posix()
    errors: list[str] = []
    overdue: list[str] = []
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("schema_version") != 1:
        errors.append(f"{name}: schema_version must be 1")
    check = data.get("check") or {}
    checked = _day(check.get("checked_at"), f"{name}: check.checked_at", errors)
    if checked and checked > today:
        errors.append(f"{name}: a check cannot be in the future")
    if check.get("checker_kind") not in CHECKER_KINDS:
        errors.append(f"{name}: check.checker_kind must be one of {sorted(CHECKER_KINDS)}")
    if not _text(check.get("checker_label"), 3, 120):
        errors.append(f"{name}: check.checker_label needs 3-120 characters")
    if not _text(check.get("method"), 10, 500):
        errors.append(f"{name}: check.method needs 10-500 characters")
    checklists = data.get("checklists")
    if not isinstance(checklists, list) or not checklists:
        return errors + [f"{name}: no checklists"], overdue
    keys: set[str] = set()
    for i, c in enumerate(checklists):
        key = c.get("key") if isinstance(c, dict) else None
        where = f"{name}: {key or i}"
        if not isinstance(c, dict):
            errors.append(f"{where}: must be an object")
            continue
        unknown = set(c) - {"key", "revision", "title", "summary", "suggested_for", "volatility_class",
                            "check_by", "items", "sources"}
        if unknown:
            errors.append(f"{where}: unknown keys {sorted(unknown)}")
        if not (isinstance(key, str) and SLUG.match(key) and len(key) <= 60) or key in keys:
            errors.append(f"{where}: key must be a unique slug")
        keys.add(str(key))
        if not isinstance(c.get("revision"), int) or c["revision"] < 1:
            errors.append(f"{where}: revision must be a whole number from 1")
        if not _text(c.get("title"), 3, 120):
            errors.append(f"{where}: title needs 3-120 characters")
        if not _text(c.get("summary"), 3, 300):
            errors.append(f"{where}: summary needs 3-300 characters")
        if not isinstance(c.get("suggested_for"), list) or set(c["suggested_for"]) - CHECKLIST_TARGET_TYPES:
            errors.append(f"{where}: suggested_for must list goal types from {sorted(CHECKLIST_TARGET_TYPES)}")
        if c.get("volatility_class") not in {"V1", "V3"}:
            errors.append(f"{where}: volatility_class must be V1 or V3")
        due = _day(c.get("check_by"), f"{where}.check_by", errors)
        if due and checked and due <= checked:
            errors.append(f"{where}: check_by must come after the check")
        if due and due <= today:
            overdue.append(f"{where}: due since {due.isoformat()}")
        items = c.get("items")
        if not isinstance(items, list) or not 1 <= len(items) <= 30:
            errors.append(f"{where}: needs 1-30 items")
            items = []
        cited: list[dict] = []
        ids: set[str] = set()
        for j, item in enumerate(items):
            iw = f"{where}.items[{j}]"
            if not isinstance(item, dict):
                errors.append(f"{iw}: must be an object")
                continue
            if set(item) - {"id", "text", "why", "only_if", "sources", "dates"}:
                errors.append(f"{iw}: unknown keys {sorted(set(item) - {'id', 'text', 'why', 'only_if', 'sources', 'dates'})}")
            if "dates" in item:
                _dates(item["dates"], f"{iw}.dates", errors)
            iid = item.get("id")
            if not (isinstance(iid, str) and SLUG.match(iid) and len(iid) <= 60) or iid in ids:
                errors.append(f"{iw}: id must be a unique slug")
            ids.add(str(iid))
            if not _text(item.get("text"), 3, 500):
                errors.append(f"{iw}: text needs 3-500 characters")
            if "why" in item and not _text(item.get("why"), 3, 500):
                errors.append(f"{iw}: why needs 3-500 characters")
            if "only_if" in item and item["only_if"] not in CHECKLIST_CONDITIONS:
                errors.append(f"{iw}: only_if must be one of {sorted(CHECKLIST_CONDITIONS)}")
            if "sources" in item:
                cited += _sources(item["sources"], f"{iw}.sources", errors, low=1)
        listed = _sources(c.get("sources"), f"{where}.sources", errors, low=1)
        listed_urls = {s.get("url") for s in listed}
        for src in cited:
            if src.get("url") not in listed_urls:
                errors.append(f"{where}: item source {src.get('url')} is missing from the checklist's sources")

    latest = None
    for mig in sorted((root / "supabase" / "migrations").glob("*.sql")):
        found = PUBLISH_BLOCK.findall(mig.read_text(encoding="utf-8"))
        if found:
            latest = (mig, found[-1])
    if latest is None:
        errors.append(f"{name}: no migration publishes it (public.publish_readiness_checklists)")
    else:
        try:
            published = json.loads(latest[1])
        except json.JSONDecodeError as exc:
            published = None
            errors.append(f"{latest[0].name}: the published checklist JSON does not parse ({exc})")
        if published is not None and published != data:
            errors.append(
                f"{latest[0].name}: publishes different checklists from {name}; add a migration that "
                "publishes the changed checklists with a new revision")
    return errors, overdue


DIRECTORY = Path("content") / "pathways" / "pathway_directory.json"
DIRECTORY_TOPICS = {"paying", "training", "licences", "jobs", "school", "business", "hobbies"}
DIRECTORY_BLOCK = re.compile(
    r"public\.publish_pathway_directory\(\$manifest\$(.*?)\$manifest\$::jsonb\)", re.S)


def check_directory(root: Path, today: date) -> tuple[list[str], list[str]]:
    """Pathway directory (NS-6, NS-7): shape, check, check-by date and the
    migration copy, as for the readiness checklists."""
    path = root / DIRECTORY
    if not path.exists():
        return [], []
    name = DIRECTORY.as_posix()
    errors: list[str] = []
    overdue: list[str] = []
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("schema_version") != 1:
        errors.append(f"{name}: schema_version must be 1")
    check = data.get("check") or {}
    checked = _day(check.get("checked_at"), f"{name}: check.checked_at", errors)
    if checked and checked > today:
        errors.append(f"{name}: a check cannot be in the future")
    if check.get("checker_kind") not in CHECKER_KINDS:
        errors.append(f"{name}: check.checker_kind must be one of {sorted(CHECKER_KINDS)}")
    if not _text(check.get("checker_label"), 3, 120):
        errors.append(f"{name}: check.checker_label needs 3-120 characters")
    if not _text(check.get("method"), 10, 500):
        errors.append(f"{name}: check.method needs 10-500 characters")
    sections = data.get("sections")
    if not isinstance(sections, list) or not sections:
        return errors + [f"{name}: no sections"], overdue
    keys: set[str] = set()
    for i, sec in enumerate(sections):
        key = sec.get("key") if isinstance(sec, dict) else None
        where = f"{name}: {key or i}"
        if not isinstance(sec, dict):
            errors.append(f"{where}: must be an object")
            continue
        unknown = set(sec) - {"key", "revision", "topic", "region", "title", "summary", "volatility_class",
                              "check_by", "entries", "sources"}
        if unknown:
            errors.append(f"{where}: unknown keys {sorted(unknown)}")
        if not (isinstance(key, str) and SLUG.match(key) and len(key) <= 60) or key in keys:
            errors.append(f"{where}: key must be a unique slug")
        keys.add(str(key))
        if not isinstance(sec.get("revision"), int) or sec["revision"] < 1:
            errors.append(f"{where}: revision must be a whole number from 1")
        if sec.get("topic") not in DIRECTORY_TOPICS:
            errors.append(f"{where}: topic must be one of {sorted(DIRECTORY_TOPICS)}")
        if not (isinstance(sec.get("region"), str) and re.fullmatch(r"[A-Z]{2}", sec["region"])):
            errors.append(f"{where}: region must be US or a two-letter state code")
        if not _text(sec.get("title"), 3, 120):
            errors.append(f"{where}: title needs 3-120 characters")
        if not _text(sec.get("summary"), 3, 300):
            errors.append(f"{where}: summary needs 3-300 characters")
        if sec.get("volatility_class") not in {"V1", "V3"}:
            errors.append(f"{where}: volatility_class must be V1 or V3")
        due = _day(sec.get("check_by"), f"{where}.check_by", errors)
        if due and checked and due <= checked:
            errors.append(f"{where}: check_by must come after the check")
        if due and due <= today:
            overdue.append(f"{where}: due since {due.isoformat()}")
        entries = sec.get("entries")
        if not isinstance(entries, list) or not 1 <= len(entries) <= 30:
            errors.append(f"{where}: needs 1-30 entries")
            entries = []
        links: list[dict] = []
        ids: set[str] = set()
        for j, entry in enumerate(entries):
            ew = f"{where}.entries[{j}]"
            if not isinstance(entry, dict):
                errors.append(f"{ew}: must be an object")
                continue
            if set(entry) - {"id", "title", "text", "link", "fallback", "dates"}:
                errors.append(f"{ew}: unknown keys {sorted(set(entry) - {'id', 'title', 'text', 'link', 'fallback', 'dates'})}")
            if "dates" in entry:
                _dates(entry["dates"], f"{ew}.dates", errors)
            if "fallback" in entry and not _text(entry.get("fallback"), 3, 300):
                errors.append(f"{ew}: fallback needs 3-300 characters")
            eid = entry.get("id")
            if not (isinstance(eid, str) and SLUG.match(eid) and len(eid) <= 60) or eid in ids:
                errors.append(f"{ew}: id must be a unique slug")
            ids.add(str(eid))
            if not _text(entry.get("title"), 3, 120):
                errors.append(f"{ew}: title needs 3-120 characters")
            if not _text(entry.get("text"), 3, 600):
                errors.append(f"{ew}: text needs 3-600 characters")
            if "link" in entry:
                links += _sources([entry["link"]], f"{ew}.link", errors, low=1)
        listed_urls = {s.get("url") for s in _sources(sec.get("sources"), f"{where}.sources", errors, low=1)}
        for link in links:
            if link.get("url") not in listed_urls:
                errors.append(f"{where}: link {link.get('url')} is missing from the section's sources")

    latest = None
    for mig in sorted((root / "supabase" / "migrations").glob("*.sql")):
        found = DIRECTORY_BLOCK.findall(mig.read_text(encoding="utf-8"))
        if found:
            latest = (mig, found[-1])
    if latest is None:
        errors.append(f"{name}: no migration publishes it (public.publish_pathway_directory)")
    else:
        try:
            published = json.loads(latest[1])
        except json.JSONDecodeError as exc:
            published = None
            errors.append(f"{latest[0].name}: the published directory JSON does not parse ({exc})")
        if published is not None and published != data:
            errors.append(
                f"{latest[0].name}: publishes a different directory from {name}; add a migration that "
                "publishes the changed sections with a new revision")
    return errors, overdue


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

    errs, due_lists = check_checklists(root, today)
    errors += errs
    overdue += due_lists

    errs, due_sections = check_directory(root, today)
    errors += errs
    overdue += due_sections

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
