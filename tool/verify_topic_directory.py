#!/usr/bin/env python3
"""Checks the topic directory (data/directory/), figure-it-out plan §7 (FIO-10).

The directory lists well-known things people learn, whether or not the app
has lessons for them. ``sources.json`` records who runs each outside site and
what we may do with it (§11); every other ``*.json`` file is one area of
entries. Fails when:

- an entry misses its name, spoken name, picture, kind, region, sources or
  freshness dates, or two entries share an id or a name;
- a link (a free way to learn it, or the official credential's page) is not
  https, or is not on a recorded source's site, or a source is not one of
  the reliable kinds (§11), has no reuse terms with evidence, or is unused;
- a source names a ``content_sources_id`` that ``data/content_sources.json``
  doesn't have, or whose licence disagrees with the reuse recorded here;
- "ours" names a goal no manifest in ``content/`` has, or a page the app
  doesn't have;
- "leads_to" or a group names an entry or group that doesn't exist;
- the driving tests don't cover every state and DC exactly once;
- a check date is in the future, or the next check is not within a year.

An overdue next check is listed, never failed: the entry stays visible with
a note (content freshness plan). ``--gaps`` lists entries with no free way
to learn them and nothing of ours: the owner's review list (§7).

Usage:
  python tool/verify_topic_directory.py           # check data/directory
  python tool/verify_topic_directory.py --gaps    # also list the gaps
  python tool/verify_topic_directory.py --dir D   # check another folder
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import date, timedelta
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
DIRECTORY = ROOT / "data" / "directory"
CONTENT_SOURCES = ROOT / "data" / "content_sources.json"
CONTENT = ROOT / "content"
ROUTER = ROOT / "lib" / "providers" / "router_provider.dart"
PUBSPEC = ROOT / "pubspec.yaml"

AREAS = {"life_tests", "school", "skills", "hobbies", "sports"}
KINDS = {
    "life_test", "driving_test", "safety_training",
    "equivalency_exam", "exam", "ap_exam", "clep_exam",
    "school_subject", "college_course",
    "everyday_skill", "digital_skill", "money_skill", "health_skill",
    "hobby", "art_music", "sport", "game", "language",
}
# Reliable sources only (§11). Ad-driven sites, paid-only courses and
# affiliate pages have no kind here, so they can't be recorded.
SOURCE_KINDS = {
    "federal_government", "state_government", "public_university",
    "official_body", "nonprofit", "open_textbook",
}
REUSE = {"public_domain", "copy_with_credit", "link_only"}
# What data/content_sources.json licences allow, in this file's words.
LICENCE_REUSE = {
    "public_domain_us_gov": "public_domain",
    "public_domain": "public_domain",
    "cc_by_4": "copy_with_credit",
    "cc_by_sa_4": "copy_with_credit",
}
CHECKERS = {"ai", "person", "automatic"}
STATES = {
    "AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "DC", "FL", "GA", "HI",
    "ID", "IL", "IN", "IA", "KS", "KY", "LA", "ME", "MD", "MA", "MI", "MN",
    "MS", "MO", "MT", "NE", "NV", "NH", "NJ", "NM", "NY", "NC", "ND", "OH",
    "OK", "OR", "PA", "RI", "SC", "SD", "TN", "TX", "UT", "VT", "VA", "WA",
    "WV", "WI", "WY",
}
ID = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
MAX_CHECK_GAP = timedelta(days=366)


class Context:
    """What entries may point at: goal slugs with a manifest, app pages,
    the licences in the shared source registry and the bundled assets."""

    def __init__(self, goals: set[str], routes: set[str], licences: dict[str, str], assets: set[str]):
        self.goals = goals
        self.routes = routes
        self.licences = licences
        self.assets = assets

    @classmethod
    def from_repo(cls) -> "Context":
        goals = set()
        for manifest in CONTENT.glob("*.yaml"):
            goals.update(re.findall(r"^\s+slug:\s*\"?([a-z0-9-]+)\"?\s*$",
                                    manifest.read_text(encoding="utf-8"), re.M))
        routes = set(re.findall(r"path:\s*'(/[^']*)'", ROUTER.read_text(encoding="utf-8")))
        registry = json.loads(CONTENT_SOURCES.read_text(encoding="utf-8"))
        licences = {s["id"]: s.get("license", "") for s in registry.get("sources", [])}
        assets = set(re.findall(r"^\s+-\s+(\S+)\s*$", PUBSPEC.read_text(encoding="utf-8"), re.M))
        return cls(goals, routes, licences, assets)


def _date(value) -> date | None:
    if not isinstance(value, str):
        return None
    try:
        return date.fromisoformat(value)
    except ValueError:
        return None


def _text(value, limit: int = 200) -> bool:
    return isinstance(value, str) and value.strip() == value and 0 < len(value) <= limit


def _https(url) -> bool:
    if not isinstance(url, str) or not url.startswith("https://"):
        return False
    parts = urlsplit(url)
    return bool(parts.netloc) and " " not in url


def check_sources(doc: dict, ctx: Context) -> tuple[list[str], dict[str, dict]]:
    errors: list[str] = []
    sources: dict[str, dict] = {}
    if doc.get("schema_version") != 1:
        errors.append("sources.json: schema_version must be 1")
    for i, s in enumerate(doc.get("sources") or []):
        where = f"sources.json: source {s.get('id', i)!r}"
        sid = s.get("id")
        if not isinstance(sid, str) or not ID.match(sid):
            errors.append(f"{where}: id must be lower-case words joined by '-'")
            continue
        if sid in sources:
            errors.append(f"{where}: duplicate id")
        sources[sid] = s
        if not _text(s.get("publisher")):
            errors.append(f"{where}: needs who runs it (publisher)")
        if s.get("kind") not in SOURCE_KINDS:
            errors.append(f"{where}: kind must be one of {sorted(SOURCE_KINDS)} (§11)")
        prefixes = s.get("url_prefixes")
        if not isinstance(prefixes, list) or not prefixes:
            errors.append(f"{where}: needs url_prefixes")
        else:
            for p in prefixes:
                if not _https(p) or not p.endswith("/"):
                    errors.append(f"{where}: url prefix {p!r} must be https and end with '/'")
        if s.get("reuse") not in REUSE:
            errors.append(f"{where}: reuse must be one of {sorted(REUSE)}")
        ev = s.get("reuse_evidence")
        if not isinstance(ev, dict) or not _https(ev.get("url")) or not _text(ev.get("statement"), 240) \
                or _date(ev.get("checked_at")) is None:
            errors.append(f"{where}: reuse_evidence needs an https url, checked_at and a short statement")
        cid = s.get("content_sources_id")
        if cid is not None:
            if cid not in ctx.licences:
                errors.append(f"{where}: content_sources_id {cid!r} is not in data/content_sources.json")
            else:
                allowed = LICENCE_REUSE.get(ctx.licences[cid], "link_only")
                if s.get("reuse") != "link_only" and s.get("reuse") != allowed:
                    errors.append(f"{where}: reuse {s.get('reuse')!r} goes beyond the registry's licence "
                                  f"{ctx.licences[cid]!r}")
    if not sources:
        errors.append("sources.json: no sources")
    return errors, sources


def _source_for(url: str, sid, sources: dict[str, dict]) -> str | None:
    """None when [url] is on source [sid]'s site, else the problem."""
    if not _https(url):
        return f"link {url!r} must be https"
    s = sources.get(sid)
    if s is None:
        return f"source {sid!r} is not in sources.json"
    if not any(url.startswith(p) for p in s.get("url_prefixes") or []):
        return f"link {url} is not on {sid!r}'s site ({', '.join(s.get('url_prefixes') or [])})"
    return None


