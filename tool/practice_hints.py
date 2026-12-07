#!/usr/bin/env python3
"""Check (or rewrite) the practice hint map (Phase 6, help when stuck).

`content/hints/practice_hints.json` points a lesson practice question at
existing Bridge blocks (`content/bridges/`): one `teach` block shown as "A
reminder" and, optionally, one `examples` block shown as "A worked example".
It holds references only, never teaching text, so a hint is always reviewed
Bridge content.

The app finds a question by a fingerprint of its prompt (the database row has
no practice key): SHA-256 of the prompt with whitespace collapsed and the
importer's "Answer with a number." line removed. `promptFingerprint` in
`lib/models/learning_support/practice_hint.dart` must agree with
`fingerprint` here (a shared test vector checks both).

Checks:
  * every entry names an approved practice item whose prompt, as it appears in
    the published manifest, has the recorded fingerprint;
  * no fingerprint matches a held-out check (held-out checks never get hints);
  * the Bridge exists, the reminder is one of its `teach` blocks and the
    example one of its `examples` blocks;
  * the worked example does not contain the question's answer: no number in it
    equals the correct value, and for a choice question it does not contain the
    correct option's text;
  * no item or fingerprint appears twice.

    python tool/practice_hints.py           # check
    python tool/practice_hints.py --write   # refresh the recorded fingerprints
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from collections import Counter
from decimal import Decimal, InvalidOperation
from functools import lru_cache
from pathlib import Path

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parent))
import verify_held_out_items as ho  # noqa: E402
import verify_practice_items as vp  # noqa: E402

REPO = ho.REPO
HINTS = REPO / "content" / "hints" / "practice_hints.json"
BRIDGES = REPO / "content" / "bridges"
NUMERIC_LINE = "Answer with a number."
_NUMBER = re.compile(r"-?\d[\d,]*(?:\.\d+)?|-?\.\d+")


def normalize_prompt(prompt: str) -> str:
    """Whitespace collapsed, the importer's number line removed."""
    text = " ".join(str(prompt).split())
    if text.endswith(NUMERIC_LINE):
        text = text[: -len(NUMERIC_LINE)].rstrip()
    return text


def fingerprint(prompt: str) -> str:
    return hashlib.sha256(normalize_prompt(prompt).encode("utf-8")).hexdigest()


def numbers_in(text: str) -> set[Decimal]:
    out: set[Decimal] = set()
    for raw in _NUMBER.findall(text):
        try:
            out.add(Decimal(raw.replace(",", "")))
        except InvalidOperation:
            continue
    return out


@lru_cache(maxsize=1)
def practice_items() -> dict[str, dict]:
    """Approved practice items by id, with the prompt as published."""
    out: dict[str, dict] = {}
    for path in sorted(vp.PRACTICE.glob("*.yaml")):
        data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
        manifest = ho.published_manifest(data.get("source_release_id", ""), data.get("manifest"))
        published = {q["id"]: q for qs in vp.manifest_items(manifest).values()
                     for q in qs if q.get("id")}
        for item in data.get("items") or []:
            if not vp.is_approved(item):
                continue
            iid = item["id"]
            shown = published.get(iid, {}).get("prompt") or vp.expected_prompt(item)
            out[iid] = {**item, "published_prompt": shown}
    return out


@lru_cache(maxsize=1)
def held_out_fingerprints() -> frozenset[str]:
    prints = set()
    for path in sorted(ho.DRAFTS.glob("*.yaml")):
        data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
        for item in data.get("items") or []:
            prints.add(fingerprint(item.get("prompt", "")))
    return frozenset(prints)


def bridges() -> dict[str, dict]:
    out = {}
    for path in sorted(BRIDGES.glob("*.bridge.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        out[data["bridge_id"]] = data
    return out


def answer_texts(item: dict) -> tuple[set[Decimal], list[str]]:
    """The correct value(s) and, for a choice item, the correct option text."""
    spec = item.get("scoring_spec") or {}
    values: set[Decimal] = set()
    if "correct_value" in spec:
        values |= numbers_in(str(spec["correct_value"]))
    options = (item.get("response_spec") or {}).get("options") or []
    texts: list[str] = []
    idx = spec.get("correct_index")
    if isinstance(idx, int) and 0 <= idx < len(options):
        texts.append(" ".join(str(options[idx]).split()))
    return values, texts


def check(doc: dict) -> list[str]:
    problems: list[str] = []
    items = practice_items()
    held = held_out_fingerprints()
    library = bridges()
    entries = doc.get("entries")
    if doc.get("hints_version") != 1:
        problems.append("hints_version must be 1")
    if not isinstance(entries, list) or not entries:
        return problems + ["entries must be a non-empty list"]

    for key in ("practice_item", "prompt_sha256"):
        for value, n in Counter(e.get(key) for e in entries).items():
            if n > 1:
                problems.append(f"{key} {value!r} appears {n} times")

    for e in entries:
        iid = e.get("practice_item")
        item = items.get(iid)
        if item is None:
            problems.append(f"{iid}: not an approved practice item")
            continue
        expected = fingerprint(item["published_prompt"])
        if e.get("prompt_sha256") != expected:
            problems.append(f"{iid}: prompt_sha256 is stale (run --write)")
        if expected in held:
            problems.append(f"{iid}: prompt matches a held-out check")
        bridge = library.get(e.get("bridge_id"))
        if bridge is None:
            problems.append(f"{iid}: unknown bridge {e.get('bridge_id')!r}")
            continue
        teach = {b["block_id"]: b for b in bridge.get("teach") or []}
        examples = {b["block_id"]: b for b in bridge.get("examples") or []}
        if e.get("reminder_block") not in teach:
            problems.append(f"{iid}: reminder_block is not a teach block of {bridge['bridge_id']}")
        example_id = e.get("example_block")
        if example_id is None:
            continue
        example = examples.get(example_id)
        if example is None:
            problems.append(f"{iid}: example_block is not an example of {bridge['bridge_id']}")
            continue
        values, texts = answer_texts(item)
        text = example["text"]
        if values & numbers_in(text):
            problems.append(f"{iid}: the worked example contains the answer")
        norm = " ".join(text.split())
        if any(t and t in norm for t in texts):
            problems.append(f"{iid}: the worked example contains the correct option")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--write", action="store_true", help="refresh prompt_sha256 values")
    args = parser.parse_args()
    doc = json.loads(HINTS.read_text(encoding="utf-8"))
    if args.write:
        items = practice_items()
        for e in doc.get("entries") or []:
            item = items.get(e.get("practice_item"))
            if item is not None:
                e["prompt_sha256"] = fingerprint(item["published_prompt"])
        HINTS.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    problems = check(doc)
    for p in problems:
        print(f"ERROR: {p}")
    if problems:
        print(f"Practice hints check FAILED: {len(problems)} problem(s).")
        return 1
    print(f"Practice hints check PASS: {len(doc['entries'])} hint(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
