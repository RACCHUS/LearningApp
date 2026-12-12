#!/usr/bin/env python3
"""Verify held-out check items (ingestion plan v1.2 §8.6, D-14).

Checks every file in content/held_out/:
  * authoring: author_ref and ai_drafted at file level, and an
    objective_concepts map matching the published manifest's concepts;
  * reviews: an approved `review` names a reviewer who is not the author,
    whether that reviewer is ai or human (and the model, for AI), their
    qualification or review method, a past YYYY-MM-DD date and rights
    approval (decision D-16);
  * structure: ids unique and slug-shaped, known objectives, supported
    interaction types, a keyed answer, an explanation and a citation;
  * depth: at least ``min_items_per_objective`` items for every objective of
    the target's published manifest (content/open_<source>.yaml);
  * reach: each target has enough items of a type the app's diagnostic can
    serve, on enough concepts, for a learner to be offered them at all
    (targets known to fall short are listed in KNOWN_DIAGNOSTIC_GAPS);
  * concepts: where an objective has several, every item names the ones it
    tests (``concepts:``; one, unless it cannot be answered without both);
    every concept has at least one item the diagnostic can serve, and in a
    course narrow enough to be asked about each concept twice, at least two;
  * independence: no prompt repeats a lesson item or practice prompt from
    that manifest;
  * answer-position spread: no single option position keys more than half
    of the single-choice items;
  * conceptual items (``verify: {conceptual: true, key_rationale: ...}``),
    for subjects with no oracle such as psychology: single choice, at least
    three distinct options, no "all/none of the above" options, a written
    reason the key is the single best answer, no 8-word run of the prompt
    taken from the lessons, and the key is not usually the longest option;
  * rounding: ``verify: {expression, round_to: n, options}`` keys the answer
    rounded to n decimal places, for options that show a rounded number;
  * mathematics, with sympy (numbers, logarithms, complex numbers, real
    solution sets and intervals, inverses, even/odd): the keyed numeric
    value or option is right and
    every other option is wrong, except options listed in
    ``same_value_distractors`` (deliberate "right value, wrong form"
    distractors in simplest-form questions).

The expressions come from repository files only (sympy's parser evaluates
them), never from learners or the network.

    python tool/verify_held_out_items.py
"""
from __future__ import annotations

import re
import sys
from collections import Counter
from datetime import date
from fractions import Fraction
from pathlib import Path

import sympy as sp
import yaml
from sympy.parsing.sympy_parser import parse_expr, standard_transformations

REPO = Path(__file__).resolve().parents[1]
DRAFTS = REPO / "content" / "held_out"
TYPES = {"numeric_entry", "single_choice"}
SYMBOLS = {name: sp.Symbol(name) for name in ("x", "y", "a", "b", "n", "P", "r", "t", "k")}
NAMES = {**SYMBOLS, "sqrt": sp.sqrt, "Rational": sp.Rational, "Abs": sp.Abs,
         "real_root": sp.real_root,
         # CLEP College Algebra topics: logarithms, complex numbers, counting,
         # limits for asymptotes, and real solution sets / intervals.
         "log": sp.log, "ln": sp.log, "exp": sp.exp, "E": sp.E, "I": sp.I, "pi": sp.pi,
         "oo": sp.oo, "factorial": sp.factorial, "binomial": sp.binomial,
         "limit": sp.limit, "Interval": sp.Interval, "FiniteSet": sp.FiniteSet,
         "Union": sp.Union, "EmptySet": sp.S.EmptySet, "Reals": sp.S.Reals,
         "gcd": sp.gcd, "lcm": sp.lcm, "Mod": sp.Mod, "Sum": sp.Sum}
XR = sp.Symbol("x", real=True)


def expr(text: str) -> sp.Expr:
    return parse_expr(str(text), local_dict=dict(NAMES), transformations=standard_transformations)


def as_value(e):
    """Tuples become sympy Tuples; an inequality in x becomes its real solution set."""
    if isinstance(e, tuple):
        return sp.Tuple(*e)
    if isinstance(e, sp.core.relational.Relational):
        return sp.solveset(e, SYMBOLS["x"], domain=sp.S.Reals)
    return e


def same(a: sp.Expr, b: sp.Expr) -> bool:
    a, b = as_value(a), as_value(b)
    if isinstance(a, sp.Tuple) or isinstance(b, sp.Tuple):
        return (isinstance(a, sp.Tuple) and isinstance(b, sp.Tuple) and len(a) == len(b)
                and all(same(p, q) for p, q in zip(a, b)))
    if isinstance(a, sp.Set) or isinstance(b, sp.Set):
        if not (isinstance(a, sp.Set) and isinstance(b, sp.Set)):
            return False
        return sp.Complement(a, b) == sp.S.EmptySet and sp.Complement(b, a) == sp.S.EmptySet
    if a == b:
        return True
    diff = sp.simplify(a - b)
    if diff == 0:
        return True
    return sp.simplify(sp.expand_complex(sp.expand_log(diff, force=True))) == 0


def real_solutions(equation: str) -> sp.Set:
    """The real solutions of `<expression> = 0`."""
    return sp.solveset(expr(equation), SYMBOLS["x"], domain=sp.S.Reals)


def _real(text: str) -> sp.Expr:
    """An expression in x with x taken as real (so log(exp(x)) is x)."""
    return expr(text).subs(SYMBOLS["x"], XR)


def system_solutions(equations: list[str]) -> sp.Set | None:
    """Real (x, y) solutions of a system of `<expression> = 0` equations, as a
    set of tuples; None when there are infinitely many."""
    x, y = SYMBOLS["x"], SYMBOLS["y"]
    sols = sp.solve([expr(e) for e in equations], [x, y], dict=True)
    points = []
    for sol in sols:
        if x not in sol or y not in sol or any(v.free_symbols for v in sol.values()):
            return None
        if sol[x].is_real and sol[y].is_real:
            points.append(sp.Tuple(sol[x], sol[y]))
    return sp.FiniteSet(*points)


