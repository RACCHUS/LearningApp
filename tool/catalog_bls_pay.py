#!/usr/bin/env python3
"""Typical pay and job demand from BLS (GJ-4, docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md Part 4).

Pay is the national median annual wage per detailed SOC 2018 occupation from
the yearly Occupational Employment and Wage Statistics (OEWS) release of the
U.S. Bureau of Labor Statistics. It is a federal work, in the public domain
(17 U.S.C. 105), and the app cites BLS as its source. Demand is the BLS
2025-35 projection of openings a year, already imported privately by
tool/catalog_official_demand.py; this tool only publishes that release for
the switch-gated read.

The reviewed data file is data/pay/bls_oews_national_may_2025.json. It is
fetched once a year from the BLS public data API (series
OEUN0000000000000<soc6>13: national, all industries, annual median wage),
reviewed in a PR, and pinned below by SHA-256. The import reads only that
file, so the production run never downloads anything.

Usage:
  python tool/catalog_bls_pay.py --check            # offline, run in CI
  python tool/catalog_bls_pay.py --fetch [--soc-file FILE] [--cache DIR]
      # builds the data file from the BLS API; BLS_API_KEY (free
      # registration) lifts the API's limit of 25 queries a day
  python tool/catalog_bls_pay.py --import --confirm-project xzvkdwebtbxlrxagtzlv
  python tool/catalog_bls_pay.py --import --local http://127.0.0.1:PORT
      (a throwaway local stack; key from SUPABASE_SERVICE_ROLE_KEY)

A new yearly release means a new data file, new dates and a new pinned
SHA-256 here, reviewed in a PR, then another import.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import re
import sys
import urllib.error
import urllib.request
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data" / "pay" / "bls_oews_national_may_2025.json"
# SHA-256 of the reviewed data file (LF line endings).
DATA_SHA256 = "e952defe86b861798825e94ab37a7614833d6336380e5aa23f1c3bc6e1a07f47"

PROJECT = "xzvkdwebtbxlrxagtzlv"
API_URL = "https://api.bls.gov/publicAPI/v2/timeseries/data/"
SERIES = "OEUN0000000000000{soc6}13"
SOC_URL = ("https://www2.census.gov/programs-surveys/demo/guidance/"
           "industry-occupation/soc_2018_definitions.xlsx")
SOC_SHA256 = "7964149d42616b83b5712c8de01fac437dbc88c7372f5713881595ace4760a68"

# The release this file holds. The check-by date is the day BLS publishes
# the next yearly release (the freshness plan's "yearly data" class).
WAGES = {
    "dataset": "bls_oews_national",
    "title": "Occupational Employment and Wage Statistics, May 2025",
    "publisher": "U.S. Bureau of Labor Statistics",
    "reference_period": "May 2025",
    "reference_year": 2025,
    "released_on": "2026-05-15",
    "check_by": "2027-04-08",
    "next_release": "The May 2026 estimates, due 8 April 2027",
    "source_url": "https://www.bls.gov/oes/current/oes_nat.htm",
    "measure": "Median annual wage, all industries, United States",
    "licence": "U.S. federal government work, public domain (17 U.S.C. 105). BLS is cited as the source.",
    "credit": "Source: U.S. Bureau of Labor Statistics, Occupational Employment and Wage Statistics, May 2025.",
}
# The demand release already stored privately (tool/catalog_official_demand.py).
PROJECTIONS = {
    "source_release": "BLS_EMP_2025_2035",
    "title": "Employment Projections, 2025-35",
    "period": "2025-35",
    "released_on": "2026-08-27",
    # BLS publishes projections once a year, in late summer; the next date
    # is not announced yet.
    "check_by": "2027-09-01",
    "source_url": "https://www.bls.gov/emp/tables/occupational-projections-and-characteristics.htm",
}

SOC = re.compile(r"^\d{2}-\d{4}$")
GROUP = re.compile(r"^\d{2}-\d{3}0$")
MIN_PUBLISHED = 750
MIN_WAGE = 15_000
MAX_WAGE = 1_000_000
BATCH_NO_KEY = 25
BATCH_KEY = 50
MAX_BYTES = 200_000


def _normalised(raw: bytes) -> bytes:
    return raw.replace(b"\r\n", b"\n")


def digest(raw: bytes) -> str:
    return hashlib.sha256(_normalised(raw)).hexdigest()


def render(doc: dict) -> bytes:
    return (json.dumps(doc, indent=1, ensure_ascii=False) + "\n").encode("utf-8")


def check(doc: dict, raw: bytes) -> list[str]:
    """Every problem with the data file; empty when it is fine."""
    problems: list[str] = []
    if len(raw) > MAX_BYTES:
        problems.append(f"file is {len(raw)} bytes, over {MAX_BYTES}")
    if doc.get("schema_version") != 1:
        problems.append("schema_version must be 1")
    for key, value in WAGES.items():
        if doc.get(key) != value:
            problems.append(f"{key} must be {value!r}")
    try:
        released = date.fromisoformat(doc["released_on"])
        check_by = date.fromisoformat(doc["check_by"])
        fetched = date.fromisoformat(doc["fetched_on"])
    except (KeyError, TypeError, ValueError):
        problems.append("released_on, check_by and fetched_on must be ISO dates")
    else:
        if not released < fetched < check_by:
            problems.append("dates must run released_on < fetched_on < check_by")
        if check_by.year != doc.get("reference_year", 0) + 2:
            problems.append("check_by must fall in the year the next release is due")
    medians = doc.get("medians")
    groups = doc.get("groups")
    group_of = doc.get("group_of")
    missing = doc.get("not_published")
    if not all(isinstance(x, dict) for x in (medians, groups, group_of)) or not isinstance(missing, list):
        return problems + ["medians, groups and group_of must be objects and not_published a list"]
    for name, keys in (("medians", list(medians)), ("groups", list(groups)),
                       ("group_of", list(group_of)), ("not_published", missing)):
        if keys != sorted(set(keys)):
            problems.append(f"{name} must be sorted with no repeats")
    detailed = list(medians) + list(group_of) + list(missing)
    if len(set(detailed)) != len(detailed):
        problems.append("a code is in more than one of medians, group_of and not_published")
    for code in detailed:
        if not isinstance(code, str) or not SOC.fullmatch(code) or code.endswith("0000"):
            problems.append(f"{code!r} is not a detailed SOC code")
    for code, group in group_of.items():
        if group not in groups or not GROUP.fullmatch(group) or group[:6] != code[:6]:
            problems.append(f"{code}: {group!r} is not its broad group with a figure")
    if set(group_of.values()) != set(groups):
        problems.append("every group must be used")
    for code, wage in list(medians.items()) + list(groups.items()):
        if not isinstance(wage, int) or isinstance(wage, bool) or not MIN_WAGE <= wage <= MAX_WAGE:
            problems.append(f"{code}: {wage!r} is not a whole-dollar wage in range")
    if len(medians) < MIN_PUBLISHED:
        problems.append(f"only {len(medians)} medians; expected at least {MIN_PUBLISHED}")
    if doc.get("soc_codes") != len(detailed):
        problems.append("soc_codes must count every code asked for")
    if not problems and digest(raw) != DATA_SHA256:
        problems.append(f"file SHA-256 {digest(raw)} is not the reviewed {DATA_SHA256}; "
                        "a new file needs a reviewed pin in tool/catalog_bls_pay.py")
    return problems


def load_data(path: Path = DATA) -> tuple[dict, bytes]:
    raw = path.read_bytes()
    return json.loads(raw.decode("utf-8")), raw


# ---------------------------------------------------------------- fetch

def soc_codes(blob: bytes) -> list[str]:
    if hashlib.sha256(blob).hexdigest() != SOC_SHA256:
        raise ValueError("SOC 2018 definitions file changed; review it and pin the new SHA-256")
    import openpyxl  # only needed to fetch, not in CI
    book = openpyxl.load_workbook(io.BytesIO(blob), read_only=True)
    codes = []
    for row in book[book.sheetnames[0]].iter_rows(values_only=True):
        if row and len(row) > 1 and str(row[0]).strip() == "Detailed" and SOC.fullmatch(str(row[1])):
            codes.append(str(row[1]))
    if len(codes) != 867:
        raise ValueError(f"SOC 2018 should list 867 detailed occupations; found {len(codes)}")
    return sorted(codes)


def _download(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 LearningAppPay/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read(5 * 1024 * 1024)


def _api(series: list[str], key: str | None) -> dict:
    body = {"seriesid": series, "startyear": str(WAGES["reference_year"]),
            "endyear": str(WAGES["reference_year"])}
    if key:
        body["registrationkey"] = key
    request = urllib.request.Request(
        API_URL, data=json.dumps(body).encode(), method="POST",
        headers={"Content-Type": "application/json", "User-Agent": "LearningAppPay/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        return json.loads(response.read(2 * 1024 * 1024))


def parse_series(result: dict) -> dict[str, int | None]:
    """soc -> median for one API answer; None when BLS publishes no figure."""
    if result.get("status") != "REQUEST_SUCCEEDED":
        raise RuntimeError(f"BLS API: {result.get('status')}: {result.get('message')}")
    for message in result.get("message", []):
        if "threshold" in message.lower() or "reduced" in message.lower():
            raise RuntimeError(f"BLS API limit: {message}")
    found: dict[str, int | None] = {}
    for series in result["Results"]["series"]:
        sid = series["seriesID"]
        soc6 = sid[17:23]
        code = f"{soc6[:2]}-{soc6[2:]}"
        value = None
        for point in series.get("data", []):
            if point.get("year") == str(WAGES["reference_year"]) and point.get("period") == "A01":
                raw = str(point.get("value", "")).replace(",", "").strip()
                value = int(raw) if raw.isdigit() else None
        found[code] = value
    return found


def fetch(soc_file: str | None, cache_dir: Path) -> dict:
    blob = Path(soc_file).read_bytes() if soc_file else _download(SOC_URL)
    codes = soc_codes(blob)
    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_file = cache_dir / "bls_oews_cache.json"
    cache: dict[str, int | None] = json.loads(cache_file.read_text()) if cache_file.exists() else {}
    key = os.environ.get("BLS_API_KEY", "").strip() or None
    size = BATCH_KEY if key else BATCH_NO_KEY
    def ask(todo: list[str]) -> None:
        for start in range(0, len(todo), size):
            batch = todo[start:start + size]
            answer = parse_series(_api([SERIES.format(soc6=c.replace("-", "")) for c in batch], key))
            for code in batch:
                cache[code] = answer.get(code)
            cache_file.write_text(json.dumps(cache, indent=1, sort_keys=True))
            print(f"fetched {len(cache)} codes", file=sys.stderr)

    ask([c for c in codes if c not in cache])
    # BLS reports some jobs only inside their broad group (31-1120 for home
    # health and personal care aides): ask for the group, and say so.
    unpublished = [c for c in codes if cache[c] is None]
    broad = sorted({c[:6] + "0" for c in unpublished} - set(codes))
    ask([g for g in broad if g not in cache])
    group_of = {c: c[:6] + "0" for c in unpublished if cache.get(c[:6] + "0") is not None}
    doc = {"schema_version": 1, **WAGES,
           "series": "BLS public data API, series " + SERIES.format(soc6="<SOC without the dash>"),
           "soc_source": SOC_URL,
           "fetched_on": date.today().isoformat(),
           "soc_codes": len(codes),
           "medians": {c: cache[c] for c in codes if cache[c] is not None},
           "groups": {g: cache[g] for g in sorted(set(group_of.values()))},
           "group_of": dict(sorted(group_of.items())),
           "not_published": [c for c in unpublished if c not in group_of]}
    return doc


# ---------------------------------------------------------------- import

def rpc(root: str, key: str, name: str, payload: dict):
    request = urllib.request.Request(
        f"{root}/rest/v1/rpc/{name}", method="POST", data=json.dumps(payload).encode(),
        headers={"apikey": key, "Authorization": f"Bearer {key}",
                 "Content-Type": "application/json", "Accept": "application/json",
                 "User-Agent": "LearningAppPay/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            body = response.read(100_000)
            return json.loads(body) if body else None
    except urllib.error.HTTPError as err:
        # Do not echo the whole body or the privileged URL; the database's own
        # refusal message (for example "The projections are not imported
        # here") is safe and says what to fix.
        try:
            message = str(json.loads(err.read(10_000)).get("message", ""))[:200]
        except (ValueError, AttributeError, OSError):
            message = ""
        detail = f": {message}" if message else ""
        raise RuntimeError(f"Supabase RPC {name} failed with HTTP {err.code}{detail}") from err


def target(confirm_project: str, local: str | None) -> tuple[str, str]:
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()
    if local:
        if not re.match(r"^http://(127\.0\.0\.1|localhost):[0-9]+$", local):
            raise ValueError("--local must be http://127.0.0.1:PORT")
        if not key:
            raise ValueError("SUPABASE_SERVICE_ROLE_KEY is required")
        return local, key
    if confirm_project != PROJECT:
        raise ValueError("Wrong target project")
    root = os.environ.get("SUPABASE_URL", "").rstrip("/")
    if root != f"https://{PROJECT}.supabase.co":
        raise ValueError("Wrong SUPABASE_URL; refusing write")
    if not key.startswith("sb_secret_") or len(key) < 20:
        raise ValueError("Modern sb_secret_ service API key required")
    return root, key


def wage_payload(doc: dict, sha: str) -> dict:
    return {
        "p_release": {
            "reference_period": doc["reference_period"],
            "reference_year": doc["reference_year"],
            "released_on": doc["released_on"],
            "check_by": doc["check_by"],
            "source_url": doc["source_url"],
            "data_sha256": sha,
        },
        "p_rows": [{"soc_code": c, "annual_median": w} for c, w in doc["medians"].items()]
        + [{"soc_code": c, "annual_median": doc["groups"][g], "group_code": g}
           for c, g in doc["group_of"].items()],
    }


def ingest(doc: dict, sha: str, root: str, key: str) -> dict:
    wages = rpc(root, key, "pay_import_wage_release", wage_payload(doc, sha))
    projections = rpc(root, key, "pay_publish_projections_release", {
        "p_source_release": PROJECTIONS["source_release"],
        "p_released_on": PROJECTIONS["released_on"],
        "p_check_by": PROJECTIONS["check_by"],
        "p_source_url": PROJECTIONS["source_url"],
    })
    return {"wages": wages, "projections": projections}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="check the data file, offline")
    mode.add_argument("--fetch", action="store_true", help="build the data file from the BLS API")
    mode.add_argument("--import", dest="do_import", action="store_true")
    parser.add_argument("--confirm-project", default="")
    parser.add_argument("--local", help="throwaway local stack URL, e.g. http://127.0.0.1:54321")
    parser.add_argument("--soc-file", help="SOC 2018 definitions workbook already downloaded")
    parser.add_argument("--cache", default=str(ROOT / "build" / "bls_pay"),
                        help="folder for answers already fetched (the API allows 25 queries a day)")
    args = parser.parse_args(argv)

    if args.fetch:
        doc = fetch(args.soc_file, Path(args.cache))
        raw = render(doc)
        DATA.parent.mkdir(parents=True, exist_ok=True)
        DATA.write_bytes(raw)
        print(json.dumps({"medians": len(doc["medians"]), "in_a_group": len(doc["group_of"]),
                          "not_published": len(doc["not_published"]),
                          "sha256": digest(raw)}, indent=2))
        return 0

    if args.do_import:
        root, key = target(args.confirm_project, args.local)
    doc, raw = load_data()
    problems = check(doc, raw)
    if problems:
        for problem in problems:
            print(f"- {problem}", file=sys.stderr)
        raise ValueError(f"{DATA.relative_to(ROOT)} has {len(problems)} problem(s)")
    print(json.dumps({"release": doc["reference_period"], "medians": len(doc["medians"]),
                      "in_a_group": len(doc["group_of"]), "not_published": len(doc["not_published"]),
                      "check_by": doc["check_by"],
                      "sha256": DATA_SHA256}, indent=2))
    if args.do_import:
        print(json.dumps(ingest(doc, DATA_SHA256, root, key), indent=2))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, RuntimeError, urllib.error.URLError, KeyError, OSError) as err:
        print(f"BLS pay import failed closed: {err}", file=sys.stderr)
        sys.exit(2)
