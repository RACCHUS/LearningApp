#!/usr/bin/env python3
"""ANA-006: concurrent load baseline for the learner paths, LOCAL stack only.

Creates synthetic learners on the local Supabase stack, then runs the main
learner calls concurrently through PostgREST and prints p50/p95/p99 latency
and error counts per call. Deletes the learners afterwards.

    python tool/supabase_load_baseline.py --api http://127.0.0.1:54321 \
        --users 20 --rounds 10 --concurrency 10

Keys come from `supabase status -o env`. The script refuses any API URL that
is not localhost/127.0.0.1: never point load at production.
"""
from __future__ import annotations

import argparse
import json
import statistics
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

PROGRESS_COLUMNS = ("content_kind,content_id,version_key,reporting_date_utc,"
                    "completed,active_seconds,updated_at")


def env_keys(cwd: str) -> dict[str, str]:
    out = subprocess.run(["supabase", "status", "-o", "env"], capture_output=True,
                         text=True, cwd=cwd).stdout
    pairs = (line.split("=", 1) for line in out.splitlines() if "=" in line)
    return {k: v.strip('"') for k, v in pairs}


class Api:
    def __init__(self, base: str, anon: str, service: str):
        host = base.split("//", 1)[-1].split(":", 1)[0].split("/", 1)[0]
        if host not in ("127.0.0.1", "localhost"):
            sys.exit(f"Refusing non-local API {base}: load tests run locally only.")
        self.base, self.anon, self.service = base.rstrip("/"), anon, service

    def call(self, path, method="GET", body=None, token=None, key=None, headers=None):
        key = key or self.anon
        req = urllib.request.Request(self.base + path, method=method,
                                     data=None if body is None else json.dumps(body).encode())
        req.add_header("apikey", key)
        req.add_header("Authorization", f"Bearer {token or key}")
        req.add_header("Content-Type", "application/json")
        for k, v in (headers or {}).items():
            req.add_header(k, v)
        t0 = time.perf_counter()
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                raw = r.read()
                return r.status, (json.loads(raw) if raw else None), time.perf_counter() - t0
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode()[:200], time.perf_counter() - t0


def iso(d: datetime) -> str:
    return d.strftime("%Y-%m-%dT%H:%M:%S.000Z")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--api", default="http://127.0.0.1:54321")
    ap.add_argument("--cwd", default=".")
    ap.add_argument("--users", type=int, default=20)
    ap.add_argument("--rounds", type=int, default=10)
    ap.add_argument("--concurrency", type=int, default=10)
    a = ap.parse_args()
    keys = env_keys(a.cwd)
    api = Api(a.api, keys["ANON_KEY"], keys["SERVICE_ROLE_KEY"])

    users = []
    try:
        for i in range(a.users):
            email, pw = f"load-{uuid.uuid4().hex[:10]}@example.test", f"L-{uuid.uuid4()}!"
            s, u, _ = api.call("/auth/v1/admin/users", "POST",
                               {"email": email, "password": pw, "email_confirm": True},
                               key=api.service)
            if s != 200:
                sys.exit(f"could not create user: {s} {u}")
            api.call("/rest/v1/users", "POST", {"id": u["id"], "email": email}, key=api.service)
            s, t, _ = api.call("/auth/v1/token?grant_type=password", "POST",
                               {"email": email, "password": pw})
            users.append((u["id"], t["access_token"]))

        def learner_round(uid_tok_round):
            (uid, tok), rnd = uid_tok_round
            out = []
            end = datetime.now(timezone.utc).replace(microsecond=0) - timedelta(seconds=rnd * 61)
            events = [{
                "idempotency_key": str(uuid.uuid4()), "content_kind": "bundled_asset_lesson",
                "content_id": f"prog_0{1 + rnd % 3}_load", "version_key": "unversioned",
                "event_type": "active_study_interval", "occurred_at": iso(end),
                "interval_start": iso(end - timedelta(seconds=60)), "interval_end": iso(end),
            }]
            calls = [
                ("record_learner_progress", "/rest/v1/rpc/record_learner_progress", "POST",
                 {"p_events": events}, {}),
                ("progress_tab_rows", f"/rest/v1/learner_activity_progress?select={PROGRESS_COLUMNS}"
                 f"&user_id=eq.{uid}&order=reporting_date_utc.desc", "GET", None,
                 {"Range-Unit": "items", "Range": "0-999"}),
                ("review_items", f"/rest/v1/review_items?select=id&user_id=eq.{uid}&limit=50",
                 "GET", None, {}),
                ("learning_contexts", f"/rest/v1/learning_contexts?select=id&user_id=eq.{uid}",
                 "GET", None, {}),
                ("site_feature_snapshot", "/rest/v1/rpc/get_site_feature_snapshot", "POST", {}, {}),
                ("list_my_progress_resets", "/rest/v1/rpc/list_my_progress_resets", "POST", {}, {}),
            ]
            for name, path, method, body, hdr in calls:
                s, _, dt = api.call(path, method, body, token=tok, headers=hdr)
                out.append((name, s, dt))
            return out

        work = [(u, r) for r in range(a.rounds) for u in users]
        t0 = time.perf_counter()
        with ThreadPoolExecutor(max_workers=a.concurrency) as pool:
            results = [x for batch in pool.map(learner_round, work) for x in batch]
        wall = time.perf_counter() - t0

        by = {}
        for name, status, dt in results:
            by.setdefault(name, []).append((status, dt * 1000))
        report = {"users": a.users, "rounds": a.rounds, "concurrency": a.concurrency,
                  "requests": len(results), "wall_s": round(wall, 1),
                  "throughput_rps": round(len(results) / wall, 1), "calls": {}}
        for name, rows in by.items():
            ms = sorted(d for _, d in rows)
            q = statistics.quantiles(ms, n=100) if len(ms) > 1 else ms * 100
            report["calls"][name] = {
                "n": len(ms), "errors": sum(1 for s, _ in rows if s >= 400),
                "p50_ms": round(q[49], 1), "p95_ms": round(q[94], 1), "p99_ms": round(q[98], 1),
                "max_ms": round(ms[-1], 1)}
        print(json.dumps(report, indent=2))
    finally:
        for uid, _ in users:
            api.call(f"/auth/v1/admin/users/{uid}", "DELETE", key=api.service)
            api.call(f"/rest/v1/users?id=eq.{uid}", "DELETE", key=api.service)


if __name__ == "__main__":
    main()
