#!/usr/bin/env python3
"""Checks the Help me figure it out question map (content/figure_it_out/question_map.json).

Figure-it-out plan §3.8 (step FIO-1). Fails when:

- a path from the first question takes more than ``max_taps`` questions;
- an answer, a Skip, a Not sure or a "Show me what you've got so far"
  leads nowhere (a dead end), or a question can't be reached;
- an answer or question has no spoken label, or an answer no picture;
- a tile names an interest area, field (catalog cluster) or job group the
  app doesn't have, or an end names a route the app doesn't have;
- the child path (an answer or question marked "child") can reach an
  outside link, pay, or a question that isn't marked for children;
- a deep dive or hand-off card (plan §4, FIO-4) is incomplete: a deep dive
  offered at a question that has no "Not sure", or naming a card, page or
  check the app doesn't have; a card without what it is, who runs it, one
  to three steps, what to bring back, a way back, an https link or its
  freshness dates; on the child path, anything but a helper's card.

Usage:
  python tool/verify_figure_it_out.py           # check the shipped map
  python tool/verify_figure_it_out.py --map F   # check another file
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAP = ROOT / "content" / "figure_it_out" / "question_map.json"
MIGRATIONS = ROOT / "supabase" / "migrations"
JOB_WORDS = ROOT / "assets" / "onet" / "onet_31_0_job_words.json"
JOB_FINDER = ROOT / "assets" / "onet" / "onet_31_0_job_finder.json"
ROUTER = ROOT / "lib" / "providers" / "router_provider.dart"

# What each kind of question needs. Answers carry their own "next"; the
# other kinds go on to the question's "next" once the learner continues.
KINDS = {
    "pick_one": {"answers": True, "next": False},
    "pick_many": {"answers": True, "next": True},
    "pick_tiles": {"answers": False, "next": True},
    "suggestions": {"answers": False, "next": True},
    "search": {"answers": False, "next": True},
    "pick_topics": {"answers": False, "next": True},
    "pick_state": {"answers": False, "next": True},
    "pick_date": {"answers": False, "next": True},
}
AUDIENCES = {"adult", "child", "any"}
PAY = {"never", "adults_only"}


class Context:
    """What the map may name: cluster slugs, SOC job groups, interest areas
    and app routes."""

    def __init__(self, clusters: set[str], job_groups: set[str], interest_areas: list[str], routes: set[str]):
        self.clusters = clusters
        self.job_groups = job_groups
        self.interest_areas = interest_areas
        self.routes = routes

    @classmethod
    def from_repo(cls) -> "Context":
        clusters: set[str] = set()
        for path in sorted(MIGRATIONS.glob("*.sql")):
            text = path.read_text(encoding="utf-8")
            for block in re.findall(r"insert\s+into\s+(?:public\.)?catalog_clusters\b(.*?)(?:on\s+conflict|;)",
                                    text, flags=re.IGNORECASE | re.DOTALL):
                values = re.split(r"\bvalues\b", block, maxsplit=1, flags=re.IGNORECASE)[-1]
                # Each row starts "(<id>, '<slug>'"; the id may be a
                # variable, a quoted uuid or gen_random_uuid().
                clusters.update(re.findall(
                    r"\(\s*(?:gen_random_uuid\(\)|[^,()]+),\s*'([a-z0-9_-]+)'", values))
        words = json.loads(JOB_WORDS.read_text(encoding="utf-8"))
        job_groups = {j["code"][:2] for j in words["jobs"]}
        areas = json.loads(JOB_FINDER.read_text(encoding="utf-8"))["interest_areas"]
        routes = set(re.findall(r"path:\s*'(/[^']*)'", ROUTER.read_text(encoding="utf-8")))
        return cls(clusters, job_groups, areas, routes)


# What a suggestions question lists. Left out: directions (jobs or goals,
# from what it's for). "goal_jobs": the jobs the picked goal leads to.
SUGGEST = {None, "jobs", "goals", "credentials", "goal_jobs"}

# Deep dives and hand-off cards (plan §4).
BACK_WAYS = {"areas", "job", "goal", "tiles", "none"}
IN_APP = {"schools": "/schools-programs", "training": "/training-apprenticeships",
          "paying": "/paying-for-school", "job_page": "/taxonomy/occupation/:code",
          "goal_check": "/target/:targetId"}
OURS = {"interest_quiz", "work_values", "self_check"}
CHECKERS = {"ai", "person"}
HAND_OFF_AUDIENCES = {"adult", "helper"}


def _resolve(map_: dict, qid: str, q: dict) -> dict:
    """A question with "use" takes the template's kind, text and answers;
    its own next/skip/so_far/flags win."""
    if "use" not in q:
        return q
    base = dict(map_.get("templates", {}).get(q["use"], {}))
    answers = [dict(a) for a in base.get("answers", [])]
    merged = {**base, **{k: v for k, v in q.items() if k != "use"}}
    if base.get("kind") == "pick_one":
        for a in answers:
            a.setdefault("next", q.get("next"))
    merged["answers"] = answers
    return merged


def _target_ok(target, questions: dict, ends: dict) -> bool:
    if not isinstance(target, str):
        return False
    if target.startswith("end:"):
        return target[4:] in ends
    return target in questions


def _edges(q: dict, *, child_only: bool = False) -> list[str]:
    """Where a question can lead. With child_only, answers marked "teen"
    are left out (they leave the child path on purpose)."""
    out = []
    for key in ("next", "skip", "not_sure"):
        if q.get(key):
            out.append(q[key])
    out.append(q.get("so_far", "end:plan_card"))
    for a in q.get("answers", []):
        if child_only and a.get("teen"):
            continue
        if a.get("next"):
            out.append(a["next"])
    return out


def check(map_: dict, ctx: Context) -> list[str]:
    problems: list[str] = []
    questions_raw = map_.get("questions", {})
    ends = map_.get("ends", {})
    start = map_.get("start")
    max_taps = map_.get("max_taps")

    if map_.get("schema_version") != 1:
        problems.append("schema_version must be 1")
    if not isinstance(max_taps, int) or max_taps < 1:
        problems.append("max_taps must be a positive number")
        max_taps = 6
    if map_.get("interest_areas") != ctx.interest_areas:
        problems.append("interest_areas must match the job finder file's")
    if "plan_card" not in ends:
        problems.append("there must be an end called plan_card (the default 'what you've got so far')")

    # Tiles.
    tile_ids = set()
    for t in map_.get("tiles", []):
        tid = t.get("id", "?")
        if tid in tile_ids:
            problems.append(f"tile {tid}: repeated id")
        tile_ids.add(tid)
        for key in ("label", "spoken", "picture"):
            if not str(t.get(key, "")).strip():
                problems.append(f"tile {tid}: no {key}")
        interests = t.get("interests", [])
        if not 1 <= len(interests) <= 2 or any(i not in ctx.interest_areas for i in interests):
            problems.append(f"tile {tid}: one or two interest areas from {ctx.interest_areas}")
        for f in t.get("fields", []):
            if f not in ctx.clusters:
                problems.append(f"tile {tid}: unknown field {f}")
        for g in t.get("job_groups", []):
            if g not in ctx.job_groups:
                problems.append(f"tile {tid}: no jobs in group {g}")
        if not t.get("fields") and not t.get("job_groups"):
            problems.append(f"tile {tid}: names no field and no job group")
    if len(tile_ids) < 8:
        problems.append(f"only {len(tile_ids)} tiles")

    # Ends.
    for eid, e in ends.items():
        if not str(e.get("label", "")).strip():
            problems.append(f"end {eid}: no label")
        if e.get("audience") not in AUDIENCES:
            problems.append(f"end {eid}: audience must be one of {sorted(AUDIENCES)}")
        if not isinstance(e.get("outside_links"), bool):
            problems.append(f"end {eid}: outside_links must be true or false")
        if e.get("pay") not in PAY:
            problems.append(f"end {eid}: pay must be one of {sorted(PAY)}")
        if "route" in e and e["route"] not in ctx.routes:
            problems.append(f"end {eid}: route {e['route']} is not an app route")

    # Templates.
    for name, tpl in map_.get("templates", {}).items():
        if tpl.get("kind") not in KINDS:
            problems.append(f"template {name}: unknown kind {tpl.get('kind')}")
        for a in tpl.get("answers", []):
            if "next" in a:
                problems.append(f"template {name}: answer {a.get('id')} must not say where it leads")

    # Questions.
    if start not in questions_raw:
        problems.append(f"start {start} is not a question")
        return problems
    questions = {}
    for qid, raw in questions_raw.items():
        if "use" in raw and raw["use"] not in map_.get("templates", {}):
            problems.append(f"{qid}: unknown template {raw['use']}")
            continue
        questions[qid] = _resolve(map_, qid, raw)

    for qid, q in questions.items():
        kind = q.get("kind")
        if kind not in KINDS:
            problems.append(f"{qid}: unknown kind {kind}")
            continue
        for key in ("text", "spoken"):
            if not str(q.get(key, "")).strip():
                problems.append(f"{qid}: no {key}")
        answers = q.get("answers", [])
        if KINDS[kind]["answers"] and not answers:
            problems.append(f"{qid}: a {kind} question needs answers")
        if KINDS[kind]["next"] and not q.get("next"):
            problems.append(f"{qid}: a {kind} question needs next")
        if kind == "suggestions" and q.get("suggest") not in SUGGEST:
            problems.append(f"{qid}: suggest must be one of {sorted(s for s in SUGGEST if s)} or left out")
        if q.get("purpose") and kind != "pick_one":
            problems.append(f"{qid}: only a pick_one question can be a purpose question")
        if kind == "pick_tiles" and not (isinstance(q.get("max"), int) and q["max"] >= 1):
            problems.append(f"{qid}: pick_tiles needs max")
        if qid != start and not q.get("skip"):
            problems.append(f"{qid}: needs a skip (every question after the first can be skipped)")
        seen = set()
        for a in answers:
            aid = a.get("id", "?")
            if aid in seen:
                problems.append(f"{qid}: repeated answer {aid}")
            seen.add(aid)
            for key in ("label", "spoken", "picture"):
                if not str(a.get(key, "")).strip():
                    problems.append(f"{qid}/{aid}: no {key}")
            # Ticked answers (pick_many) go on with the question's next.
            if kind == "pick_many":
                if "next" in a:
                    problems.append(f"{qid}/{aid}: a ticked answer goes on with the question's next")
            elif not a.get("next"):
                problems.append(f"{qid}/{aid}: leads nowhere")
        for target in _edges(q):
            if not _target_ok(target, questions, ends):
                problems.append(f"{qid}: leads to {target}, which doesn't exist")

    problems.extend(check_deep_dives(map_, questions, ctx))
    if problems:
        return problems

    # Reachable, no loops, short enough.
    reached = set()
    longest: dict[str, int] = {}
    visiting: set[str] = set()

    def depth(qid: str) -> int:
        """Questions on the longest path from qid, counting qid."""
        if qid in longest:
            return longest[qid]
        if qid in visiting:
            raise ValueError(qid)
        visiting.add(qid)
        reached.add(qid)
        best = 0
        for t in _edges(questions[qid]):
            if not t.startswith("end:"):
                best = max(best, depth(t))
        visiting.discard(qid)
        longest[qid] = best + 1
        return best + 1

    try:
        taps = depth(start)
    except ValueError as loop:
        return [f"the questions loop back on themselves at {loop}"]
    if taps > max_taps:
        problems.append(f"the longest path has {taps} questions; the limit is {max_taps}")
    for qid in questions:
        if qid not in reached:
            problems.append(f"{qid}: can't be reached from {start}")

    if not any(a.get("next", "").startswith("end:") and ends[a["next"][4:]].get("route", "").startswith("/literacy")
               for a in questions[start].get("answers", [])):
        problems.append(f"{start}: needs the book answer that opens the reading path")

    # The child path: no outside links, no pay, only questions made for it.
    roots: list[str] = []
    for qid, q in questions.items():
        if q.get("child"):
            if not str(q.get("so_far", "")).startswith("end:"):
                problems.append(f"{qid}: a child question must say where 'so far' leads")
            roots.extend(_edges(q, child_only=True))
        for a in q.get("answers", []):
            if a.get("child"):
                roots.append(a["next"])
    seen_child: set[str] = set()
    while roots:
        t = roots.pop()
        if t in seen_child:
            continue
        seen_child.add(t)
        if t.startswith("end:"):
            e = ends[t[4:]]
            if e["outside_links"] or e["pay"] != "never" or e["audience"] == "adult":
                problems.append(f"the child path reaches {t[4:]}, which is not for children")
            continue
        q = questions[t]
        if not q.get("child"):
            problems.append(f"the child path reaches {t}, which is not marked for children")
            continue
        roots.extend(_edges(q, child_only=True))
    return problems


def _date(value) -> date | None:
    try:
        return date.fromisoformat(value) if isinstance(value, str) else None
    except ValueError:
        return None


def check_deep_dives(map_: dict, questions: dict, ctx: Context) -> list[str]:
    """Deep dives, hand-off cards and the Interest Profiler's area tiles."""
    problems: list[str] = []
    dives = map_.get("deep_dives", {})
    hand_offs = map_.get("hand_offs", {})
    if not dives and not hand_offs and "area_tiles" not in map_:
        return problems

    areas = [a.get("id") for a in map_.get("area_tiles", [])]
    if areas != ctx.interest_areas:
        problems.append("area_tiles must be the six interest areas, in order")
    for a in map_.get("area_tiles", []):
        for key in ("label", "detail", "spoken", "picture"):
            if not str(a.get(key, "")).strip():
                problems.append(f"area tile {a.get('id')}: no {key}")

    used: set[str] = set()
    for did, d in dives.items():
        for key in ("label", "spoken", "picture"):
            if not str(d.get(key, "")).strip():
                problems.append(f"deep dive {did}: no {key}")
        helper = d.get("helper") is True
        offered = d.get("offered_at") or []
        if not offered:
            problems.append(f"deep dive {did}: offered nowhere")
        for qid in offered:
            q = questions.get(qid)
            if q is None:
                problems.append(f"deep dive {did}: offered at {qid}, which doesn't exist")
            elif "use" in map_["questions"][qid]:
                problems.append(f"deep dive {did}: {qid} has no 'Not sure' (a level, have, state or date question)")
            elif bool(q.get("child")) != helper:
                problems.append(f"deep dive {did}: at {qid} it must {'' if q.get('child') else 'not '}be a helper's deep dive")
        options = d.get("options") or []
        if not options:
            problems.append(f"deep dive {did}: no options")
        for o in options:
            kinds = [k for k in ("hand_off", "in_app", "ours") if k in o]
            where = f"deep dive {did}/{o.get(kinds[0]) if kinds else '?'}"
            if len(kinds) != 1:
                problems.append(f"{where}: an option is exactly one of hand_off, in_app or ours")
                continue
            for key in ("label", "spoken", "picture"):
                if not str(o.get(key, "")).strip():
                    problems.append(f"{where}: no {key}")
            kind, oid = kinds[0], o[kinds[0]]
            if kind == "hand_off":
                h = hand_offs.get(oid)
                if h is None:
                    problems.append(f"{where}: no hand-off card {oid}")
                    continue
                used.add(oid)
                if helper and h.get("audience") != "helper":
                    problems.append(f"{where}: the child path only offers cards for the helper")
            elif helper:
                problems.append(f"{where}: the child path only offers cards for the helper")
            elif kind == "in_app":
                if oid not in IN_APP:
                    problems.append(f"{where}: unknown in-app page {oid}")
                elif IN_APP[oid] not in ctx.routes:
                    problems.append(f"{where}: {IN_APP[oid]} is not an app route")
            elif oid not in OURS:
                problems.append(f"{where}: unknown check of ours {oid}")

    for hid, h in hand_offs.items():
        where = f"hand-off {hid}"
        if hid not in used:
            problems.append(f"{where}: no deep dive offers it")
        for key in ("name", "picture", "about", "bring_back", "spoken", "checker_label"):
            if not str(h.get(key, "")).strip():
                problems.append(f"{where}: no {key}")
        if "doesn't run this site" not in str(h.get("about", "")):
            problems.append(f"{where}: 'about' must say LearningApp doesn't run this site")
        steps = h.get("steps") or []
        if not 1 <= len(steps) <= 3 or any(not str(x).strip() for x in steps):
            problems.append(f"{where}: one to three steps")
        if h.get("back") not in BACK_WAYS:
            problems.append(f"{where}: back must be one of {sorted(BACK_WAYS)}")
        if h.get("audience") not in HAND_OFF_AUDIENCES:
            problems.append(f"{where}: audience must be one of {sorted(HAND_OFF_AUDIENCES)}")
        if not str(h.get("url", "")).startswith("https://"):
            problems.append(f"{where}: url must start https://")
        if h.get("checked_by") not in CHECKERS:
            problems.append(f"{where}: checked_by must be one of {sorted(CHECKERS)}")
        checked, due = _date(h.get("checked_on")), _date(h.get("check_by"))
        if checked is None or due is None:
            problems.append(f"{where}: checked_on and check_by must be dates (YYYY-MM-DD)")
        elif due <= checked:
            problems.append(f"{where}: check_by must come after checked_on")
        if "broken" in h and not isinstance(h["broken"], bool):
            problems.append(f"{where}: broken must be true or false")
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--map", type=Path, default=MAP)
    args = parser.parse_args(argv)
    map_ = json.loads(args.map.read_text(encoding="utf-8"))
    problems = check(map_, Context.from_repo())
    for p in problems:
        print(f"ERROR: {p}", file=sys.stderr)
    if problems:
        return 1
    print(f"{args.map.name}: OK ({len(map_['questions'])} questions, {len(map_['tiles'])} tiles)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
