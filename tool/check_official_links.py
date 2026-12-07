"""Monthly official-link check (content freshness FR-4).

Tries every published official link, licence pathway source and exam rule
list source (``list_content_links_for_check``). A link that is clearly gone
(HTTP 404 or 410, a host that no longer exists, a refused connection or a
broken certificate), twice in a row, goes on the owner's review list as
``link_broken`` (``report_content_link_broken``). Answers that only mean
"this site does not like scripts" (401, 403, 429, 5xx, timeouts) are listed
as "unsure" and not reported: a person or Claude checks those by hand.
Nothing learners see changes.

    python tool/check_official_links.py            # check and print
    python tool/check_official_links.py --report   # also raise review items

Needs SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY.
"""
from __future__ import annotations

import argparse
import socket
import ssl
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Callable

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_open_source_versions import _rpc  # noqa: E402

USER_AGENT = "LearningApp-link-check/1 (+https://learningapp-2ed8a.web.app)"
TIMEOUT = 20
GONE_STATUSES = {404, 410}

OK, BROKEN, UNSURE = "ok", "broken", "unsure"


def _open(url: str, method: str) -> int:
    req = urllib.request.Request(url, method=method, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        if method == "GET":
            resp.read(1024)
        return resp.status


def classify_error(exc: BaseException) -> tuple[str, str]:
    """(state, detail) for a failed request."""
    if isinstance(exc, urllib.error.HTTPError):
        return (BROKEN if exc.code in GONE_STATUSES else UNSURE), f"HTTP {exc.code}"
    reason = exc.reason if isinstance(exc, urllib.error.URLError) else exc
    if isinstance(reason, socket.gaierror):
        return BROKEN, "host not found"
    if isinstance(reason, ConnectionRefusedError):
        return BROKEN, "connection refused"
    if isinstance(reason, ssl.SSLCertVerificationError):
        return BROKEN, "certificate not valid"
    if isinstance(reason, (TimeoutError, socket.timeout)):
        return UNSURE, "timed out"
    return UNSURE, type(reason).__name__


def check_url(url: str, opener: Callable[[str, str], int] = _open) -> tuple[str, str]:
    """HEAD first; some servers refuse HEAD, so anything but success is
    retried as GET."""
    try:
        return OK, f"HTTP {opener(url, 'HEAD')}"
    except Exception:  # noqa: BLE001 - every failure is retried as GET
        pass
    try:
        return OK, f"HTTP {opener(url, 'GET')}"
    except Exception as exc:  # noqa: BLE001
        return classify_error(exc)


def run(links: list[dict], opener: Callable[[str, str], int] = _open,
        pause: Callable[[float], None] = time.sleep, retry_after: float = 30.0) -> list[dict]:
    """Each link with its state. A broken link is tried once more later."""
    rows = []
    for link in links:
        state, detail = check_url(link["url"], opener)
        rows.append({**link, "state": state, "detail": detail})
        pause(1.0)
    broken = [r for r in rows if r["state"] == BROKEN]
    if broken:
        pause(retry_after)
        for r in broken:
            state, detail = check_url(r["url"], opener)
            if state != BROKEN:
                r["state"], r["detail"] = UNSURE, f"failed once ({r['detail']}), then {detail}"
    return rows


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--report", action="store_true", help="raise link_broken review items")
    args = ap.parse_args(argv)

    links = _rpc("list_content_links_for_check", {}) or []
    rows = run(links)
    counts = {s: sum(1 for r in rows if r["state"] == s) for s in (OK, BROKEN, UNSURE)}
    print(f"Checked {len(rows)} links: {counts[OK]} ok, {counts[BROKEN]} broken, {counts[UNSURE]} unsure")
    for r in rows:
        if r["state"] != OK:
            print(f"- {r['state'].upper()}: {r['label']} <{r['url']}> {r['detail']}")
    if args.report:
        raised = 0
        for r in rows:
            if r["state"] == BROKEN:
                raised += int(_rpc("report_content_link_broken", {
                    "p_item_kind": r["item_kind"], "p_item_key": r["item_key"],
                    "p_url": r["url"], "p_detail": r["detail"]}) or 0)
        print(f"link_broken review items raised: {raised}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