def strictly_monotonic(text: str) -> bool:
    """Never decreasing (or never increasing) with a derivative that is zero
    only at isolated points, so the function is one-to-one on the reals."""
    d = sp.diff(_real(text), XR)
    zeros = sp.solveset(sp.Eq(d, 0), XR, sp.S.Reals)
    if not isinstance(zeros, sp.FiniteSet):
        return False
    return any(sp.solveset(rel, XR, sp.S.Reals) == sp.S.EmptySet for rel in (d < 0, d > 0))


def parity(text: str) -> str:
    """even, odd or neither, for a function of x."""
    x = SYMBOLS["x"]
    f = expr(text)
    if sp.simplify(f.subs(x, -x) - f) == 0:
        return "even"
    if sp.simplify(f.subs(x, -x) + f) == 0:
        return "odd"
    return "neither"


def _norm(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "", text.lower())


def _option_norm(text: str) -> str:
    """Spacing and punctuation removed; a decimal point stays (4.2 and 42 differ)."""
    return re.sub(r"[\s,;:!?]+|\.(?!\d)", "", text.lower())


def _math_norm(text: str) -> str:
    """LaTeX with spacing and display variants removed, for reuse checks."""
    t = re.sub(r"\\(left|right|displaystyle)", "", text)
    t = t.replace("\\dfrac", "\\frac").replace("\\tfrac", "\\frac")
    return re.sub(r"\s+", "", t)


MIN_REUSED_MATH = 8  # shorter expressions (x^2-4) recur by chance


# Math between $...$, where an escaped \$ (a dollar sign inside math) is not a delimiter.
_MATH = re.compile(r"(?<!\\)\$((?:\\\$|[^$])+?)(?<!\\)\$")
# Notation that adds length but not content: a degree mark, thin spaces, a dollar sign, a
# thousands comma.
_NOTATION = re.compile(r"\^\{?\\circ\}?|\\[,;! ]|\\\$|\{,\}")
_EXPONENT = re.compile(r"\^(?:\{[^{}]*\}|\d)")
_SIMPLE_FRACTION = re.compile(r"\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}")


def _content_length(segment: str) -> int:
    """How long an expression is as a learner reads it: $\\$3{,}000$ is "3000" and
    $\\frac{1}{3}$ is "1/3", so a shared amount or simple fraction does not count as reuse."""
    return len(_SIMPLE_FRACTION.sub(r"\1/\2", _NOTATION.sub("", segment)))


def math_segments(prompt: str) -> list[str]:
    """The $...$ expressions of a prompt, normalized, long enough to matter. A degree mark does
    not count toward the length, so "$35^\\circ$" is as short as "35" (angles recur by chance),
    and text between a plain money sign and the next math, which reads as words
    ("5.Whatisitsvalueafter"), is not math. An expression with no number in it is notation or
    a formula ($f(x)=g(x)$, $a^2+b^2=c^2$) that a topic cannot be asked without, and gives no
    answer away, so it is not counted either (copied wording is still caught by shingles)."""
    segs = [_math_norm(m).rstrip(".,;:") for m in _MATH.findall(prompt)]
    return [s for s in segs if _content_length(s) >= MIN_REUSED_MATH and re.search(r"\d", _EXPONENT.sub("", s))
            and not re.search(r"(?<![\\A-Za-z{])[A-Za-z]{6,}", s)]


def _lesson_text(lesson: dict) -> str:
    parts = [lesson.get("title", ""), lesson.get("description", "")]
    for b in lesson.get("blocks") or []:
        content = b.get("content") or {}
        parts += [str(v) for k, v in content.items() if isinstance(v, str)]
    for q in lesson.get("assessment_items") or []:
        parts += [q.get("prompt", ""), q.get("explanation", "")]
    for q in lesson.get("questions") or []:
        parts += [q.get("question_text", ""), q.get("explanation", ""), *map(str, q.get("options") or [])]
    return _math_norm("\n".join(parts))


_CELL = re.compile(r"^\$?([A-Z]{1,3})\$?([1-9][0-9]*)$")


def _col_number(letters: str) -> int:
    n = 0
    for ch in letters:
        n = n * 26 + (ord(ch) - 64)
    return n


def _cells_in(range_text: str) -> list[str]:
    """Cell names in a range such as B2:C4 (column-major), or one cell."""
    parts = range_text.upper().replace("$", "").split(":")
    m1, m2 = _CELL.match(parts[0]), _CELL.match(parts[-1])
    if not m1 or not m2 or len(parts) > 2:
        raise ValueError(f"bad range {range_text}")
    c1, c2 = sorted((_col_number(m1.group(1)), _col_number(m2.group(1))))
    r1, r2 = sorted((int(m1.group(2)), int(m2.group(2))))
    names = []
    for c in range(c1, c2 + 1):
        col, n = "", c
        while n:
            n, rem = divmod(n - 1, 26)
            col = chr(65 + rem) + col
        names += [f"{col}{r}" for r in range(r1, r2 + 1)]
    return names