def check_entries(files: dict[str, dict], sources: dict[str, dict], ctx: Context,
                  today: date) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    notes: list[str] = []
    ids: dict[str, str] = {}
    names: dict[str, str] = {}
    groups: dict[str, int] = {}
    used: set[str] = set()
    leads: list[tuple[str, str]] = []
    driving: dict[str, list[str]] = {}

    for fname, doc in files.items():
        if doc.get("schema_version") != 1:
            errors.append(f"{fname}: schema_version must be 1")
        if doc.get("area") not in AREAS:
            errors.append(f"{fname}: area must be one of {sorted(AREAS)}")
        if not isinstance(doc.get("wave"), int):
            errors.append(f"{fname}: wave must be a number")
        if f"data/directory/{fname}" not in ctx.assets:
            errors.append(f"{fname}: list it under assets in pubspec.yaml so the app can read it")
        file_groups = doc.get("groups") or {}
        for gid, g in file_groups.items():
            if not ID.match(gid) or not _text(g.get("name"), 80) or not _text(g.get("spoken")) \
                    or not _text(g.get("picture"), 16):
                errors.append(f"{fname}: group {gid!r} needs an id, name, spoken name and picture")
            if gid in groups:
                errors.append(f"{fname}: group {gid!r} is defined twice")
            groups[gid] = 0
        entries = doc.get("entries")
        if not isinstance(entries, list) or not entries:
            errors.append(f"{fname}: no entries")
            continue
        for i, e in enumerate(entries):
            eid = e.get("id")
            where = f"{fname}: {eid or f'entry {i}'}"
            if not isinstance(eid, str) or not ID.match(eid):
                errors.append(f"{where}: id must be lower-case words joined by '-'")
                continue
            if eid in ids:
                errors.append(f"{where}: id also used in {ids[eid]}")
            ids[eid] = fname
            name = e.get("name")
            if not _text(name, 80):
                errors.append(f"{where}: needs a plain name (80 characters at most)")
            else:
                key = name.lower()
                if key in names:
                    errors.append(f"{where}: name {name!r} also used by {names[key]}")
                names[key] = eid
            also = e.get("also_called", [])
            if not isinstance(also, list) or not all(_text(a, 80) for a in also):
                errors.append(f"{where}: also_called must be a list of names")
            elif len({a.lower() for a in also}) != len(also) or (isinstance(name, str) and name.lower() in
                                                                 {a.lower() for a in also}):
                errors.append(f"{where}: also_called repeats a name")
            if not _text(e.get("spoken")):
                errors.append(f"{where}: needs a spoken name")
            if not _text(e.get("picture"), 16):
                errors.append(f"{where}: needs a picture")
            kind = e.get("kind")
            if kind not in KINDS:
                errors.append(f"{where}: kind must be one of {sorted(KINDS)}")
            region = e.get("region")
            if region != "US" and region not in STATES:
                errors.append(f"{where}: region must be 'US' or a state code")
            if kind == "driving_test":
                driving.setdefault(region, []).append(eid)
            gid = e.get("group")
            if gid is not None:
                if gid not in file_groups:
                    errors.append(f"{where}: group {gid!r} is not defined in this file")
                else:
                    groups[gid] = groups.get(gid, 0) + 1

            cred = e.get("credential")
            if cred is not None:
                if not isinstance(cred, dict) or not _text(cred.get("name"), 120) or \
                        not _text(cred.get("issuer"), 120):
                    errors.append(f"{where}: credential needs its name and issuer (or null for none)")
                elif cred.get("url") is not None:
                    problem = _source_for(cred["url"], cred.get("source"), sources)
                    if problem:
                        errors.append(f"{where}: credential {problem}")
                    else:
                        used.add(cred["source"])

            ways = e.get("free_ways")
            if not isinstance(ways, list):
                errors.append(f"{where}: free_ways must be a list (empty when there is none)")
                ways = []
            seen_urls: set[str] = set()
            for w in ways:
                if not isinstance(w, dict) or not _text(w.get("title"), 120):
                    errors.append(f"{where}: every free way needs its page title")
                    continue
                problem = _source_for(w.get("url"), w.get("source"), sources)
                if problem:
                    errors.append(f"{where}: {problem}")
                    continue
                used.add(w["source"])
                if w["url"] in seen_urls:
                    errors.append(f"{where}: link {w['url']} is listed twice")
                seen_urls.add(w["url"])
                if not isinstance(w.get("signup"), bool):
                    errors.append(f"{where}: say whether {w['url']} needs a sign-up (signup true or false)")

            ours = e.get("ours")
            if ours is not None:
                if not isinstance(ours, dict) or ("goal" in ours) == ("route" in ours):
                    errors.append(f"{where}: ours names one goal or one page of the app")
                elif "goal" in ours and ours["goal"] not in ctx.goals:
                    errors.append(f"{where}: goal {ours['goal']!r} has no manifest in content/")
                elif "route" in ours:
                    path = str(ours["route"]).split("?")[0]
                    if path not in ctx.routes:
                        errors.append(f"{where}: the app has no page {path!r}")
                    if not _text(ours.get("title"), 80):
                        errors.append(f"{where}: a page of ours needs its title, as the app shows it")

            for nxt in e.get("leads_to") or []:
                leads.append((where, nxt))
                if nxt == eid:
                    errors.append(f"{where}: leads_to names itself")

            checked = e.get("checked")
            if not isinstance(checked, dict):
                errors.append(f"{where}: needs checked (on, by, check_by)")
                continue
            on, by, due = _date(checked.get("on")), checked.get("by"), _date(checked.get("check_by"))
            if on is None or due is None or by not in CHECKERS:
                errors.append(f"{where}: checked needs on and check_by dates and by one of {sorted(CHECKERS)}")
                continue
            if on > today:
                errors.append(f"{where}: checked on {on} is in the future")
            if not on < due <= on + MAX_CHECK_GAP:
                errors.append(f"{where}: the next check ({due}) must come after {on} and within a year")
            if due <= today:
                notes.append(f"{where}: overdue, next check was due {due}")

    for where, nxt in leads:
        if nxt not in ids:
            errors.append(f"{where}: leads_to {nxt!r} is not an entry")
    for gid, count in groups.items():
        if count < 2:
            errors.append(f"group {gid!r} has {count} entries; a group needs two or more")
    if driving:
        for region, found in sorted(driving.items()):
            if len(found) > 1:
                errors.append(f"driving tests: {region} has {len(found)} entries: {', '.join(found)}")
        missing = sorted(STATES - set(driving))
        if missing:
            errors.append(f"driving tests: no entry for {', '.join(missing)}")
        if "US" in driving:
            errors.append("driving tests: each one belongs to a state, not 'US'")
    for sid in sorted(set(sources) - used):
        errors.append(f"sources.json: {sid!r} is not used by any entry")
    return errors, notes


