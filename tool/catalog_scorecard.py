#!/usr/bin/env python3
"""College Scorecard schools and programs import (next steps plan §4.2, NS-5).

Usage:
  python tool/catalog_scorecard.py --validate
  python tool/catalog_scorecard.py --import --confirm-project xzvkdwebtbxlrxagtzlv
  python tool/catalog_scorecard.py --validate --dir DIR   (zips already downloaded)
  python tool/catalog_scorecard.py --import --local http://127.0.0.1:PORT --dir DIR
      (a throwaway local stack; key from SUPABASE_SERVICE_ROLE_KEY)

Reads the US Department of Education's College Scorecard "most recent
cohorts" bulk files (a federal work, US public domain) from the official
download host, checks both SHA-256 values pinned below, and keeps:

  * operating schools (CURROPER = 1): name, city, state, website, control,
    yearly cost, average net price, completion rate, online only;
  * programs (school × 4-digit CIP × credential level) at those schools with
    completers in either recent year: median debt and median earnings 1 and
    5 years after completing.

Suppressed or missing values ("PS", "NA", blank) stay null, never zero.
Rows go to private tables through the service-role RPCs of migration
20261213310000; learners read them only through the switch-gated reads.
A new release means new URLs and SHA-256 values here, reviewed in a PR.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import os
import re
import sys
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

PROJECT = "xzvkdwebtbxlrxagtzlv"
HOST = "https://ed-public-download.scorecard.network/downloads/"
RELEASE_LABEL = "most recent cohorts, released 2 Nov 2026"
RELEASED_ON = "2026-11-02"
INSTITUTION = {
    "url": HOST + "Most-Recent-Cohorts-Institution_11022026.zip",
    "sha256": "4c31be45bb6defc17a972a8084a88d3d7ba4a4044884ea9529c03c7570a7305d",
    "member": "Most-Recent-Cohorts-Institution.csv",
    "file": "inst.zip",
}
FIELD_OF_STUDY = {
    "url": HOST + "Most-Recent-Cohorts-Field-of-Study_10152026.zip",
    "sha256": "d42cd9ec5ffb4868e0f87f988fdbe10dc6c78adf427f9f6e5026a706d715be06",
    "member": "Most-Recent-Cohorts-Field-of-Study.csv",
    "file": "fos.zip",
}
MAX_BYTES = 60 * 1024 * 1024
BATCH = 5000
# What the pinned files hold (checked by --validate, so a changed parser or
# file cannot slip through).
EXPECTED = {"schools": 5625, "fields": 401, "programs": 172531}
STATE = re.compile(r"^[A-Z]{2}$")
CIP4 = re.compile(r"^[0-9]{4}$")
MISSING = {"", "NA", "PS", "PRIVACYSUPPRESSED", "NULL"}


def fetch(url: str) -> bytes:
    if not url.startswith(HOST):
        raise ValueError("Only the official College Scorecard download host is allowed")
    request = urllib.request.Request(url, headers={
        "User-Agent": "Mozilla/5.0 LearningAppScorecard/1.0",
        "Accept": "application/zip,application/octet-stream,*/*"})
    chunks, count = [], 0
    with urllib.request.urlopen(request, timeout=180) as response:
        while True:
            chunk = response.read(256 * 1024)
            if not chunk:
                break
            count += len(chunk)
            if count > MAX_BYTES:
                raise ValueError("Source exceeds maximum allowed size")
            chunks.append(chunk)
    return b"".join(chunks)


def load(spec: dict, directory: str | None) -> bytes:
    blob = Path(directory, spec["file"]).read_bytes() if directory else fetch(spec["url"])
    if hashlib.sha256(blob).hexdigest() != spec["sha256"]:
        raise ValueError(f"Unreviewed file: SHA-256 of {spec['url']} changed")
    return blob


def rows_of(blob: bytes, member: str):
    archive = zipfile.ZipFile(io.BytesIO(blob))
    return csv.DictReader(io.TextIOWrapper(archive.open(member), encoding="utf-8-sig"))


def whole(raw: str | None, low: int = 0) -> int | None:
    """A whole number, or None when suppressed, missing or out of range."""
    text = (raw or "").strip()
    if text.upper() in MISSING:
        return None
    try:
        value = float(text)
    except ValueError:
        return None
    if value != value or value < low:
        return None
    return int(round(value))


def rate(raw: str | None) -> float | None:
    text = (raw or "").strip()
    if text.upper() in MISSING:
        return None
    try:
        value = float(text)
    except ValueError:
        return None
    return round(value, 4) if 0 <= value <= 1 else None


def website(raw: str | None) -> str | None:
    text = (raw or "").strip()
    if not text or any(c.isspace() for c in text):
        return None
    if text.startswith("http://"):
        text = "https://" + text[len("http://"):]
    elif not text.startswith("https://"):
        text = "https://" + text
    return text if len(text) <= 300 else None


def field_title(raw: str) -> str:
    return raw.strip().rstrip(".").strip()


def parse(inst_blob: bytes, fos_blob: bytes) -> dict:
    schools: dict[int, dict] = {}
    for row in rows_of(inst_blob, INSTITUTION["member"]):
        if row.get("CURROPER") != "1":
            continue
        state = (row.get("STABBR") or "").strip()
        unitid = whole(row.get("UNITID"), 1)
        name = (row.get("INSTNM") or "").strip()
        if not unitid or not STATE.match(state) or not name or len(name) > 200:
            continue
        control = whole(row.get("CONTROL"))
        online = (row.get("DISTANCEONLY") or "").strip()
        schools[unitid] = {
            "unitid": unitid,
            "name": name,
            "city": (row.get("CITY") or "").strip()[:100] or None,
            "state": state,
            "website": website(row.get("INSTURL")),
            "control": control if control in (1, 2, 3) else None,
            "cost_per_year": whole(row.get("COSTT4_A")) if whole(row.get("COSTT4_A")) is not None
            else whole(row.get("COSTT4_P")),
            # Net price can be negative (aid above cost); keep it as published.
            "net_price": whole(row.get("NPT4_PUB"), -10**7) if control == 1
            else whole(row.get("NPT4_PRIV"), -10**7),
            "completion_rate": rate(row.get("C150_4")) if rate(row.get("C150_4")) is not None
            else rate(row.get("C150_L4")),
            "online_only": {"1": True, "0": False}.get(online),
        }

    fields: dict[str, str] = {}
    programs: dict[tuple, dict] = {}
    used: set[int] = set()
    for row in rows_of(fos_blob, FIELD_OF_STUDY["member"]):
        unitid = whole(row.get("UNITID"), 1)
        if unitid not in schools:
            continue
        completers = (whole(row.get("IPEDSCOUNT1")) or 0) + (whole(row.get("IPEDSCOUNT2")) or 0)
        if completers <= 0:
            continue
        cip4 = (row.get("CIPCODE") or "").strip()
        level = whole(row.get("CREDLEV"), 1)
        title = field_title(row.get("CIPDESC") or "")
        if not CIP4.match(cip4) or level is None or level > 8 or not title or len(title) > 200:
            continue
        if fields.setdefault(cip4, title) != title:
            raise ValueError(f"Field {cip4} has two titles")
        key = (cip4, level, unitid)
        if key in programs:
            raise ValueError(f"Duplicate program {key}")
        programs[key] = {
            "cip4": cip4,
            "credential_level": level,
            "unitid": unitid,
            "median_debt": whole(row.get("DEBT_ALL_STGP_EVAL_MDN")),
            "earnings_1yr": whole(row.get("EARN_MDN_1YR")),
            "earnings_5yr": whole(row.get("EARN_MDN_5YR")),
        }
        used.add(unitid)

    return {
        # Only schools with at least one program are kept.
        "schools": [schools[u] for u in sorted(used)],
        "fields": [{"cip4": c, "title": t} for c, t in sorted(fields.items())],
        "programs": [programs[k] for k in sorted(programs)],
    }


def summary(data: dict) -> dict:
    progs = data["programs"]
    return {
        "release": RELEASE_LABEL,
        "schools": len(data["schools"]),
        "fields": len(data["fields"]),
        "programs": len(progs),
        "florida_schools": sum(1 for s in data["schools"] if s["state"] == "FL"),
        "programs_with_5yr_earnings": sum(1 for p in progs if p["earnings_5yr"] is not None),
        "programs_with_median_debt": sum(1 for p in progs if p["median_debt"] is not None),
        "schools_with_website": sum(1 for s in data["schools"] if s["website"]),
    }


def rpc(root: str, key: str, name: str, payload: dict):
    request = urllib.request.Request(
        f"{root}/rest/v1/rpc/{name}", method="POST", data=json.dumps(payload).encode(),
        headers={"apikey": key, "Authorization": f"Bearer {key}",
                 "Content-Type": "application/json", "Accept": "application/json",
                 "User-Agent": "LearningAppScorecard/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=180) as response:
            body = response.read(100_000)
            return json.loads(body) if body else None
    except urllib.error.HTTPError as err:
        # Do not echo the body or the privileged URL.
        raise RuntimeError(f"Supabase RPC {name} failed with HTTP {err.code}") from err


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


def ingest(data: dict, root: str, key: str) -> dict:
    begun = rpc(root, key, "scorecard_import_begin", {
        "p_release_label": RELEASE_LABEL,
        "p_released_on": RELEASED_ON,
        "p_institution_url": INSTITUTION["url"],
        "p_institution_sha256": INSTITUTION["sha256"],
        "p_field_of_study_url": FIELD_OF_STUDY["url"],
        "p_field_of_study_sha256": FIELD_OF_STUDY["sha256"],
    })
    if begun["status"] == "already_published":
        return begun
    release = begun["release_id"]
    for kind in ("schools", "fields", "programs"):
        rows = data[kind]
        for start in range(0, len(rows), BATCH):
            added = rpc(root, key, "scorecard_import_rows", {
                "p_release_id": release, "p_kind": kind, "p_rows": rows[start:start + BATCH]})
            if added != len(rows[start:start + BATCH]):
                raise RuntimeError(f"{kind}: {added} rows stored of {len(rows[start:start + BATCH])}")
    return rpc(root, key, "scorecard_import_publish", {
        "p_release_id": release,
        "p_schools": len(data["schools"]),
        "p_fields": len(data["fields"]),
        "p_programs": len(data["programs"]),
    })


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--validate", action="store_true")
    parser.add_argument("--import", dest="do_import", action="store_true")
    parser.add_argument("--confirm-project", default="")
    parser.add_argument("--local", help="throwaway local stack URL, e.g. http://127.0.0.1:54321")
    parser.add_argument("--dir", help="folder holding inst.zip and fos.zip already downloaded")
    args = parser.parse_args(argv)
    if args.validate == args.do_import:
        raise ValueError("Choose exactly one of --validate or --import")
    if args.do_import:
        root, key = target(args.confirm_project, args.local)
    data = parse(load(INSTITUTION, args.dir), load(FIELD_OF_STUDY, args.dir))
    counts = summary(data)
    print(json.dumps(counts, indent=2))
    for kind, expected in EXPECTED.items():
        if counts[kind] != expected:
            raise ValueError(f"Expected {expected} {kind}, parsed {counts[kind]}")
    if args.do_import:
        print(json.dumps(ingest(data, root, key), indent=2))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, RuntimeError, urllib.error.URLError, KeyError, zipfile.BadZipFile) as err:
        print(f"College Scorecard import failed closed: {err}", file=sys.stderr)
        sys.exit(2)