def sheet_eval(formula: str | None, cells: dict) -> Fraction | None:
    """Evaluate a small spreadsheet formula exactly, or None if invalid.

    Supports numbers, cell references (A1, $A$1), ranges inside SUM, the
    operators + - * / with brackets, and SUM. Empty cells count as 0. Not a
    general spreadsheet engine: anything else is reported as invalid, which
    is what a malformed distractor such as "=C2:C9" should be.
    """
    if not formula or not formula.startswith("="):
        return None
    tokens = re.findall(r"\$?[A-Za-z]+\$?\d+(?::\$?[A-Za-z]+\$?\d+)?|[A-Za-z]+(?=\()|\d+(?:\.\d+)?|[-+*/(),]",
                        formula[1:].replace(" ", ""))
    if "".join(tokens) != formula[1:].replace(" ", ""):
        return None
    pos = 0
    values = {k.upper(): Fraction(str(v)) for k, v in cells.items()}

    def peek():
        return tokens[pos] if pos < len(tokens) else None

    def take():
        nonlocal pos
        pos += 1
        return tokens[pos - 1]

    def factor():
        t = take()
        if t == "-":
            return -factor()
        if t == "(":
            v = expression()
            if take() != ")":
                raise ValueError
            return v
        if re.fullmatch(r"\d+(\.\d+)?", t):
            return Fraction(t)
        if t.upper() == "SUM" and peek() == "(":
            take()
            total = Fraction(0)
            while True:
                arg = peek()
                if arg and ":" in arg:
                    take()
                    total += sum((values.get(n, Fraction(0)) for n in _cells_in(arg)), Fraction(0))
                else:
                    total += expression()
                sep = take()
                if sep == ")":
                    return total
                if sep != ",":
                    raise ValueError
        if ":" in t:
            raise ValueError("a range outside SUM is not a value")
        m = _CELL.match(t.upper())
        if m:
            return values.get(t.upper().replace("$", ""), Fraction(0))
        raise ValueError(t)

    def term():
        v = factor()
        while peek() in ("*", "/"):
            v = v * factor() if take() == "*" else v / factor()
        return v

    def expression():
        v = term()
        while peek() in ("+", "-"):
            v = v + term() if take() == "+" else v - term()
        return v

    try:
        result = expression()
        return result if pos == len(tokens) else None
    except (ValueError, ZeroDivisionError, IndexError, TypeError):
        return None


def _subs(v: dict) -> dict:
    return {SYMBOLS[k]: (expr(val) if isinstance(val, str) else val)
            for k, val in (v.get("substitute") or {}).items()}


def option_value(v: dict, text: str) -> sp.Expr:
    """An option's value, with the item's substitution applied."""
    e = expr(text)
    subs = _subs(v)
    return sp.nsimplify(e.subs(subs)) if subs else e


def keyed_value(item: dict) -> sp.Expr | None:
    """The mathematically correct answer the verify block describes."""
    v = item.get("verify") or {}
    if "expression" in v:
        value = option_value(v, v["expression"])
        if "round_to" in v:
            # The options show the answer rounded to this many decimal places
            # ("About 81.7 inches" for 2*pi*13), so the key is the rounded value.
            places = int(v["round_to"])
            value = sp.Rational(str(round(sp.N(value, 30), places)))
        return value
    sheet = v.get("spreadsheet")
    if sheet:
        if "cell_count_of" in sheet:
            return sp.Integer(len(_cells_in(sheet["cell_count_of"])))
        if "value_of" in sheet:
            val = sheet_eval(sheet["value_of"], sheet.get("cells") or {})
            return None if val is None else sp.Rational(val.numerator, val.denominator)
        if "target" in sheet:
            return sp.nsimplify(sheet["target"])
    x = SYMBOLS["x"]
    if "degree_of" in v:
        return sp.Integer(sp.degree(expr(v["degree_of"]), x))
    if "leading_coefficient_of" in v:
        return sp.LC(sp.Poly(sp.expand(expr(v["leading_coefficient_of"])), x))
    if "largest_root_of" in v:
        return max(sp.solve(expr(v["largest_root_of"]), x))
    if "solution_set_of" in v:
        # `within` lists the conditions the original equation needs (for
        # example log arguments > 0) when it is solved in a rewritten form.
        conditions = [sp.solveset(expr(r), x, domain=sp.S.Reals) for r in v.get("within") or []]
        return sp.Intersection(real_solutions(v["solution_set_of"]), *conditions)
    if "complex_solution_set_of" in v:
        return sp.solveset(expr(v["complex_solution_set_of"]), x, domain=sp.S.Complexes)
    if "real_root_of" in v:
        roots = real_solutions(v["real_root_of"])
        return next(iter(roots)) if isinstance(roots, sp.FiniteSet) and len(roots) == 1 else None
    if "count_real_solutions_of" in v:
        roots = real_solutions(v["count_real_solutions_of"])
        return sp.Integer(len(roots)) if isinstance(roots, sp.FiniteSet) else None
    if "coefficient_of" in v:
        return sp.Poly(sp.expand(expr(v["coefficient_of"])), x).coeff_monomial(x ** int(v["power"]))
    if "domain_of" in v:
        return sp.calculus.util.continuous_domain(_real(v["domain_of"]), XR, sp.S.Reals)
    if "range_of" in v:
        return sp.calculus.util.function_range(_real(v["range_of"]), XR, sp.S.Reals)
    if "maximum_of" in v:
        return sp.maximum(_real(v["maximum_of"]), XR, sp.S.Reals)
    if "minimum_of" in v:
        return sp.minimum(_real(v["minimum_of"]), XR, sp.S.Reals)
    if "decreasing_where" in v:
        return sp.solveset(sp.diff(_real(v["decreasing_where"]), XR) < 0, XR, sp.S.Reals)
    if "vertical_asymptotes_of" in v:
        f = sp.cancel(sp.together(expr(v["vertical_asymptotes_of"])))
        return sp.solveset(sp.denom(f), x, domain=sp.S.Reals)
    if "oblique_asymptote_of" in v:
        f = sp.cancel(sp.together(expr(v["oblique_asymptote_of"])))
        return sp.div(sp.numer(f), sp.denom(f), x)[0]
    if "inequality_of" in v:
        rels = v["inequality_of"] if isinstance(v["inequality_of"], list) else [v["inequality_of"]]
        return sp.Intersection(*[sp.solveset(expr(r), x, domain=sp.S.Reals) for r in rels])
    if "system" in v:
        return system_solutions(v["system"])
    if "system_count" in v:
        sols = system_solutions(v["system_count"])
        return sp.oo if sols is None else sp.Integer(len(sols))
    if "system_solve_for" in v:
        sols = system_solutions(v["system_solve_for"])
        if sols is None or len(sols) != 1:
            return None
        point = next(iter(sols))
        return point[0] if v.get("variable", "x") == "x" else point[1]
    if "denominator_zero_of" in v:
        roots = sp.solve(sp.denom(sp.together(expr(v["denominator_zero_of"]))), x)
        return roots[0] if len(roots) == 1 else None
    return None


