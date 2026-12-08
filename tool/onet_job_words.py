#!/usr/bin/env python3
"""Builds the résumé builder's job words from the O*NET 31.0 Database (NS-4).

For each occupation the app keeps its title, up to eight skills rated most
important and up to five core tasks, most important first. The file ships
with the app and is read on the device: the job a learner looks up is never
sent anywhere.

Usage:
  python tool/onet_job_words.py --check             # offline, run in CI
  python tool/onet_job_words.py --write             # downloads the pinned files
  python tool/onet_job_words.py --write --dir DIR   # uses files already in DIR

Licence: CC BY 4.0, https://www.onetcenter.org/license_db.html. The credit
line below is the one O*NET asks for when information is changed or selected.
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
ASSET = ROOT / "assets" / "onet" / "onet_31_0_job_words.json"

RELEASE = "O*NET 31.0"
BASE_URL = "https://www.onetcenter.org/dl_files/database/db_31_0_csv/"
SOURCE_URL = "https://www.onetcenter.org/database.html"
LICENSE_URL = "https://creativecommons.org/licenses/by/4.0/"

# SHA-256 of each file as downloaded on 2026-12-08.
FILES = {
    "occupation_data.csv": "a09eae1d6609686e44e05b7290993a1c8b523d8ca224bc0eedc194c855c3ee02",
    "essential_skills.csv": "68c4d31d8c55077238395dca40cc4e6d32e6a608b5474bb8264b1f98ae415bd7",
    "transferable_skills.csv": "f17d0419e818a3bf2f55076510c76c4aef01cc8f5aee2670d2f44f6f44ac60f7",
    "task_statements.csv": "4568e14d8db6f05551ad37e056e909b13ebae4a26bcb5ff915bb5f281d582c57",
    "task_ratings.csv": "52ee4ad320f1ca3c3865795aefc7393d422a9bfbfea3a5b5d9eaf2928c10eafe",
}

CREDIT = (
    "This page includes information from the O*NET 31.0 Database by the U.S. "
    "Department of Labor, Employment and Training Administration (USDOL/ETA). "
    "Used under the CC BY 4.0 license. O*NET® is a trademark of USDOL/ETA. "
    "LearningApp has modified all or some of this information. USDOL/ETA has "
    "not approved, endorsed, or tested these modifications."
)
CHANGES = (
    "For each occupation LearningApp keeps the title, up to 8 skills from the "
    "Essential Skills and Transferable Skills files rated 3.0 or more in "
    "importance (most important first), and up to 5 core tasks (most "
    "important first). Everything else is left out."
)

MAX_SKILLS = 8
MAX_TASKS = 5
MIN_IMPORTANCE = 3.0
MAX_BYTES = 800_000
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


def build(folder: Path | None = None) -> dict:
    titles = {r["O*NET-SOC Code"]: r["Title"].strip() for r in _load("occupation_data.csv", folder)}

    skills: dict[str, list[tuple[float, str]]] = defaultdict(list)
    for name in ("essential_skills.csv", "transferable_skills.csv"):
        for r in _load(name, folder):
            if r["Scale ID"] != "IM" or r["Recommend Suppress"] == "Y" or r["Not Relevant"] == "Y":
                continue
            value = float(r["Data Value"])
            if value >= MIN_IMPORTANCE:
                skills[r["O*NET-SOC Code"]].append((value, r["Element Name"].strip()))

    importance: dict[tuple[str, str], float] = {}
    for r in _load("task_ratings.csv", folder):
        if r["Scale ID"] == "IM" and r["Recommend Suppress"] != "Y":
            importance[(r["O*NET-SOC Code"], r["Task ID"])] = float(r["Data Value"])

    tasks: dict[str, list[tuple[float, int, str]]] = defaultdict(list)
    for r in _load("task_statements.csv", folder):
        if r["Task Type"] != "Core":
            continue
        code = r["O*NET-SOC Code"]
        tasks[code].append((importance.get((code, r["Task ID"]), 0.0), -int(r["Task ID"]), r["Task"].strip()))

    names = sorted({n for rows in skills.values() for _, n in rows})
    index = {n: i for i, n in enumerate(names)}
    jobs = []
    for code in sorted(titles):
        top_skills = [n for _, n in sorted(skills.get(code, []), key=lambda x: (-x[0], x[1]))][:MAX_SKILLS]
        top_tasks = [t for *_, t in sorted(tasks.get(code, []), reverse=True)][:MAX_TASKS]
        if not top_skills and not top_tasks:
            continue
        jobs.append({
            "code": code,
            "title": titles[code],
            "skills": [index[n] for n in top_skills],
            "tasks": top_tasks,
        })

    return {
        "schema_version": 1,
        "release": RELEASE,
        "source_url": SOURCE_URL,
        "license_url": LICENSE_URL,
        "credit": CREDIT,
        "changes": CHANGES,
        "files": FILES,
        "skills": names,
        "jobs": jobs,
    }


def encode(words: dict) -> str:
    return json.dumps(words, ensure_ascii=False, separators=(",", ":")) + "\n"


def check(words: dict, size: int) -> list[str]:
    problems = []
    if size > MAX_BYTES:
        problems.append(f"the file is {size} bytes; the limit is {MAX_BYTES}")
    for key, value in (("schema_version", 1), ("release", RELEASE), ("credit", CREDIT),
                       ("changes", CHANGES), ("license_url", LICENSE_URL), ("files", FILES)):
        if words.get(key) != value:
            problems.append(f"{key} differs from the generator")
    names = words.get("skills", [])
    if not names or names != sorted(set(names)):
        problems.append("skills must be a sorted list of distinct names")
    jobs = words.get("jobs", [])
    if len(jobs) < 800:
        problems.append(f"only {len(jobs)} occupations")
    codes = [j.get("code") for j in jobs]
    if codes != sorted(set(codes)):
        problems.append("occupation codes must be sorted and distinct")
    for j in jobs:
        code = j.get("code", "?")
        if not isinstance(j.get("title"), str) or not j["title"].strip():
            problems.append(f"{code}: no title")
        skill_ids = j.get("skills", [])
        if len(skill_ids) > MAX_SKILLS or len(set(skill_ids)) != len(skill_ids) or any(
                not isinstance(i, int) or not 0 <= i < len(names) for i in skill_ids):
            problems.append(f"{code}: bad skills")
        task_list = j.get("tasks", [])
        if len(task_list) > MAX_TASKS or any(not isinstance(t, str) or not t.strip() for t in task_list):
            problems.append(f"{code}: bad tasks")
        if not skill_ids and not task_list:
            problems.append(f"{code}: no skills or tasks")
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
    raise SystemExit(main())
