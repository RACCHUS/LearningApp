#!/usr/bin/env python3
"""Builds the job finder's names, interest scores and Job Zones from O*NET 31.0.

Help me figure it out (LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md,
§12.1 and §12.2, step FIO-1). For each occupation the app keeps:

- every other name O*NET lists for it (reported titles first, then short
  titles such as "RN", then the rest), so a learner finds "Registered Nurses"
  by typing "staff nurse" or "RN";
- its six interest scores (Realistic, Investigative, Artistic, Social,
  Enterprising, Conventional), so picked interests can be turned into jobs;
- its Job Zone (1 to 5: how much preparation the job usually needs).

The file ships with the app and is read on the device, only when the job
search opens: what a learner types is never sent anywhere.

Usage:
  python tool/onet_job_finder.py --check             # offline, run in CI
  python tool/onet_job_finder.py --write             # downloads the pinned files
  python tool/onet_job_finder.py --write --dir DIR   # uses files already in DIR

Licence: CC BY 4.0, https://www.onetcenter.org/license_db.html. The credit
line is the one O*NET asks for when information is changed or selected.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import sys
import urllib.request
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / "assets" / "onet" / "onet_31_0_job_finder.json"

RELEASE = "O*NET 31.0"
BASE_URL = "https://www.onetcenter.org/dl_files/database/db_31_0_csv/"
SOURCE_URL = "https://www.onetcenter.org/database.html"
LICENSE_URL = "https://creativecommons.org/licenses/by/4.0/"

# SHA-256 of each file as downloaded on 2026-12-10.
FILES = {
    "occupation_data.csv": "a09eae1d6609686e44e05b7290993a1c8b523d8ca224bc0eedc194c855c3ee02",
    "sample_of_reported_titles.csv": "5d76040b7b0602ea217660648f8363e7980edd1870f96574a2eeaa6a822d2666",
    "job_titles.csv": "75a3b46d6edc5996117c10c9ed488c9a06f7495d02969e9d12873ab14a21540c",
    "career_interest_types.csv": "19f452d51b81a4d59389b500f85baf252563858f596124fe446dd436a9f41206",
    "job_zones.csv": "093f01891ac2e602a8cc6c859ecb619b5bc00eb50cd3f3c1134c05b704481944",
}

CREDIT = (
    "This page includes information from the O*NET 31.0 Database by the U.S. "
    "Department of Labor, Employment and Training Administration (USDOL/ETA). "
    "Used under the CC BY 4.0 license. O*NET® is a trademark of USDOL/ETA. "
    "LearningApp has modified all or some of this information. USDOL/ETA has "
    "not approved, endorsed, or tested these modifications."
)
CHANGES = (
    "For each occupation LearningApp keeps the other names listed in the "
    "Sample of Reported Titles and Job Titles files (reported titles first, "
    "then short titles, then the rest; repeats and the occupation's own title "
    "left out), the six Occupational Interests scores rounded to two decimals, "
    "and the Job Zone. Occupations without interest scores or a Job Zone "
    "(the \"All Other\" groups) and everything else are left out."
)

# Fixed order of the six interest areas; each job's scores follow it.
INTEREST_AREAS = ["Realistic", "Investigative", "Artistic", "Social", "Enterprising", "Conventional"]

MAX_BYTES = 1_500_000
MIN_JOBS = 800
MAX_DOWNLOAD = 64 * 1024 * 1024


def _fetch(name: str) -> bytes:
    request = urllib.request.Request(
        BASE_URL + name, headers={"User-Agent": "Mozilla/5.0 LearningAppJobWords/1.0"}
    )
    with urllib.request.urlopen(request, timeout=180) as response:
        data = response.read(MAX_DOWNLOAD + 1)
    if len(data) > MAX_DOWNLOAD:
        raise ValueError(f"{name} is larger than expected")
    return data


def _load(name: str, folder: Path | None) -> list[dict[str, str]]:
    data = (folder / name).read_bytes() if folder else _fetch(name)
    digest = hashlib.sha256(data).hexdigest()
    if digest != FILES[name]:
        raise ValueError(f"{name}: SHA-256 {digest} is not the pinned {FILES[name]}")
    return list(csv.DictReader(io.StringIO(data.decode("utf-8-sig"))))


def _clean(text: str) -> str:
    return " ".join(text.split())


def build(folder: Path | None = None) -> dict:
    titles = {r["O*NET-SOC Code"]: _clean(r["Title"]) for r in _load("occupation_data.csv", folder)}

    # Names in the order a learner is most likely to use them.
    ranked: dict[str, list[tuple[int, str]]] = defaultdict(list)
    for r in _load("sample_of_reported_titles.csv", folder):
        rank = 0 if r["Shown in My Next Move"] == "Y" else 1
        ranked[r["O*NET-SOC Code"]].append((rank, _clean(r["Reported Job Title"])))
    job_titles = _load("job_titles.csv", folder)
    for r in job_titles:
        if r["Short Title"].strip():
            ranked[r["O*NET-SOC Code"]].append((2, _clean(r["Short Title"])))
    for r in job_titles:
        ranked[r["O*NET-SOC Code"]].append((3, _clean(r["Job Title"])))

    scores: dict[str, dict[str, float]] = defaultdict(dict)
    for r in _load("career_interest_types.csv", folder):
        if r["Scale ID"] == "OI" and r["Element Name"] in INTEREST_AREAS:
            scores[r["O*NET-SOC Code"]][r["Element Name"]] = round(float(r["Data Value"]), 2)

    zones = {r["O*NET-SOC Code"]: int(r["Job Zone"]) for r in _load("job_zones.csv", folder)}

    jobs = []
    for code in sorted(titles):
        seen = {titles[code].casefold()}
        names = []
        # A stable sort keeps the files' own order within each rank.
        for _, name in sorted(ranked.get(code, []), key=lambda x: x[0]):
            key = name.casefold()
            if name and key not in seen:
                seen.add(key)
                names.append(name)
        job_scores = scores.get(code, {})
        zone = zones.get(code)
        # O*NET rates neither for its "All Other" groups; the app's job list
        # (onet_31_0_job_words.json) leaves them out too.
        if len(job_scores) != 6 or zone is None:
            continue
        jobs.append({
            "code": code,
            "zone": zone,
            "interests": [job_scores[a] for a in INTEREST_AREAS],
            "names": names,
        })

    return {
        "schema_version": 1,
        "release": RELEASE,
        "source_url": SOURCE_URL,
        "license_url": LICENSE_URL,
        "credit": CREDIT,
        "changes": CHANGES,
        "files": FILES,
        "interest_areas": INTEREST_AREAS,
        "jobs": jobs,
    }


def encode(finder: dict) -> str:
    return json.dumps(finder, ensure_ascii=False, separators=(",", ":")) + "\n"


def check(finder: dict, size: int) -> list[str]:
    problems = []
    if size > MAX_BYTES:
        problems.append(f"the file is {size} bytes; the limit is {MAX_BYTES}")
    for key, value in (("schema_version", 1), ("release", RELEASE), ("credit", CREDIT),
                       ("changes", CHANGES), ("license_url", LICENSE_URL), ("files", FILES),
                       ("interest_areas", INTEREST_AREAS)):
        if finder.get(key) != value:
            problems.append(f"{key} differs from the generator")
    jobs = finder.get("jobs", [])
    if len(jobs) < MIN_JOBS:
        problems.append(f"only {len(jobs)} occupations")
    codes = [j.get("code") for j in jobs]
    if codes != sorted(set(codes)):
        problems.append("occupation codes must be sorted and distinct")
    for j in jobs:
        code = j.get("code", "?")
        names = j.get("names", [])
        if not isinstance(names, list) or any(not isinstance(n, str) or not n.strip() for n in names):
            problems.append(f"{code}: bad names")
        elif len({n.casefold() for n in names}) != len(names):
            problems.append(f"{code}: repeated names")
        interests = j.get("interests")
        if not isinstance(interests, list) or len(interests) != 6 or any(
                isinstance(v, bool) or not isinstance(v, (int, float)) or not 1 <= v <= 7
                for v in interests):
            problems.append(f"{code}: interests must be six scores from 1 to 7")
        if j.get("zone") not in (1, 2, 3, 4, 5):
            problems.append(f"{code}: Job Zone must be 1 to 5")
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="check the shipped file, offline")
    mode.add_argument("--write", action="store_true", help="rebuild the file from the pinned sources")
    parser.add_argument("--dir", type=Path, help="read the CSV files from this folder instead of downloading")
    parser.add_argument("--asset", type=Path, default=ASSET)
    args = parser.parse_args(argv)

    if args.write:
        text = encode(build(args.dir))
        args.asset.parent.mkdir(parents=True, exist_ok=True)
        args.asset.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {args.asset} ({len(text.encode('utf-8'))} bytes)")

    raw = args.asset.read_bytes()
    problems = check(json.loads(raw), len(raw))
    for p in problems:
        print(f"ERROR: {p}", file=sys.stderr)
    if problems:
        return 1
    print(f"{args.asset.name}: OK ({len(json.loads(raw)['jobs'])} occupations)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