SHINGLE_WORDS = 8  # an 8-word run shared with a lesson is copying, not chance
MIN_KEY_RATIONALE = 20
MAX_LONGEST_KEY_SHARE = 0.4
_COMBINED_OPTION = re.compile(r"^(all|none|both|neither) of (the )?(above|these|them)\b|^(both|neither) [a-d] and [a-d]\b")


def _words(text: str) -> list[str]:
    """Lower-case words; each $...$ expression is one word, its normalized content, so the
    same sentence around a different expression ("the graph is changed to $y=f(-x)$" and
    "... to $y=f(x+2)$") is not shared wording, while the same expression still is."""
    out: list[str] = []
    pos = 0
    for m in _MATH.finditer(text):
        out += re.findall(r"[a-z0-9]+", text[pos:m.start()].lower())
        out.append("$" + _math_norm(m.group(1)) + "$")
        pos = m.end()
    return out + re.findall(r"[a-z0-9]+", text[pos:].lower())


def shingles(text: str, n: int = SHINGLE_WORDS) -> set[tuple[str, ...]]:
    w = _words(text)
    return {tuple(w[i:i + n]) for i in range(len(w) - n + 1)}


def _all_strings(node) -> list[str]:
    """Every string inside a lesson (title, blocks, items, options...)."""
    if isinstance(node, str):
        return [node]
    if isinstance(node, dict):
        return [s for v in node.values() for s in _all_strings(v)]
    if isinstance(node, list):
        return [s for v in node for s in _all_strings(v)]
    return []


def check_conceptual(item: dict) -> list[str]:
    """A single-choice item with no oracle: the structure must allow one best
    answer, and the author must say why the key is that answer. The
    independent reviewer judges the content (checklist v1)."""
    iid = item.get("id", "?")
    v = item.get("verify") or {}
    if item.get("interaction_type") != "single_choice":
        return [f"{iid}: conceptual items must be single_choice"]
    options = [str(o).strip() for o in (item.get("response_spec") or {}).get("options") or []]
    idx = (item.get("scoring_spec") or {}).get("correct_index")
    problems = []
    if len(options) < 3:
        problems.append(f"{iid}: a conceptual item needs at least 3 options")
    if not isinstance(idx, int) or not 0 <= idx < len(options):
        problems.append(f"{iid}: correct_index out of range")
    if any(not o for o in options):
        problems.append(f"{iid}: an option is empty")
    # Spaces, case and punctuation do not make options different; math symbols do
    # ("$x>2$" and "$x<2$" are different answers).
    if len({_option_norm(o) for o in options}) != len(options):
        problems.append(f"{iid}: two options are the same")
    for o in options:
        if _COMBINED_OPTION.search(o.lower()):
            problems.append(f"{iid}: option {o!r} combines other options, so there is no single best answer")
    if len(str(v.get("key_rationale") or "").strip()) < MIN_KEY_RATIONALE:
        problems.append(f"{iid}: a conceptual item needs a key_rationale (why the key is the single best answer)")
    return problems


def key_is_longest(item: dict) -> bool:
    options = [str(o) for o in (item.get("response_spec") or {}).get("options") or []]
    idx = (item.get("scoring_spec") or {}).get("correct_index")
    if not isinstance(idx, int) or not 0 <= idx < len(options):
        return False
    return all(len(options[idx]) > len(o) for i, o in enumerate(options) if i != idx)