def gaps(files: dict[str, dict]) -> list[str]:
    """Entries with no free way to learn them and nothing of ours."""
    return [
        f"{fname}: {e['id']} ({e.get('name')})"
        for fname, doc in files.items()
        for e in doc.get("entries") or []
        if not e.get("free_ways") and not e.get("ours")
    ]


def load(folder: Path) -> tuple[dict, dict[str, dict]]:
    sources = json.loads((folder / "sources.json").read_text(encoding="utf-8"))
    files = {
        p.name: json.loads(p.read_text(encoding="utf-8"))
        for p in sorted(folder.glob("*.json"))
        if p.name != "sources.json"
    }
    return sources, files


def check(folder: Path, ctx: Context, today: date) -> tuple[list[str], list[str], dict[str, dict]]:
    sources_doc, files = load(folder)
    errors, sources = check_sources(sources_doc, ctx)
    entry_errors, notes = check_entries(files, sources, ctx, today)
    return errors + entry_errors, notes, files


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dir", type=Path, default=DIRECTORY)
    parser.add_argument("--gaps", action="store_true", help="list entries with nothing to learn from")
    args = parser.parse_args(argv)
    errors, notes, files = check(args.dir, Context.from_repo(), date.today())
    total = sum(len(d.get("entries") or []) for d in files.values())
    for n in notes:
        print(f"note: {n}")
    if args.gaps:
        found = gaps(files)
        print(f"Gaps (nothing to learn from yet): {len(found)}")
        for g in found:
            print(f"  {g}")
    if errors:
        for e in errors:
            print(f"error: {e}", file=sys.stderr)
        print(f"Topic directory: {len(errors)} problem(s) in {total} entries.", file=sys.stderr)
        return 1
    print(f"Topic directory OK: {total} entries in {len(files)} files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
