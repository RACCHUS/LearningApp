#!/usr/bin/env python3
"""Owner-run Claude content builder (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md).

Generate once, fix only what fails:
  * `render` turns a prompt pack (content/prompt_packs/) and item inputs into
    Message Batch requests under content/builds/<slug>/requests/. An item
    whose fingerprint (pack version, model settings, prompt text and inputs)
    already has an accepted output is skipped, so nothing is paid for twice.
    The rendered file is reviewed in a PR before anything is sent.
  * `call` sends one action to the claude-builder Edge Function (used by the
    approval-gated workflow .github/workflows/claude-builder.yml). It needs
    SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in the environment.
  * `import` checks results against the pack's output schema and checks,
    writes each output with its provenance, and records the outcome in the
    build's ledger.json.
  * `blind` renders blind-answer requests for accepted practice items.
  * `score` scores a build (the evaluation set uses it before a pack, model
    or effort change is adopted).
  * `check-packs` validates every pack (CI).
  * `estimate` prints the worst case a request file will reserve.

No network except `call`. Prompts and results are never printed by `call`.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.request
from datetime import date
from pathlib import Path
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parent.parent
PACKS = ROOT / "content" / "prompt_packs"

MODELS = {"claude-sonnet-5-5", "claude-haiku-5-5", "claude-opus-5-5"}
EFFORTS = {"low", "medium", "high"}
# List prices in micro-dollars per million tokens (private.ai_claude_prices).
PRICES = {
    "claude-haiku-5-5": {"input": 100_000, "output": 500_000},
    "claude-sonnet-5-5": {"input": 2_000_000, "output": 10_000_000},
    "claude-opus-5-5": {"input": 4_000_000, "output": 20_000_000},
}
MAX_OUTPUT_TOKENS = 32_000
MAX_PROMPT_TOKENS = 100_000
MAX_REQUESTS = 1000
CUSTOM_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
LABEL = re.compile(r"^[A-Za-z0-9][A-Za-z0-9 ._:/-]{0,79}$")
PLACEHOLDER = re.compile(r"\{([a-z][a-z0-9_]*)\}")
PACK_FIELDS = {
    "id", "version", "kind", "model", "effort", "max_tokens", "thinking", "inputs",
    "system", "examples", "task", "output_schema", "checks",
}
KNOWN_CHECKS = {
    "non_empty", "options_count", "options_unique", "misconceptions_count",
    "support_known", "sympy_verify", "banned_phrases",
    "equals_input", "count_between", "each_support_known", "facts_covered", "titles_unique",
    "concept_map", "lesson", "item_set",
}
SCHEMA_KEYS = {"type", "properties", "required", "additionalProperties", "items", "enum", "anyOf"}


# --------------------------------------------------------------------------
# Packs
# --------------------------------------------------------------------------

def load_pack(path: Path) -> dict[str, Any]:
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def find_pack(pack_id: str, packs_dir: Path = PACKS) -> dict[str, Any]:
    path = packs_dir / f"{pack_id}.yaml"
    if not path.exists():
        raise SystemExit(f"no prompt pack {pack_id} in {packs_dir}")
    return load_pack(path)


def _schema_errors(schema: Any, where: str) -> list[str]:
    """Only what structured outputs accept, and additionalProperties false."""
    errors: list[str] = []
    if not isinstance(schema, dict):
        return [f"{where}: schema must be a mapping"]
    for key in schema:
        if key not in SCHEMA_KEYS:
            errors.append(f"{where}: '{key}' is not used by our packs (structured outputs limits)")
    if "anyOf" in schema:
        for i, sub in enumerate(schema["anyOf"]):
            errors += _schema_errors(sub, f"{where}.anyOf[{i}]")
        return errors
    kind = schema.get("type")
    if kind == "object":
        if schema.get("additionalProperties") is not False:
            errors.append(f"{where}: objects need additionalProperties: false")
        props = schema.get("properties") or {}
        for name in schema.get("required") or []:
            if name not in props:
                errors.append(f"{where}: required '{name}' is not a property")
        for name, sub in props.items():
            errors += _schema_errors(sub, f"{where}.{name}")
    elif kind == "array":
        errors += _schema_errors(schema.get("items"), f"{where}[]")
    elif kind not in {"string", "integer", "number", "boolean", "null"}:
        errors.append(f"{where}: unknown type {kind!r}")
    return errors


def validate_pack(pack: Any, file_stem: str | None = None) -> list[str]:
    if not isinstance(pack, dict):
        return ["pack must be a mapping"]
    errors = [f"unknown field '{k}'" for k in pack if k not in PACK_FIELDS]
    for field in ("id", "version", "kind", "model", "effort", "max_tokens", "inputs", "system", "task",
                  "output_schema"):
        if field not in pack:
            errors.append(f"missing '{field}'")
    if errors:
        return errors
    if file_stem is not None and pack["id"] != file_stem:
        errors.append(f"id {pack['id']!r} must match the file name {file_stem!r}")
    if not re.fullmatch(r"[a-z][a-z0-9_]{1,39}", str(pack["id"])):
        errors.append("id must be lowercase letters, digits and underscores")
    if not isinstance(pack["version"], int) or pack["version"] < 1:
        errors.append("version must be a whole number from 1")
    if pack["model"] not in MODELS:
        errors.append(f"model must be one of {sorted(MODELS)}")
    if pack["effort"] not in EFFORTS:
        errors.append(f"effort must be one of {sorted(EFFORTS)}")
    if not isinstance(pack["max_tokens"], int) or not 1 <= pack["max_tokens"] <= MAX_OUTPUT_TOKENS:
        errors.append(f"max_tokens must be 1 to {MAX_OUTPUT_TOKENS}")
    thinking = pack.get("thinking", "adaptive")
    if thinking not in {"adaptive", "off"}:
        errors.append("thinking must be adaptive or off")
    if thinking == "off" and pack["model"] != "claude-haiku-5-5":
        errors.append("thinking off is only for Haiku (Sonnet 5.5 rejects it, Opus cannot)")
    inputs = pack["inputs"]
    if not isinstance(inputs, list) or not all(isinstance(i, str) for i in inputs):
        errors.append("inputs must be a list of names")
        inputs = []
    used = set(PLACEHOLDER.findall(str(pack["task"])))
    for name in inputs:
        if name not in used:
            errors.append(f"input '{name}' is not used in task")
    for name in used - set(inputs):
        errors.append(f"task uses {{{name}}}, which is not an input")
    for i, example in enumerate(pack.get("examples") or []):
        if not isinstance(example, dict) or set(example) != {"label", "text"}:
            errors.append(f"examples[{i}] needs exactly label and text")
    errors += _schema_errors(pack["output_schema"], "output_schema")
    if pack["output_schema"].get("type") != "object":
        errors.append("output_schema must be an object")
    for check in pack.get("checks") or []:
        if not isinstance(check, dict) or len(check) != 1 or next(iter(check)) not in KNOWN_CHECKS:
            errors.append(f"unknown check {check!r}")
    return errors


def check_packs(packs_dir: Path = PACKS) -> int:
    failures = 0
    files = sorted(packs_dir.glob("*.yaml"))
    for path in files:
        for error in validate_pack(load_pack(path), path.stem):
            print(f"{path.relative_to(ROOT) if path.is_relative_to(ROOT) else path}: {error}")
            failures += 1
    print(f"prompt packs: {len(files)} checked, {failures} problem(s)")
    return 1 if failures else 0


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------

def _canonical(value: Any) -> str:
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(",", ":"))


def fingerprint(pack: dict[str, Any], inputs: dict[str, Any]) -> str:
    """Changes when anything that shapes the reply changes."""
    shaped = {k: pack.get(k) for k in sorted(PACK_FIELDS - {"checks"})}
    return hashlib.sha256(_canonical({"pack": shaped, "inputs": inputs}).encode("utf-8")).hexdigest()[:32]


def custom_id(pack: dict[str, Any], item_id: str) -> str:
    raw = re.sub(r"[^A-Za-z0-9_-]", "-", f"{pack['id']}-v{pack['version']}-{item_id}")
    if len(raw) <= 64:
        return raw
    return raw[:51] + "-" + hashlib.sha256(raw.encode("utf-8")).hexdigest()[:12]


def _input_text(value: Any) -> str:
    if isinstance(value, list):
        return "\n".join(str(v) for v in value)
    return str(value)


def render_params(pack: dict[str, Any], inputs: dict[str, Any]) -> dict[str, Any]:
    missing = [name for name in pack["inputs"] if name not in inputs]
    if missing:
        raise ValueError(f"missing inputs {missing}")
    task = PLACEHOLDER.sub(
        lambda m: _input_text(inputs[m.group(1)]) if m.group(1) in pack["inputs"] else m.group(0),
        pack["task"],
    )
    system = pack["system"].strip()
    examples = pack.get("examples") or []
    if examples:
        blocks = "\n".join(
            f'<example label="{e["label"]}">\n{e["text"].strip()}\n</example>' for e in examples
        )
        system += f"\n\n<examples>\n{blocks}\n</examples>"
    params: dict[str, Any] = {
        "model": pack["model"],
        "max_tokens": pack["max_tokens"],
        # Fixed for the whole pack, so it is cached (1 hour: batches can take
        # longer than 5 minutes). Shorter than 512 tokens is simply not cached.
        "system": [{"type": "text", "text": system, "cache_control": {"type": "ephemeral", "ttl": "1h"}}],
        "messages": [{"role": "user", "content": task.strip()}],
        "thinking": {"type": "disabled"} if pack.get("thinking") == "off" else {"type": "adaptive"},
        "output_config": {
            "effort": pack["effort"],
            "format": {"type": "json_schema", "schema": pack["output_schema"]},
        },
    }
    return params


def estimate_input_tokens(params: dict[str, Any]) -> int:
    """Same over-estimate as the Edge Function: one token per two characters plus framing."""
    return -(-len(json.dumps(params, ensure_ascii=False, separators=(",", ":"))) // 2) + 2000


def reserve_micros_for_plan(plan: dict[str, tuple[int, int]]) -> int:
    """public.ai_claude_builder_reserve: batch price (half), every prompt token
    priced as a one-hour cache write (twice the input price), full max_tokens."""
    full = 0
    for model, (tokens_in, tokens_out) in plan.items():
        price = PRICES[model]
        full += -(-(2 * tokens_in * price["input"] + tokens_out * price["output"]) // 1_000_000)
    return max((full + 1) // 2, 1)


def estimate_reserve_micros(requests: list[dict[str, Any]]) -> int:
    """The worst case the database reserves for these requests."""
    plan: dict[str, tuple[int, int]] = {}
    for r in requests:
        p = r["params"]
        tokens_in, tokens_out = plan.get(p["model"], (0, 0))
        plan[p["model"]] = (tokens_in + estimate_input_tokens(p), tokens_out + p["max_tokens"])
    return reserve_micros_for_plan(plan)


def load_ledger(build: Path) -> dict[str, Any]:
    path = build / "ledger.json"
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return {"items": {}, "batches": []}


def save_ledger(build: Path, ledger: dict[str, Any]) -> None:
    (build / "ledger.json").write_text(json.dumps(ledger, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def load_items(path: Path) -> list[dict[str, Any]]:
    data = yaml.safe_load(path.read_text(encoding="utf-8"))
    items = data.get("items") if isinstance(data, dict) else None
    if not isinstance(items, list) or not items:
        raise SystemExit(f"{path}: needs a non-empty 'items' list")
    seen: set[str] = set()
    for item in items:
        if not isinstance(item, dict) or not isinstance(item.get("id"), str) or not isinstance(
                item.get("inputs"), dict):
            raise SystemExit(f"{path}: every item needs an id and inputs")
        if item["id"] in seen:
            raise SystemExit(f"{path}: duplicate item id {item['id']}")
        seen.add(item["id"])
    return items


def render(build: Path, pack: dict[str, Any], items: list[dict[str, Any]], label: str,
           include_pending: bool = False) -> Path | None:
    if not LABEL.fullmatch(label):
        raise SystemExit("label: letters, digits, spaces and ._:/- only, up to 80 characters")
    ledger = load_ledger(build)
    requests = []
    for item in items:
        key = f"{pack['id']}:{item['id']}"
        print_id = item["id"]
        fp = fingerprint(pack, item["inputs"])
        known = ledger["items"].get(key)
        if known and known.get("fingerprint") == fp:
            if known.get("status") == "accepted":
                continue  # generated once already; nothing changed
            if known.get("status") == "pending" and not include_pending:
                continue  # already in a request file; resend only on purpose
        params = render_params(pack, item["inputs"])
        if estimate_input_tokens(params) > MAX_PROMPT_TOKENS:
            raise SystemExit(f"{print_id}: prompt too large for one request")
        cid = custom_id(pack, item["id"])
        requests.append({"custom_id": cid, "params": params})
        ledger["items"][key] = {
            "fingerprint": fp,
            "status": "pending",
            "custom_id": cid,
            "pack": pack["id"],
            "pack_version": pack["version"],
            "model": pack["model"],
            "item": item["id"],
            "inputs": item["inputs"],
        }
    if not requests:
        print("nothing to render: every item is accepted or already waiting in a request file "
              "(--include-pending renders waiting items again)")
        return None
    if len(requests) > MAX_REQUESTS:
        raise SystemExit(f"{len(requests)} requests: split into batches of at most {MAX_REQUESTS}")
    out_dir = build / "requests"
    out_dir.mkdir(parents=True, exist_ok=True)
    n = len(list(out_dir.glob(f"{pack['id']}-v{pack['version']}-*.json"))) + 1
    out = out_dir / f"{pack['id']}-v{pack['version']}-{n}.json"
    out.write_text(json.dumps({"label": label, "requests": requests}, indent=2, ensure_ascii=False) + "\n",
                   encoding="utf-8")
    for r in requests:
        for entry in ledger["items"].values():
            if entry.get("custom_id") == r["custom_id"]:
                entry["request_file"] = out.relative_to(build).as_posix()
    save_ledger(build, ledger)
    micros = estimate_reserve_micros(requests)
    print(f"wrote {out} ({len(requests)} requests); worst case reserved: ${micros / 1e6:.4f}")
    return out


# --------------------------------------------------------------------------
# Checking replies
# --------------------------------------------------------------------------

def schema_problems(value: Any, schema: dict[str, Any], where: str = "$") -> list[str]:
    if "anyOf" in schema:
        if any(not schema_problems(value, sub, where) for sub in schema["anyOf"]):
            return []
        return [f"{where}: matches none of the allowed shapes"]
    kind = schema.get("type")
    checks = {
        "object": lambda v: isinstance(v, dict),
        "array": lambda v: isinstance(v, list),
        "string": lambda v: isinstance(v, str),
        "integer": lambda v: isinstance(v, int) and not isinstance(v, bool),
        "number": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool),
        "boolean": lambda v: isinstance(v, bool),
        "null": lambda v: v is None,
    }
    if kind in checks and not checks[kind](value):
        return [f"{where}: expected {kind}"]
    if "enum" in schema and value not in schema["enum"]:
        return [f"{where}: {value!r} is not allowed"]
    problems: list[str] = []
    if kind == "object":
        props = schema.get("properties") or {}
        for name in schema.get("required") or []:
            if name not in value:
                problems.append(f"{where}.{name}: missing")
        for name, sub in value.items():
            if name not in props:
                problems.append(f"{where}.{name}: not expected")
            else:
                problems += schema_problems(sub, props[name], f"{where}.{name}")
    elif kind == "array":
        for i, sub in enumerate(value):
            problems += schema_problems(sub, schema.get("items") or {}, f"{where}[{i}]")
    return problems


SYMPY_NAMES = {
    "Rational", "Integer", "Float", "sqrt", "pi", "E", "I", "oo", "log", "exp", "sin", "cos", "tan",
    "Abs", "factorial", "binomial", "floor", "ceiling", "Min", "Max", "round", "abs", "gcd", "lcm",
}
SYMPY_TEXT = re.compile(r"^[0-9A-Za-z_+\-*/().,\s]{1,200}$")


def _sympy_value(text: str):
    """A SymPy value from model text, refusing anything but numbers and listed functions."""
    import sympy

    if not SYMPY_TEXT.fullmatch(text) or "__" in text:
        raise ValueError(f"not a plain expression: {text!r}")
    for name in re.findall(r"[A-Za-z_][A-Za-z0-9_]*", text):
        if name not in SYMPY_NAMES:
            raise ValueError(f"name {name!r} is not allowed")
    names = {n: getattr(sympy, n) for n in SYMPY_NAMES if n not in ("round", "abs")}
    names["round"] = _sympy_round
    names["abs"] = sympy.Abs
    return sympy.sympify(text, locals=names, rational=True)


def _sympy_round(value, places=0):
    """Round half away from zero to a number of decimal places, exactly (money answers)."""
    import sympy

    places = int(places)
    scaled = sympy.nsimplify(value) * sympy.Integer(10) ** places
    sign = -1 if scaled < 0 else 1
    return sign * sympy.floor(abs(scaled) + sympy.Rational(1, 2)) / sympy.Integer(10) ** places


OPTION_NUMBER = re.compile(r"^[\s$\\]*(-?[0-9][0-9,{}]*(?:\.[0-9]+)?)\s*(\\?%)?[\s$]*$")


def option_decimals(text: str) -> int:
    """How many decimal places a number-only option shows ("$8.24\\%$" shows 2)."""
    match = OPTION_NUMBER.match(OPTION_LETTER.sub(r"\1", str(text).replace("\\$", "$")))
    if not match or "." not in match.group(1):
        return 0
    return len(match.group(1).split(".")[1])


OPTION_LETTER = re.compile(r"^(\s*\$?\s*)[A-Za-z]\s*=\s*")


def shown_number(option: str, verify_text: str):
    """(value, decimal places) of the number an option shows, or None. A number-only option
    shows itself; an option with words shows its verify value when that value is a plain decimal
    written in the option ("About 81.7 inches" with "81.7")."""
    import sympy

    if option_number(option) is not None:
        return option_number(option), option_decimals(option)
    plain = str(verify_text).strip()
    if re.fullmatch(r"-?[0-9]+(\.[0-9]+)?", plain) and re.search(
            r"(?<![0-9.])" + re.escape(plain) + r"(?![0-9])", visible_text(str(option)).replace(",", "")):
        return sympy.Rational(plain), len(plain.split(".")[1]) if "." in plain else 0
    return None


def option_number(text: str):
    """The number an option shows, when the option is only a number: digits with $, commas
    or %, or a fraction such as "$\\frac{2}{15}$", optionally after "x =" ("$t=8$")."""
    import sympy

    text = OPTION_LETTER.sub(r"\1", str(text).replace("\\$", "$"))
    fraction = re.fullmatch(r"\s*\$?\s*(-?)\s*\\[dt]?frac\{\s*(-?[0-9]+)\s*\}\{\s*(-?[0-9]+)\s*\}\s*\$?\s*", text) \
        or re.fullmatch(r"\s*\$?\s*(-?)\s*\\[dt]?frac([0-9])([0-9])\s*\$?\s*", text)
    if fraction:
        sign, top, bottom = fraction.groups()
        if int(bottom) == 0:
            return None
        return sympy.Rational(int(top), int(bottom)) * (-1 if sign else 1)
    match = OPTION_NUMBER.match(text)
    if not match:
        return None
    return sympy.Rational(re.sub(r"[,{}]", "", match.group(1)))


def repair_output(pack: dict[str, Any], output: Any) -> list[str]:
    """Fix one known, content-neutral slip in place and say what was fixed.

    Seen in the first evaluation round (4 of 20): the model wrote one
    misconception per option, with a blank or "this is the correct answer"
    in the keyed option's slot, instead of one per wrong option. Only that
    exact shape is repaired: the keyed slot is dropped and the rest keep
    their order. Anything else is left for the checks to fail.
    """
    if not isinstance(output, dict):
        return []
    sets = {"lesson": "questions", "item_set": "items"}
    field = next((sets[name] for c in pack.get("checks") or [] for name in c if name in sets), None)
    if field:
        notes = []
        for i, q in enumerate(output.get(field) or []):
            if isinstance(q, dict) and _repair_misconceptions(q, 3):
                notes.append(f"{field}[{i}]: dropped the keyed option's misconception slot")
        return notes
    wanted = next((c["misconceptions_count"] for c in pack.get("checks") or []
                   if "misconceptions_count" in c), None)
    if wanted is None:
        return []
    if _repair_misconceptions(output, wanted):
        return ["dropped the keyed option's misconception slot (one note per option was written)"]
    return []


def _repair_misconceptions(output: dict[str, Any], wanted: int) -> bool:
    notes, options, key = output.get("misconceptions"), output.get("options"), output.get("correct_index")
    if (not isinstance(notes, list) or not isinstance(options, list)
            or not isinstance(key, int) or len(notes) != len(options) or len(notes) != wanted + 1
            or not 0 <= key < len(notes)):
        return False
    slot = str(notes[key]).strip().lower()
    if slot and "correct" not in slot:
        return False
    output["misconceptions"] = [n for i, n in enumerate(notes) if i != key]
    return True


# The app's lesson renderer (lib/widgets/lesson/blocks/markdown_math.dart) reads math the
# Pandoc way: no space just inside either `$`, and a closing `$` is not followed by a digit,
# so "$5 and $10" stays text; inside math `\$` is a dollar sign. Mirrored here to catch text
# that would be read as math.
APP_MATH = re.compile(r"\$\$(?!\s)((?:\\\$|[^$])+?)(?<!\s)\$\$|\$(?!\s)((?:\\\$|[^$\n])+?)(?<!\s)\$(?!\d)")


def prose_in_math(text: str) -> list[str]:
    """Math spans (as the app reads them) that contain running words: usually money
    written as a bare `$` that pairs with another `$` further on."""
    found = []
    for match in APP_MATH.finditer(str(text).replace("\\$", "")):
        span = match.group(1) or match.group(2)
        bare = re.sub(r"\\(?:text|mathrm|textbf|operatorname)\{[^}]*\}|\\[A-Za-z]+", " ", span)
        if re.search(r"[A-Za-z]{3,}\s+[A-Za-z]{3,}", bare):
            found.append(span[:40])
    return found


def visible_text(text: str) -> str:
    """Roughly what a learner sees: LaTeX markup and `$` removed, so "$\\frac{15}{7}$" counts as "15/7"."""
    out = str(text).replace("\\$", "S")
    out = re.sub(r"\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}", r"\1/\2", out)
    out = re.sub(r"\\(?:text|mathrm|textbf|operatorname)\{([^{}]*)\}", r"\1", out)
    out = re.sub(r"\\[A-Za-z]+", "x", out)
    return re.sub(r"[${}^_]", "", out).strip()


DRAFT_REMARK = re.compile(r"(?i)\bwait\s*[,:!]|\.\.\.\s*wait\b|\blet me (?:re)?check\b|\bcheck the options again\b"
                          r"|\bre-?check\b|\bcheck carefully\b|\brecompute\b|\bis not (?:listed|an option)\b"
                          r"|\bnot a listed\b|\bwait is not needed\b|\.\.\.\s*(?:check|in fact)\b")
# Markup that only works inside math, seen outside it: the learner would see "{,}", "\$" or "\frac".
MARKUP_OUTSIDE_MATH = re.compile(r"\{,\}|\\\$|\$\$\d|\\(?:frac|times|cdot|le|ge|neq|circ|pi)\b")


def shown_option_problems(q: dict[str, Any]) -> list[str]:
    """What the learner sees: number-only options must differ, and must be checked."""
    import sympy

    problems = []
    options = q.get("options") or []
    numbers = [option_number(o) for o in options]
    for i, a in enumerate(numbers):
        for j in range(i):
            if a is not None and numbers[j] is not None and sympy.simplify(a - numbers[j]) == 0:
                problems.append(f"options {j} and {i} show the same number")
    if any(not str(m).strip() for m in q.get("misconceptions") or []):
        problems.append("a misconception is blank")
    if any(str(o).rstrip().endswith(("...", "\u2026")) for o in options):
        problems.append("an option ends with '...'")
    return problems


def table_pipe_problems(text: str) -> list[str]:
    """A bare `|` inside math in a Markdown table row splits the cell; use \\mid or \\lvert."""
    found = []
    for line in str(text).splitlines():
        if line.strip().startswith("|"):
            for match in APP_MATH.finditer(line.replace("\\$", "S")):
                span = match.group(1) or match.group(2)
                if re.search(r"(?<!\\)\|", span):
                    found.append(span[:30])
    return found


LESSON_SECTION_KINDS = ("explanation", "worked_example", "real_world", "comparison_table", "pitfalls",
                        "key_idea", "summary")
QUESTION_CHECKS = [{"options_count": 4}, {"options_unique": True}, {"misconceptions_count": 3},
                   {"sympy_verify": True}, {"banned_phrases": ["all of the above", "none of the above"]}]


def lesson_problems(output: dict[str, Any], inputs: dict[str, Any], arg: dict[str, Any]) -> list[str]:
    """Stage 3: every section kind present, a real table, terms and questions tied
    to the given concepts, every concept checked, each question a sound item."""
    problems: list[str] = []
    concepts = re.findall(r"^- ([a-z0-9-]+):", _input_text(inputs.get("concepts", "")), re.M)
    given = set(concepts)
    kinds = [str(sec.get("kind")) for sec in output.get("sections") or []]
    missing = [k for k in LESSON_SECTION_KINDS if k not in kinds]
    if missing:
        problems.append(f"lesson is missing sections: {missing}")
    for sec in output.get("sections") or []:
        if sec.get("kind") == "comparison_table" and not re.search(r"^\s*\|.*\|\s*$\n^\s*\|[\s:|-]*-{3,}", str(sec.get("text", "")), re.M):
            problems.append("comparison_table has no Markdown table")
        if not str(sec.get("text", "")).strip():
            problems.append(f"section {sec.get('title')!r} is empty")
    terms = output.get("terms") or []
    if len(terms) < 2:
        problems.append("needs at least 2 terms")
    bad_terms = sorted({str(t.get("concept_slug")) for t in terms} - given)
    if bad_terms:
        problems.append(f"terms name concepts that were not given: {bad_terms}")
    questions = output.get("questions") or []
    if len(questions) > arg.get("max_questions", 6):
        problems.append(f"{len(questions)} questions, at most {arg.get('max_questions', 6)}")
    asked = {str(q.get("concept_slug")) for q in questions}
    unasked = [c for c in concepts if c not in asked]
    if unasked:
        problems.append(f"concepts with no question: {unasked}")
    if asked - given:
        problems.append(f"questions name concepts that were not given: {sorted(asked - given)}")
    texts = [(f"section {sec.get('title')!r}", sec.get("text", "")) for sec in output.get("sections") or []]
    texts += [(f"term {t.get('term')!r}", t.get("definition", "")) for t in terms]
    problems += text_problems(texts)
    for i, q in enumerate(questions):
        problems += [f"questions[{i}]: {p}" for p in question_problems(q, inputs, arg)]
    return problems


def text_problems(texts: list[tuple[str, Any]]) -> list[str]:
    """What the learner would see wrongly: words read as math, a table cell broken by
    a '|' inside math, or a drafting remark left in."""
    problems: list[str] = []
    for where, text in texts:
        for span in prose_in_math(text):
            problems.append(f"{where}: words would show as math (write money as \\$): {span!r}")
        for span in table_pipe_problems(text):
            problems.append(f"{where}: a '|' inside math breaks the table cell (use \\mid): {span!r}")
        draft = DRAFT_REMARK.search(str(text))
        if draft:
            problems.append(f"{where}: a drafting remark was left in ({draft.group(0)!r})")
        markup = MARKUP_OUTSIDE_MATH.search(APP_MATH.sub(" ", str(text)))
        if markup:
            problems.append(f"{where}: {markup.group(0)!r} is outside math, so the learner sees it as typed")
    return problems


def question_problems(q: dict[str, Any], inputs: dict[str, Any], arg: dict[str, Any]) -> list[str]:
    """One multiple-choice question: four distinct options, a note per wrong option,
    SymPy agrees with the key, options read as the learner sees them, and no option
    stands out by its length."""
    problems = list(run_checks({"checks": QUESTION_CHECKS}, q, inputs))
    problems += shown_option_problems(q)
    problems += text_problems([("prompt", q.get("prompt", "")), ("explanation", q.get("explanation", ""))]
                              + [("option", o) for o in q.get("options") or []])
    ratio = arg.get("option_length_ratio")
    floor = arg.get("option_length_floor", 16)
    lengths = [len(visible_text(o)) for o in q.get("options") or []]
    if (ratio and lengths and min(lengths) > 0 and max(lengths) / min(lengths) > ratio
            and max(lengths) - min(lengths) >= floor):
        problems.append(f"option lengths differ too much ({max(lengths)}/{min(lengths)})")
    return problems


def _prompt_key(text: Any) -> str:
    return re.sub(r"[^a-z0-9]+", " ", visible_text(str(text)).lower()).strip()


# A question that names an option by its place cannot have its options reordered.
POSITIONAL = re.compile(r"(?i)\b(first|second|third|fourth|last)\s+(option|choice)|\boption\s+(one|two|three|four|[A-D1-4])\b")


def item_set_problems(output: dict[str, Any], inputs: dict[str, Any], arg: dict[str, Any]) -> list[str]:
    """Stage 4: a set of questions for one objective (practice, held-out checks or
    practice-exam candidates). The count asked for, only the given concepts, every
    concept asked about, no repeat of a question the learner has already seen (the
    `avoid` input) or of another in the set, and each question a sound item."""
    problems: list[str] = []
    concepts = re.findall(r"^- ([a-z0-9-]+):", _input_text(inputs.get("concepts", "")), re.M)
    given = set(concepts)
    items = output.get("items") or []
    try:
        wanted = int(str(inputs.get("count", "")).strip())
    except ValueError:
        wanted = None
    if wanted is not None and len(items) != wanted:
        problems.append(f"{len(items)} questions, asked for {wanted}")
    asked = {str(q.get("concept_slug")) for q in items}
    if asked - given:
        problems.append(f"questions name concepts that were not given: {sorted(asked - given)}")
    if arg.get("every_concept", True):
        unasked = [c for c in concepts if c not in asked]
        if unasked:
            problems.append(f"concepts with no question: {unasked}")
    seen_before = {_prompt_key(line[2:]) for line in _input_text(inputs.get("avoid", "")).splitlines()
                   if line.startswith("- ")}
    keys: list[str] = []
    for i, q in enumerate(items):
        key = _prompt_key(q.get("prompt", ""))
        if key in seen_before:
            problems.append(f"items[{i}]: repeats a question the learner has already seen")
        if key in keys:
            problems.append(f"items[{i}]: the same question as items[{keys.index(key)}]")
        keys.append(key)
        if POSITIONAL.search(str(q.get("explanation", ""))):
            problems.append(f"items[{i}]: the explanation names an option by its place (options are reordered)")
        problems += [f"items[{i}]: {p}" for p in question_problems(q, inputs, arg)]
    return problems


def concept_map_problems(output: dict[str, Any], inputs: dict[str, Any], arg: dict[str, Any]) -> list[str]:
    """Stage 2: objective codes match the blueprint in order; every listed slug is
    existing or newly defined; new slugs carry the prefix, are unique, new and
    used; prerequisites are known and never loop."""
    problems: list[str] = []
    codes = re.findall(r"^Objective (\d+\.\d+):", _input_text(inputs.get("blueprint", "")), re.M)
    existing = set(re.findall(r"^- ([a-z0-9-]+):", _input_text(inputs.get("existing", "")), re.M))
    prefix = str(inputs.get("prefix", ""))
    got = [str(o.get("code")) for o in output.get("objectives") or []]
    if got != codes:
        missing = [c for c in codes if c not in got]
        extra = [c for c in got if c not in codes]
        problems.append(f"objective codes do not match the blueprint in order (missing {missing}, extra {extra})")
    new: dict[str, dict[str, Any]] = {}
    for c in output.get("new_concepts") or []:
        slug = str(c.get("slug", ""))
        if slug in new:
            problems.append(f"new concept {slug} is defined twice")
        if slug in existing:
            problems.append(f"new concept {slug} reuses an existing slug")
        if not re.fullmatch(re.escape(prefix) + r"[a-z0-9]+(-[a-z0-9]+)*", slug):
            problems.append(f"new concept {slug!r} does not start with {prefix!r} or is not lowercase-hyphenated")
        new[slug] = c
    known = existing | set(new)
    used: set[str] = set()
    low, high = arg.get("min_per_objective", 1), arg.get("max_per_objective", 99)
    for o in output.get("objectives") or []:
        concepts = o.get("concepts") or []
        if not low <= len(concepts) <= high:
            problems.append(f"objective {o.get('code')}: {len(concepts)} concepts, expected {low} to {high}")
        if len(set(concepts)) != len(concepts):
            problems.append(f"objective {o.get('code')} lists a concept twice")
        unknown = [c for c in concepts if c not in known]
        if unknown:
            problems.append(f"objective {o.get('code')} lists unknown concepts {unknown}")
        used.update(concepts)
    unused = sorted(set(new) - used)
    if unused:
        problems.append(f"new concepts no objective uses: {unused}")
    for slug, c in new.items():
        bad = [p for p in c.get("prerequisites") or [] if p not in known or p == slug]
        if bad:
            problems.append(f"{slug} has unknown or self prerequisites {bad}")
    state: dict[str, int] = {}

    def visit(slug: str, path: list[str]) -> None:
        if state.get(slug) == 2 or slug not in new:
            return
        if state.get(slug) == 1:
            problems.append("prerequisites loop: " + " -> ".join(path[path.index(slug):] + [slug]))
            return
        state[slug] = 1
        for p in new[slug].get("prerequisites") or []:
            visit(p, path + [slug])
        state[slug] = 2

    for slug in new:
        visit(slug, [])
    return problems


def run_checks(pack: dict[str, Any], output: dict[str, Any], inputs: dict[str, Any]) -> list[str]:
    problems: list[str] = []
    for check in pack.get("checks") or []:
        (name, arg), = check.items()
        if name == "non_empty":
            if not str(output.get(arg) or "").strip():
                problems.append(f"{arg} is empty")
        elif name == "options_count":
            if len(output.get("options") or []) != arg:
                problems.append(f"needs exactly {arg} options")
        elif name == "options_unique":
            seen = [re.sub(r"\s+", " ", str(o)).strip().lower() for o in output.get("options") or []]
            if len(set(seen)) != len(seen):
                problems.append("two options are the same")
        elif name == "misconceptions_count":
            if len(output.get("misconceptions") or []) != arg:
                problems.append(f"needs {arg} misconceptions, one per wrong option")
        elif name == "support_known":
            known = set(re.findall(r"\bF\d+\b", _input_text(inputs.get("facts", ""))))
            support = output.get("support") or []
            if not support:
                problems.append("names no supporting fact")
            unknown = [s for s in support if s not in known]
            if unknown:
                problems.append(f"cites facts that were not given: {unknown}")
        elif name == "sympy_verify":
            verify = output.get("verify")
            if verify:
                try:
                    import sympy

                    answer = _sympy_value(verify["expression"])
                    values = [_sympy_value(o) for o in verify["options"]]
                    if len(values) != len(output.get("options") or []):
                        problems.append("verify lists a different number of options")
                    else:
                        # An option that is only a number (with $, commas or %) is checked as the
                        # learner sees it; verify's own copy is used only for options such as
                        # fractions or roots that cannot be read as a plain number.
                        values = [option_number(shown) if option_number(shown) is not None else value
                                  for shown, value in zip(output.get("options") or [], values)]
                        # The number each option shows, if any, and its decimal places: a number-only
                        # option, or one whose verify value is a plain decimal written in the option's
                        # words ("About 81.7 inches" with "81.7").
                        shown_numbers = [shown_number(o, v) for o, v in zip(output.get("options") or [],
                                                                             verify["options"])]
                        key = output["correct_index"]
                        if sympy.simplify(answer - values[key]) != 0:
                            # A key that shows a number may show the answer rounded to the places it
                            # shows; then no other option may round to the same value.
                            if (shown_numbers[key] is None
                                    or _sympy_round(answer, shown_numbers[key][1]) != shown_numbers[key][0]):
                                problems.append("SymPy: the keyed option does not equal the answer")
                            elif any(n is not None and _sympy_round(answer, n[1]) == n[0]
                                     for i, n in enumerate(shown_numbers) if i != key):
                                problems.append("SymPy: another option also rounds to the answer")
                        for i, v in enumerate(values):
                            for j in range(i):
                                if sympy.simplify(v - values[j]) == 0:
                                    problems.append(f"SymPy: options {j} and {i} are equal")
                except Exception as exc:  # noqa: BLE001 - any failure means the check failed
                    problems.append(f"SymPy check failed: {exc}")
        elif name == "equals_input":
            field, input_name = arg
            if str(output.get(field, "")).strip() != str(inputs.get(input_name, "")).strip():
                problems.append(f"{field} is not the {input_name} that was given")
        elif name == "count_between":
            field, low, high = arg
            n = len(output.get(field) or [])
            if not low <= n <= high:
                problems.append(f"{field}: {n}, expected {low} to {high}")
        elif name == "each_support_known":
            known = set(re.findall(r"\b[FC]\d+\b", _input_text(inputs.get("facts", ""))))
            for i, row in enumerate(output.get(arg) or []):
                support = row.get("support") or []
                if not support:
                    problems.append(f"{arg}[{i}] names no outline line")
                unknown = [c for c in support if c not in known]
                if unknown:
                    problems.append(f"{arg}[{i}] cites lines that were not given: {unknown}")
        elif name == "facts_covered":
            wanted = set(re.findall(r"\bF\d+\b", _input_text(inputs.get("facts", ""))))
            used = {c for row in output.get(arg) or [] for c in row.get("support") or []}
            missing = sorted(wanted - used, key=lambda c: int(c[1:]))
            if missing:
                problems.append(f"outline lines no {arg[:-1] if arg.endswith('s') else arg} covers: {missing}")
        elif name == "titles_unique":
            titles = [re.sub(r"\s+", " ", str(row.get("title", ""))).strip().lower() for row in output.get(arg) or []]
            if len(set(titles)) != len(titles):
                problems.append(f"two {arg} have the same title")
        elif name == "concept_map":
            problems += concept_map_problems(output, inputs, arg)
        elif name == "lesson":
            problems += lesson_problems(output, inputs, arg)
        elif name == "item_set":
            problems += item_set_problems(output, inputs, arg)
        elif name == "banned_phrases":
            text = json.dumps(output, ensure_ascii=False).lower()
            for phrase in arg:
                if phrase.lower() in text:
                    problems.append(f"uses '{phrase}'")
    return problems


def load_corrections(build: Path, pack_id: str) -> dict[str, list[dict[str, Any]]]:
    """Owner-reviewed hand corrections for one pack: content/builds/<build>/corrections/<pack>.yaml."""
    path = build / "corrections" / f"{pack_id}.yaml"
    if not path.exists():
        return {}
    by_item: dict[str, list[dict[str, Any]]] = {}
    for entry in (yaml.safe_load(path.read_text(encoding="utf-8")) or {}).get("corrections") or []:
        by_item.setdefault(str(entry["item"]), []).append(entry)
    return by_item


def _resolve(output: Any, at: str) -> tuple[Any, Any]:
    """The container and key for a path such as questions[2].options[1] or sections[title=Recap].text."""
    parts = [p for p in re.split(r"\.(?![^\[]*\])", at) if p]
    node: Any = output
    for n, part in enumerate(parts):
        match = re.fullmatch(r"([A-Za-z_]+)(?:\[([^\]]+)\])?", part)
        if not match:
            raise ValueError(f"bad path part {part!r}")
        name, selector = match.groups()
        last = n == len(parts) - 1
        if selector is None:
            if last:
                return node, name
            node = node[name]
            continue
        items = node[name]
        if "=" in selector:
            field, value = selector.split("=", 1)
            hits = [i for i, x in enumerate(items) if str(x.get(field)) == value]
            if len(hits) != 1:
                raise ValueError(f"{part}: {len(hits)} matches")
            index = hits[0]
        else:
            index = int(selector)
        if last:
            return items, index
        node = items[index]
    raise ValueError(f"empty path {at!r}")


def apply_corrections(output: Any, entries: list[dict[str, Any]], batch: str | None) -> tuple[list[str], list[str]]:
    """Apply hand corrections in place. Each names the batch whose text it was written
    against, so a regenerated item never gets corrections meant for older text."""
    notes: list[str] = []
    problems: list[str] = []
    for entry in entries:
        if batch and entry.get("batch") and not str(batch).startswith(str(entry["batch"])):
            notes.append(f"skipped (written for batch {entry['batch']}): {entry.get('reason', '')}")
            continue
        try:
            container, key = _resolve(output, str(entry["at"]))
            if "find" in entry:
                text = container[key]
                count = text.count(entry["find"]) if isinstance(text, str) else 0
                if count != 1:
                    raise ValueError(f"text to replace found {count} times")
                container[key] = text.replace(entry["find"], entry["replace"])
            else:
                container[key] = entry["set"]
            notes.append(f"{entry['at']}: {entry.get('reason', '')}")
        except (KeyError, IndexError, TypeError, ValueError) as exc:
            problems.append(f"correction at {entry.get('at')} no longer applies: {exc}")
    return notes, problems


def reply_json(message: dict[str, Any]) -> Any:
    text = "".join(b.get("text", "") for b in message.get("content") or [] if b.get("type") == "text")
    return json.loads(text)


def import_results(build: Path, results_path: Path, summary_path: Path | None,
                   packs_dir: Path = PACKS) -> dict[str, int]:
    ledger = load_ledger(build)
    by_custom = {e["custom_id"]: (key, e) for key, e in ledger["items"].items()}
    counts = {"accepted": 0, "failed": 0, "retry": 0, "unknown": 0}
    summary = json.loads(summary_path.read_text(encoding="utf-8")) if summary_path else {}
    today = date.today().isoformat()
    packs: dict[str, dict[str, Any]] = {}
    corrections: dict[str, dict[str, list[dict[str, Any]]]] = {}
    for raw in results_path.read_text(encoding="utf-8").splitlines():
        if not raw.strip():
            continue
        line = json.loads(raw)
        found = by_custom.get(line.get("custom_id"))
        if not found:
            counts["unknown"] += 1
            continue
        key, entry = found
        pack = packs.setdefault(entry["pack"], find_pack(entry["pack"], packs_dir))
        if pack["version"] != entry["pack_version"]:
            raise SystemExit(f"{key}: pack {entry['pack']} is now v{pack['version']}, the request used "
                             f"v{entry['pack_version']}; import with the matching pack")
        result = line.get("result") or {}
        entry["batch"] = summary.get("batch")
        if result.get("type") != "succeeded":
            entry["status"] = "retry"
            entry["problems"] = [f"not billed: {result.get('type', 'unknown')}"]
            counts["retry"] += 1
            continue
        message = result.get("message") or {}
        problems: list[str] = []
        output: Any = None
        if message.get("stop_reason") not in (None, "end_turn"):
            problems.append(f"stopped early: {message.get('stop_reason')}")
        try:
            output = reply_json(message)
        except (ValueError, TypeError):
            problems.append("reply is not JSON")
        repairs = repair_output(pack, output)
        raw_output = copy.deepcopy(output)
        fixes: list[str] = []
        entries = corrections.setdefault(entry["pack"], load_corrections(build, entry["pack"])).get(entry["item"], [])
        if output is not None and entries:
            fixes, broken = apply_corrections(output, entries, summary.get("batch"))
            problems += broken
        if output is not None:
            problems += schema_problems(output, pack["output_schema"])
            if not problems:
                problems += run_checks(pack, output, entry.get("inputs") or {})
        entry["status"] = "failed" if problems else "accepted"
        entry["problems"] = problems
        entry["model_used"] = message.get("model")
        out_dir = build / "outputs" / entry["pack"]
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / f"{re.sub(r'[^A-Za-z0-9_.-]', '-', entry['item'])}.json").write_text(json.dumps({
            "item": entry["item"],
            "output": output,
            "status": entry["status"],
            "problems": problems,
            "repairs": repairs,
            **({"corrections": fixes, "raw_output": raw_output} if fixes else {}),
            "provenance": {
                "provider": "anthropic",
                "model": message.get("model"),
                "pack": entry["pack"],
                "pack_version": entry["pack_version"],
                "fingerprint": entry["fingerprint"],
                "batch": summary.get("batch"),
                "generated_on": today,
                "review_status": "pending",
            },
        }, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        counts[entry["status"]] += 1
    if summary.get("batch"):
        ledger["batches"] = [b for b in ledger["batches"] if b.get("batch") != summary["batch"]]
        ledger["batches"].append({
            "batch": summary["batch"],
            "cost_micros": summary.get("cost_micros"),
            "succeeded": summary.get("succeeded"),
            "not_billed": summary.get("not_billed"),
            "imported_on": today,
        })
    save_ledger(build, ledger)
    return counts


# --------------------------------------------------------------------------
# Blind answers and scores
# --------------------------------------------------------------------------

# A count that differs from the one asked for is a problem with the set, not with any question.
SET_COUNT = re.compile(r"^\d+ questions, asked for \d+$")


def sound_questions(record: dict[str, Any]) -> list[tuple[int, dict[str, Any]]]:
    """The questions of an item set that passed every check, by their index in the set.

    A set fails when any of its questions does; its other questions are still sound when every
    problem names a question (items[n]) or is only the set's count. A problem with the set as a
    whole (concepts left out, for example) leaves none sound. Accepted sets keep all of theirs."""
    out = record.get("output") or {}
    items = out.get("items") or []
    if record.get("status") == "accepted":
        return list(enumerate(items))
    bad: set[int] = set()
    for problem in record.get("problems") or []:
        match = re.match(r"items\[(\d+)\]", problem)
        if match:
            bad.add(int(match.group(1)))
        elif not SET_COUNT.match(problem):
            return []
    return [(n, q) for n, q in enumerate(items) if n not in bad]


def blind_items(build: Path, source_pack: str = "practice_mcq") -> list[dict[str, Any]]:
    items = []
    for path in sorted((build / "outputs" / source_pack).glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        out = data["output"]
        if "items" not in out and data.get("status") != "accepted":
            continue
        # A single question (practice_mcq), or the sound questions of a set (item_set packs), each
        # answered on its own as "<pack>-<item>-q<n>" so a disagreement points at one question.
        questions = [(data["item"], out)] if "items" not in out else [
            (f"{source_pack}-{data['item']}-q{n}", q) for n, q in sound_questions(data)]
        for blind_id, q in questions:
            items.append({
                "id": blind_id,
                "inputs": {
                    "prompt": q["prompt"],
                    "options": "\n".join(f"{i}. {o}" for i, o in enumerate(q["options"])),
                },
            })
    return items


def score(build: Path, eval_set: Path | None = None) -> dict[str, Any]:
    kinds: dict[str, str] = {}
    if eval_set:
        for item in load_items(eval_set):
            kinds[item["id"]] = str(item.get("kind", "other"))
    ledger = load_ledger(build)
    rows: dict[str, dict[str, int]] = {}
    blind = {}
    for path in (build / "outputs" / "blind_answer").glob("*.json"):
        data = json.loads(path.read_text(encoding="utf-8"))
        if data.get("status") == "accepted":
            blind[data["item"]] = data["output"]["answer_index"]
    accepted_total = 0
    for key, entry in ledger["items"].items():
        if entry["pack"] != "practice_mcq":
            continue
        row = rows.setdefault(kinds.get(entry["item"], "all"),
                              {"items": 0, "accepted": 0, "failed": 0, "blind_checked": 0, "blind_agree": 0})
        row["items"] += 1
        if entry.get("status") == "accepted":
            row["accepted"] += 1
            accepted_total += 1
            path = build / "outputs" / "practice_mcq" / f"{re.sub(r'[^A-Za-z0-9_.-]', '-', entry['item'])}.json"
            if entry["item"] in blind and path.exists():
                key_index = json.loads(path.read_text(encoding="utf-8"))["output"]["correct_index"]
                row["blind_checked"] += 1
                row["blind_agree"] += int(blind[entry["item"]] == key_index)
        elif entry.get("status") == "failed":
            row["failed"] += 1
    cost = sum(b.get("cost_micros") or 0 for b in ledger["batches"])
    result = {
        "by_kind": rows,
        "cost_micros": cost,
        "cost_per_accepted_micros": (cost // accepted_total) if accepted_total else None,
    }
    return result


# --------------------------------------------------------------------------
# Calling the Edge Function
# --------------------------------------------------------------------------

def call_function(action: str, body: dict[str, Any], url: str, key: str, timeout: int = 150) -> tuple[int, Any]:
    request = urllib.request.Request(
        f"{url.rstrip('/')}/functions/v1/claude-builder",
        data=json.dumps({"action": action, **body}).encode("utf-8"),
        method="POST",
        headers={
            "content-type": "application/json",
            # The gateway passes a modern sb_secret_ key on through apikey and
            # a legacy service-role JWT through Authorization.
            "apikey": key,
            "Authorization": f"Bearer {key}",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:  # noqa: S310 - fixed https URL
            return response.status, json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        try:
            return error.code, json.loads(error.read().decode("utf-8"))
        except ValueError:
            return error.code, {"code": "http_error"}


def cmd_call(args: argparse.Namespace) -> int:
    url = os.environ.get("SUPABASE_URL", "")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")
    if not url or not key:
        print("SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required", file=sys.stderr)
        return 2
    if args.action == "submit":
        if not args.request:
            print("submit needs --request", file=sys.stderr)
            return 2
        payload = json.loads(Path(args.request).read_text(encoding="utf-8"))
        body = {"label": payload["label"], "requests": payload["requests"]}
    else:
        if not args.batch:
            print(f"{args.action} needs --batch", file=sys.stderr)
            return 2
        body = {"batch": args.batch}
    status, reply = call_function(args.action, body, url, key)
    if args.action == "results" and status == 200:
        out = Path(args.out or ".")
        out.mkdir(parents=True, exist_ok=True)
        with (out / "results.jsonl").open("w", encoding="utf-8") as handle:
            for line in reply.get("results") or []:
                handle.write(json.dumps(line, ensure_ascii=False) + "\n")
        summary = {k: v for k, v in reply.items() if k != "results"}
        (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
        reply = summary
    # Summaries only: ids, counts, codes and money. Never prompts or replies.
    print(json.dumps({"http_status": status, **{k: v for k, v in reply.items() if k != "results"}}, indent=2))
    return 0 if status == 200 else 1


# --------------------------------------------------------------------------
# Command line
# --------------------------------------------------------------------------

def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("check-packs", help="validate every prompt pack")

    p = sub.add_parser("render", help="render a pack into a batch request file")
    p.add_argument("build", type=Path)
    p.add_argument("--pack", required=True)
    p.add_argument("--inputs", type=Path, help="items file (default: <build>/inputs/<pack>.yaml)")
    p.add_argument("--label", required=True)
    p.add_argument("--include-pending", action="store_true",
                   help="render items that are already in an unsent or released request file")

    p = sub.add_parser("blind", help="render blind-answer requests for accepted practice items")
    p.add_argument("build", type=Path)
    p.add_argument("--label", required=True)
    p.add_argument("--source", default="practice_mcq", help="pack whose accepted outputs are answered")

    p = sub.add_parser("estimate", help="worst case a request file reserves")
    p.add_argument("request", type=Path)

    p = sub.add_parser("call", help="call the claude-builder Edge Function")
    p.add_argument("action", choices=["submit", "status", "results", "cancel", "release"])
    p.add_argument("--request")
    p.add_argument("--batch")
    p.add_argument("--out")

    p = sub.add_parser("import", help="check results and record them in the build")
    p.add_argument("build", type=Path)
    p.add_argument("--results", type=Path, required=True)
    p.add_argument("--summary", type=Path)

    p = sub.add_parser("score", help="score a build")
    p.add_argument("build", type=Path)
    p.add_argument("--eval", type=Path)

    args = parser.parse_args(argv)
    if args.command == "check-packs":
        return check_packs()
    if args.command == "render":
        pack = find_pack(args.pack)
        errors = validate_pack(pack, args.pack)
        if errors:
            raise SystemExit("; ".join(errors))
        items = load_items(args.inputs or args.build / "inputs" / f"{args.pack}.yaml")
        render(args.build, pack, items, args.label, args.include_pending)
        return 0
    if args.command == "blind":
        items = blind_items(args.build, args.source)
        if not items:
            print("no accepted practice items to answer")
            return 0
        render(args.build, find_pack("blind_answer"), items, args.label)
        return 0
    if args.command == "estimate":
        payload = json.loads(args.request.read_text(encoding="utf-8"))
        micros = estimate_reserve_micros(payload["requests"])
        print(f"{len(payload['requests'])} requests; worst case reserved: ${micros / 1e6:.4f}")
        return 0
    if args.command == "call":
        return cmd_call(args)
    if args.command == "import":
        counts = import_results(args.build, args.results, args.summary)
        print(json.dumps(counts))
        return 0
    if args.command == "score":
        print(json.dumps(score(args.build, args.eval), indent=2))
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