def check_item(item: dict) -> list[str]:
    iid = item.get("id", "?")
    problems: list[str] = []
    v = item.get("verify")
    if not v:
        return [f"{iid}: missing verify block"]
    if v.get("conceptual"):
        return check_conceptual(item)
    kind = item.get("interaction_type")
    if kind == "numeric_entry":
        target = keyed_value(item)
        key = (item.get("scoring_spec") or {}).get("correct_value")
        if target is None or key is None:
            return [f"{iid}: cannot compute the keyed value"]
        if not same(target, sp.nsimplify(key)):
            problems.append(f"{iid}: keyed {key} but the expression gives {target}")
        return problems

    options = (item.get("response_spec") or {}).get("options") or []
    idx = (item.get("scoring_spec") or {}).get("correct_index")
    if not isinstance(idx, int) or not 0 <= idx < len(options):
        return [f"{iid}: correct_index out of range"]
    if "irrational_index" in v:
        vals = [expr(t) for t in v["values"]]
        irr = [i for i, val in enumerate(vals) if val.is_irrational]
        if irr != [v["irrational_index"]] or idx != v["irrational_index"]:
            problems.append(f"{iid}: irrational options are {irr}, keyed {idx}")
        return problems
    if "identity" in v:
        if not same(expr(v["identity"]), 0):
            problems.append(f"{iid}: the shown identity does not hold")
        return problems
    if "largest_of" in v:
        vals = [expr(t) for t in v["largest_of"]]
        best = max(vals)
        tops = [i for i, val in enumerate(vals) if same(val, best)]
        if tops != [idx]:
            problems.append(f"{iid}: largest options are {tops}, keyed {idx}")
        return problems
    if "zero_options" in v:
        zeros = [i for i, t in enumerate(v["zero_options"]) if t is not None and same(expr(t), 0)]
        if zeros != [idx]:
            problems.append(f"{iid}: true options are {zeros}, keyed {idx}")
        return problems
    def one_key(label: str, hits: list[int]) -> list[str]:
        return [] if hits == [idx] else [f"{iid}: {label} options are {hits}, keyed {idx}"]

    for list_kind in ("functions", "relations", "primes", "rational_sets", "sequences"):
        if list_kind in v and len(v[list_kind]) != len(options):
            return [f"{iid}: verify {list_kind} must match the options"]
    if "functions" in v and "want" in v:
        want = v["want"]
        if want in ("even", "odd"):
            return one_key(want, [i for i, f in enumerate(v["functions"]) if parity(f) == want])
        if want == "one_to_one":
            return one_key("one-to-one", [i for i, f in enumerate(v["functions"]) if strictly_monotonic(f)])
        return [f"{iid}: unknown want {want!r}"]
    if "relations" in v:
        def not_function(pairs):
            return any(p[0] == q[0] and p[1] != q[1] for p in pairs for q in pairs)
        return one_key("non-function", [i for i, r in enumerate(v["relations"]) if not_function(r)])
    if "primes" in v:
        return one_key("prime", [i for i, n in enumerate(v["primes"]) if sp.isprime(int(n))])
    if "rational_sets" in v:
        return one_key("all-rational", [i for i, vals in enumerate(v["rational_sets"])
                                        if all(expr(t).is_rational for t in vals)])
    if "sequences" in v:
        def geometric(terms):
            t = [expr(str(z)) for z in terms]
            return all(z != 0 for z in t) and len({sp.nsimplify(t[i + 1] / t[i]) for i in range(len(t) - 1)}) == 1
        return one_key("geometric", [i for i, seq in enumerate(v["sequences"]) if geometric(seq)])
    if "passes_through" in v:
        x = SYMBOLS["x"]
        lines = v.get("options") or []
        if len(lines) != len(options):
            return [f"{iid}: verify options must match the options"]
        return one_key("line", [i for i, f in enumerate(lines)
                                if all(same(expr(f).subs(x, px), py) for px, py in v["passes_through"])])
    if "composes_to" in v:
        x = SYMBOLS["x"]
        target = expr(v["composes_to"])
        pairs = v.get("options") or []
        if len(pairs) != len(options):
            return [f"{iid}: verify options must match the options"]
        return one_key("composition", [i for i, (f, g) in enumerate(pairs)
                                       if same(expr(f).subs(x, expr(g)), target)])
    if "parity_of" in v:
        labels = [str(t).strip().lower() for t in v.get("parity_options") or []]
        if len(labels) != len(options):
            return [f"{iid}: parity_options must match the options"]
        right = parity(v["parity_of"])
        keyed = [i for i, t in enumerate(labels) if t == right]
        if keyed != [idx]:
            problems.append(f"{iid}: the function is {right}; keyed option {idx}")
        return problems
    if "inverse_of" in v:
        f = _real(v["inverse_of"])
        opts = v.get("options") or []
        if len(opts) != len(options):
            return [f"{iid}: verify options must match the options"]
        inverses = [i for i, g in enumerate(opts)
                    if sp.simplify(f.subs(XR, _real(g)) - XR) == 0
                    and sp.simplify(_real(g).subs(XR, f) - XR) == 0]
        if inverses != [idx]:
            problems.append(f"{iid}: inverse options are {inverses}, keyed {idx}")
        return problems
    if "valid_cell_refs" in v:
        valid = [i for i, t in enumerate(v["valid_cell_refs"]) if _CELL.match(str(t))]
        if valid != [idx]:
            problems.append(f"{iid}: valid cell references are {valid}, keyed {idx}")
        return problems
    sheet = v.get("spreadsheet")
    sym_opts = (sheet or {}).get("formulas") if sheet else v.get("options") or []
    if len(sym_opts or []) != len(options):
        return [f"{iid}: verify options must match the options"]
    target = keyed_value(item)
    if target is None:
        return [f"{iid}: cannot compute the keyed value"]
    allowed_equal = set(v.get("same_value_distractors") or [])
    for i, opt in enumerate(sym_opts):
        if opt is None:
            if i == idx:
                problems.append(f"{iid}: the keyed option has no expression to check")
            continue
        if sheet:
            val = sheet_eval(opt, sheet.get("cells") or {})
            equal = val is not None and same(sp.Rational(val.numerator, val.denominator), target)
        else:
            equal = same(option_value(v, opt), target)
        if i == idx and not equal:
            problems.append(f"{iid}: keyed option {i} ({opt}) is not equal to {target}")
        if i != idx and equal and i not in allowed_equal:
            problems.append(f"{iid}: distractor {i} ({opt}) is also correct")
        if i != idx and not equal and i in allowed_equal:
            problems.append(f"{iid}: option {i} is listed as same-value but isn't")
    return problems


REVIEW_STATUSES = {"approved", "pending", "rejected"}

# The values public.assessment_items accepts (its CHECK constraints). Prompt packs use the
# pipeline words (foundational, understanding); app_vocab() maps them. A value outside these
# lists makes the production held-out ingest fail, so the check runs on every item.
APP_DIFFICULTY = {"beginner", "intermediate", "advanced"}
APP_COGNITIVE_LEVEL = {"recall", "comprehension", "application", "analysis", "evaluation"}
_PACK_DIFFICULTY = {"foundational": "beginner"}
_PACK_COGNITIVE_LEVEL = {"understanding": "comprehension"}


def app_vocab(difficulty: str | None, cognitive_level: str | None) -> tuple[str | None, str | None]:
    """Prompt-pack difficulty and cognitive level in the words the database accepts."""
    return (_PACK_DIFFICULTY.get(difficulty, difficulty),
            _PACK_COGNITIVE_LEVEL.get(cognitive_level, cognitive_level))


def check_vocab(item: dict) -> list[str]:
    iid = item.get("id", "?")
    problems = []
    if item.get("difficulty") is not None and item["difficulty"] not in APP_DIFFICULTY:
        problems.append(f"{iid}: difficulty {item['difficulty']!r} is not one of {sorted(APP_DIFFICULTY)}")
    if item.get("cognitive_level") is not None and item["cognitive_level"] not in APP_COGNITIVE_LEVEL:
        problems.append(
            f"{iid}: cognitive_level {item['cognitive_level']!r} is not one of {sorted(APP_COGNITIVE_LEVEL)}")
    return problems


def loads(item: dict) -> bool:
    """Whether the production ingest loads the item (tool/ingest_curriculum.dart --held-out): only
    reviewed items approved for content and rights. Depth, concept coverage and diagnostic reach
    count only these; a rejected item kept as a review record must not make a gap look covered
    (CONTENT_BUILDER_ISSUES.md E3)."""
    review = item.get("review")
    return (isinstance(review, dict) and review.get("review_status") == "approved"
            and review.get("rights_review_status") == "approved")


def loaded_items(data: dict) -> list[dict]:
    return [i for i in data.get("items") or [] if loads(i)]


def check_review(item: dict, author: str) -> list[str]:
    """An optional review block must be complete and by someone else (D-14)."""
    review = item.get("review")
    iid = item.get("id", "?")
    if review is None:
        return []
    if not isinstance(review, dict):
        return [f"{iid}: review must be a mapping"]
    problems = []
    status = review.get("review_status")
    if status not in REVIEW_STATUSES:
        problems.append(f"{iid}: review_status must be one of {sorted(REVIEW_STATUSES)}")
    if status != "approved":
        return problems
    reviewer = str(review.get("reviewer_ref") or "").strip()
    if not 2 <= len(reviewer) <= 150:
        problems.append(f"{iid}: reviewer_ref is required")
    elif reviewer.lower() == author.strip().lower():
        problems.append(f"{iid}: the reviewer cannot be the author")
    kind = review.get("reviewer_kind")
    if kind not in ("ai", "human"):
        problems.append(f"{iid}: reviewer_kind must be ai or human (D-16)")
    if kind == "ai" and not 2 <= len(str(review.get("reviewer_model") or "").strip()) <= 120:
        problems.append(f"{iid}: an AI review must name reviewer_model")
    if not 3 <= len(str(review.get("reviewer_qualification") or "").strip()) <= 500:
        problems.append(f"{iid}: reviewer_qualification is required (for AI, the review method)")
    if review.get("rights_review_status") != "approved":
        problems.append(f"{iid}: an approved item needs rights_review_status: approved")
    on = review.get("reviewed_on")
    try:
        when = on if isinstance(on, date) else date.fromisoformat(str(on))
        if when > date.today():
            problems.append(f"{iid}: reviewed_on is in the future")
    except ValueError:
        problems.append(f"{iid}: reviewed_on must be YYYY-MM-DD")
    return problems


def item_concepts(item: dict, objective_concepts: dict) -> list[str]:
    """The concepts an item is linked to: the ones it names, otherwise all of
    its objective's (as tool/ingest_curriculum.dart buildHeldOutPayload does)."""
    if "concepts" in item:
        own = item["concepts"]
        return [str(c) for c in own] if isinstance(own, list) else []
    return list(objective_concepts.get(item.get("objective")) or [])


def check_item_concepts(item: dict, objective_concepts: dict) -> list[str]:
    """An item must name the concepts it tests when its objective has several."""
    iid = item.get("id", "?")
    allowed = objective_concepts.get(item.get("objective")) or []
    if "concepts" not in item:
        if len(allowed) > 1:
            return [f"{iid}: name the concepts this item tests (`concepts:`, from {sorted(allowed)}); without it "
                    "the diagnostic gives every concept of the objective the same score"]
        return []
    own = item_concepts(item, objective_concepts)
    if not own or len(set(own)) != len(own) or not set(own) <= set(allowed):
        return [f"{iid}: concepts must list one or more of {sorted(allowed)}, each once"]
    return []


def published_manifest(source_release_id: str, manifest: str | None = None) -> dict:
    """The manifest the held-out file belongs to: `manifest:` if given,
    otherwise the open-textbook manifest for the source release."""
    path = REPO / manifest if manifest else REPO / "content" / f"open_{source_release_id.replace('-', '_')}.yaml"
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def check_file(path: Path) -> list[str]:
    data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    items = data.get("items") or []
    name = path.name
    problems: list[str] = []
    manifest = published_manifest(data.get("source_release_id", ""), data.get("manifest"))
    objectives = {o["code"]: o for d in manifest["domains"] for o in d["objectives"]}
    seen_prompts = set()
    lesson_math = "\n".join(_lesson_text(lesson) for o in objectives.values() for lesson in o["lessons"])
    lesson_shingles: set[tuple[str, ...]] = set()
    for o in objectives.values():
        for lesson in o["lessons"]:
            for text in _all_strings(lesson):
                lesson_shingles |= shingles(text)
    for o in objectives.values():
        for lesson in o["lessons"]:
            for q in lesson.get("assessment_items") or []:
                seen_prompts.add(_norm(q.get("prompt", "")))
            for q in lesson.get("questions") or []:
                seen_prompts.add(_norm(q.get("question_text", "")))
            for b in lesson.get("blocks") or []:
                if b.get("block_type") == "practice_prompt":
                    seen_prompts.add(_norm((b.get("content") or {}).get("prompt", "")))

    author = str(data.get("author_ref") or "").strip()
    if not author:
        problems.append(f"{name}: author_ref is required")
    if not isinstance(data.get("ai_drafted"), bool):
        problems.append(f"{name}: ai_drafted must be true or false")
    mapped = data.get("objective_concepts") or {}
    for code, o in objectives.items():
        expected = sorted(c["slug"] for c in o.get("concepts") or [])
        if sorted(mapped.get(code) or []) != expected:
            problems.append(f"{name}: objective_concepts[{code}] must be {expected}")

    ids = Counter(i.get("id") for i in items)
    for iid, n in ids.items():
        if n > 1:
            problems.append(f"{name}: duplicate id {iid}")
    per_objective = Counter()
    keyed_positions = Counter()
    conceptual = longest_keys = 0
    for item in items:
        iid = item.get("id", "?")
        if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", str(iid)):
            problems.append(f"{name}: id {iid!r} is not a lowercase slug")
        if item.get("objective") not in objectives:
            problems.append(f"{name}: {iid} names unknown objective {item.get('objective')}")
        if item.get("interaction_type") not in TYPES:
            problems.append(f"{name}: {iid} has unsupported type {item.get('interaction_type')}")
        if not str(item.get("explanation", "")).strip():
            problems.append(f"{name}: {iid} needs an explanation")
        if not str(item.get("citation", "")).strip():
            problems.append(f"{name}: {iid} needs a citation")
        problems += [f"{name}: {p}" for p in check_review(item, author)]
        problems += [f"{name}: {p}" for p in check_vocab(item)]
        problems += [f"{name}: {p}" for p in check_item_concepts(item, mapped)]
        if _norm(item.get("prompt", "")) in seen_prompts:
            problems.append(f"{name}: {iid} repeats a lesson prompt, so it isn't held out")
        for seg in math_segments(item.get("prompt", "")):
            if seg in lesson_math:
                problems.append(f"{name}: {iid} reuses ${seg}$ from the lessons, so it isn't held out")
        if (item.get("verify") or {}).get("conceptual"):
            conceptual += 1
            longest_keys += key_is_longest(item)
            shared = shingles(item.get("prompt", "")) & lesson_shingles
            if shared:
                run = " ".join(sorted(shared)[0])
                problems.append(f"{name}: {iid} shares the words '{run}' with the lessons, so it isn't held out")
        if loads(item):
            per_objective[item.get("objective")] += 1
        if item.get("interaction_type") == "single_choice":
            keyed_positions[(item.get("scoring_spec") or {}).get("correct_index")] += 1
        problems += [f"{name}: {p}" for p in check_item(item)]
    need = int(data.get("min_items_per_objective", 6))
    for code in objectives:
        if per_objective[code] < need:
            problems.append(f"{name}: objective {code} has {per_objective[code]} items, needs {need}")
    # Test-wise learners pick the longest option; it must not give the key away.
    if conceptual >= 10 and longest_keys / conceptual > MAX_LONGEST_KEY_SHARE:
        problems.append(f"{name}: the key is the longest option in {longest_keys} of {conceptual} conceptual items "
                        f"(at most {MAX_LONGEST_KEY_SHARE:.0%})")
    total_choice = sum(keyed_positions.values())
    if total_choice >= 6:
        pos, count = keyed_positions.most_common(1)[0]
        if count / total_choice > 0.5:
            problems.append(f"{name}: option {pos} keys {count} of {total_choice} single-choice items")
    return problems


# A learner meets a course's held-out checks in one place, the diagnostic, and
# the app offers it only when the published version has this many items of a
# type it can serve, on this many concepts. Below that the checks are stored
# and reviewed but nobody can take them, which is how the Excel and Word
# courses were first published (docs/product/SOFTWARE_LEARNING_PHASE3.md).
# Keep in step with lib/services/assessment/diagnostic_assessment_service.dart
# (defaultItemCount, minimumItemCount, minimumConceptCount,
# _isSupportedDiagnosticItem); tool/tests/test_verify_held_out_items.py checks
# the three numbers.
DIAGNOSTIC_ITEMS_ASKED = 8
DIAGNOSTIC_MIN_ITEMS = 6
DIAGNOSTIC_MIN_CONCEPTS = 3
DIAGNOSTIC_TYPES = {"single_choice", "multi_select"}
# The results page calls a concept "strong" only from this many items
# (_conceptEvidenceBand), so a concept with fewer could never show it.
DIAGNOSTIC_MIN_ITEMS_PER_CONCEPT = 2
# Targets known to fall short, each with why. An open gap, not an exemption:
# a target listed here that does reach the diagnostic fails the check, so the
# list cannot go stale.
# Prealgebra was listed here until 2026-12-09, when it gained five single-choice
# checks (10 on all 5 concepts).
KNOWN_DIAGNOSTIC_GAPS: dict[str, str] = {}
# Concepts known to have no servable held-out item, with the fix under way. Each entry fails the
# check once the concept is covered, so it cannot outlive its fix.
KNOWN_CONCEPT_GAPS: dict[tuple[str, str], str] = {
    ("clep-college-mathematics", "math-use-symmetry"): (
        "its only check was rejected in review (CONTENT_BUILDER_ISSUES.md E3); top-up 5 gave one approved "
        "check that shares the lesson's wording and one with two correct options (C6); top-up 6 "
        "(requests/clep_check-v2-7.json) asks again and waits for the owner's yes; then a new version"),
}


def is_protected(item: dict) -> bool:
    """A question kept for the timed practice exam. Learners' apps cannot read
    it (public.is_protected_simulation_item), so the diagnostic never asks it."""
    meta = item.get("metadata") or {}
    return (meta.get("is_protected") is True or meta.get("bank") == "simulation_exam"
            or meta.get("exposure") == "timed_exam_only")


def diagnostic_reach(held_out_files: list[dict]) -> dict[str, tuple[int, int]]:
    """For each target: (items the diagnostic can serve, concepts they cover).

    Counts what the diagnostic reads for a version: the held-out items and the
    lessons' own assessment items unless protected, of a served type, and the
    concepts those items are linked to.
    """
    served: Counter = Counter()
    concepts: dict[str, set[str]] = {}
    seen_manifests: set[str] = set()
    for data in held_out_files:
        slug = data.get("target_slug") or ""
        mapped = data.get("objective_concepts") or {}
        served[slug] += 0  # a target with no served item must still be reported
        for i in loaded_items(data):
            if i.get("interaction_type") in DIAGNOSTIC_TYPES:
                served[slug] += 1
                concepts.setdefault(slug, set()).update(item_concepts(i, mapped))
        key = f"{data.get('source_release_id')}|{data.get('manifest')}"
        if key in seen_manifests:
            continue
        seen_manifests.add(key)
        manifest = published_manifest(data.get("source_release_id", ""), data.get("manifest"))
        for domain in manifest["domains"]:
            for o in domain["objectives"]:
                own = [c["slug"] for c in o.get("concepts") or []]
                for lesson in o.get("lessons") or []:
                    for q in lesson.get("assessment_items") or []:
                        if q.get("interaction_type") in DIAGNOSTIC_TYPES and not is_protected(q):
                            served[slug] += 1
                            concepts.setdefault(slug, set()).update(
                                q.get("concept_slugs") or lesson.get("concept_slugs") or own)
    return {slug: (served[slug], len(concepts.get(slug, ()))) for slug in served}


def check_diagnostic_reach(held_out_files: list[dict], known_gaps: dict[str, str] | None = None) -> list[str]:
    known = KNOWN_DIAGNOSTIC_GAPS if known_gaps is None else known_gaps
    problems = []
    for slug, (items, concepts) in sorted(diagnostic_reach(held_out_files).items()):
        reaches = items >= DIAGNOSTIC_MIN_ITEMS and concepts >= DIAGNOSTIC_MIN_CONCEPTS
        if not reaches and slug not in known:
            problems.append(
                f"{slug}: learners could not take these checks. The diagnostic needs {DIAGNOSTIC_MIN_ITEMS} "
                f"single-choice or multi-select items on {DIAGNOSTIC_MIN_CONCEPTS} concepts; "
                f"this target has {items} on {concepts}")
        if reaches and slug in known:
            problems.append(f"{slug}: now reaches the diagnostic; remove it from KNOWN_DIAGNOSTIC_GAPS")
    return problems


def check_concept_depth(held_out_files: list[dict], known_gaps: dict[str, str] | None = None,
                        known_concept_gaps: dict[tuple[str, str], str] | None = None) -> list[str]:
    """Every concept needs an item the diagnostic can serve; without one no
    check can tell a learner anything about it (11 College Algebra concepts
    had only typed-number items, or none, until 2026-R5). In a course with few
    concepts each needs two. In a wider one (the CLEP courses have 52 and 60)
    one sitting does not reach each concept twice, however many there are."""
    known = KNOWN_DIAGNOSTIC_GAPS if known_gaps is None else known_gaps
    concept_gaps = KNOWN_CONCEPT_GAPS if known_concept_gaps is None else known_concept_gaps
    problems = []
    for data in held_out_files:
        mapped = data.get("objective_concepts") or {}
        if data.get("target_slug") not in known:
            served = {c for i in loaded_items(data) if i.get("interaction_type") in DIAGNOSTIC_TYPES
                      for c in item_concepts(i, mapped)}
            missing = {c for concepts in mapped.values() for c in concepts} - served
            slug = data.get("target_slug")
            problems += [f"{slug}: concept {c} has no single-choice or multi-select item, so the "
                         "diagnostic can never ask about it" for c in sorted(missing) if (slug, c) not in concept_gaps]
            problems += [f"{slug}: concept {c} is covered now; remove it from KNOWN_CONCEPT_GAPS"
                         for (s, c) in sorted(concept_gaps) if s == slug and c not in missing]
        wanted = {c for concepts in mapped.values() if len(concepts) > 1 for c in concepts}
        if len(wanted) * DIAGNOSTIC_MIN_ITEMS_PER_CONCEPT > DIAGNOSTIC_ITEMS_ASKED:
            continue
        per_concept = Counter(c for i in loaded_items(data) if i.get("interaction_type") in DIAGNOSTIC_TYPES
                              for c in set(item_concepts(i, mapped)))
        for c in sorted(wanted):
            if 0 < per_concept[c] < DIAGNOSTIC_MIN_ITEMS_PER_CONCEPT:
                problems.append(f"{data.get('target_slug')}: concept {c} has {per_concept[c]} single-choice or "
                                f"multi-select item(s); the diagnostic needs {DIAGNOSTIC_MIN_ITEMS_PER_CONCEPT} "
                                "to say anything about it")
    return problems


def main() -> int:
    files = sorted(DRAFTS.glob("*.yaml"))
    problems: list[str] = []
    count = 0
    loaded = []
    for f in files:
        problems += check_file(f)
        data = yaml.safe_load(f.read_text(encoding="utf-8")) or {}
        loaded.append(data)
        count += len(data.get("items") or [])
    problems += check_diagnostic_reach(loaded)
    problems += check_concept_depth(loaded)
    for p in problems:
        print(f"ERROR: {p}")
    if problems:
        print(f"Held-out items check FAILED: {len(problems)} problem(s).")
        return 1
    print(f"Held-out items check PASS: {count} item(s) in {len(files)} file(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
