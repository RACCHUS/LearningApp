"""Scheduled dead-link check for external resources (master plan v2.6 §7.5,
§9.3): every source and companion URL in content/bridges and
content/companions, every source of a readiness checklist in
content/checklists and every hand-off card of Help me figure it out
(content/figure_it_out/question_map.json, figure-it-out plan §4.2) and of
the topic directory (data/directory/, §7) must still respond, and so must
every link of a catalog
resource that has an objective map (data/resource_maps/): only those can
be recommended. A resource without a map is not checked, because some
publishers refuse automated requests. Exits 1 when any link is dead, so
the scheduled workflow fails and the owner is notified; nothing in the app
changes automatically. A directory link that a site refuses to scripts
(401, 403, 429 or a server error) is listed as unsure, not dead.

    python tool/check_external_links.py
"""
from __future__ import annotations

import glob
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
USER_AGENT = "LearningApp-link-check/1 (+https://learningapp-2ed8a.web.app)"


def collect_urls(root: Path = REPO) -> dict[str, list[str]]:
    """URL -> files that cite it."""
    found: dict[str, list[str]] = {}
    for path in sorted(glob.glob(str(root / "content" / "bridges" / "*.bridge.json"))
                       + glob.glob(str(root / "content" / "companions" / "*.companion.json"))):
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        urls = [s.get("url") for s in data.get("sources") or []]
        urls.append((data.get("resource") or {}).get("url"))
        for url in urls:
            if isinstance(url, str) and url.startswith("https://"):
                found.setdefault(url, []).append(Path(path).name)
    for path in sorted(glob.glob(str(root / "content" / "checklists" / "*.json"))):
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        for checklist in data.get("checklists") or []:
            for src in checklist.get("sources") or []:
                url = src.get("url")
                if isinstance(url, str) and url.startswith("https://"):
                    found.setdefault(url, []).append(Path(path).name)
    question_map = root / "content" / "figure_it_out" / "question_map.json"
    if question_map.exists():
        data = json.loads(question_map.read_text(encoding="utf-8"))
        for card in (data.get("hand_offs") or {}).values():
            url = card.get("url")
            if isinstance(url, str) and url.startswith("https://"):
                found.setdefault(url, []).append(question_map.name)
    # The topic directory (figure-it-out plan §7, FIO-10): every free way to
    # learn an entry and every official credential page.
    for path in sorted(glob.glob(str(root / "data" / "directory" / "*.json"))):
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        for entry in data.get("entries") or []:
            links = [w.get("url") for w in entry.get("free_ways") or []]
            links.append((entry.get("credential") or {}).get("url"))
            for url in links:
                if isinstance(url, str) and url.startswith("https://"):
                    found.setdefault(url, []).append(Path(path).name)
    import yaml  # only the catalog part needs it

    mapped: dict[str, list[str]] = {}
    for path in sorted(glob.glob(str(root / "data" / "resource_maps" / "*.yaml"))):
        doc = yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}
        urls = [s.get("locator") for c in doc.get("coverage") or [] for s in c.get("sections") or []]
        mapped.setdefault(str(doc.get("resource_id")), []).extend(u for u in urls if u)
        for url in urls:
            if isinstance(url, str) and url.startswith("https://"):
                found.setdefault(url, []).append(Path(path).name)
    for rid in mapped:
        record = root / "data" / "external_resources" / f"{rid}.yaml"
        if record.exists():
            url = (yaml.safe_load(record.read_text(encoding="utf-8")) or {}).get("canonical_url")
            if isinstance(url, str) and url.startswith("https://"):
                found.setdefault(url, []).append(record.name)
    return found


def check(url: str) -> int | str:
    """HTTP status, or an error name. HEAD first; any HEAD error is tried
    again with GET, since some sites answer HEAD with 404 or 405 for pages
    that open fine."""
    for method in ("HEAD", "GET"):
        req = urllib.request.Request(url, method=method, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                return resp.status
        except urllib.error.HTTPError as e:
            if method == "HEAD":
                continue
            return e.code
        except (urllib.error.URLError, TimeoutError) as e:
            if method == "HEAD":
                continue
            return type(e).__name__
    return "unreachable"


def is_dead(status: int | str) -> bool:
    return not (isinstance(status, int) and status < 400)


# Answers that only mean "this site does not like scripts". Many government
# sites send them to every script, so for directory links they are listed
# as unsure (a person or Claude opens those by hand), as in the monthly
# official-link check; only a page that is clearly gone fails the run.
UNSURE = {401, 403, 405, 429}


def is_unsure(status: int | str, files: list[str], root: Path = REPO) -> bool:
    directory = {Path(p).name for p in glob.glob(str(root / "data" / "directory" / "*.json"))}
    if not files or not set(files) <= directory:
        return False
    if isinstance(status, int):
        return status in UNSURE or status >= 500
    return status in {"timeout", "TimeoutError", "RemoteDisconnected"}


def main() -> int:
    urls = collect_urls()
    dead = []
    for url, files in sorted(urls.items()):
        status = check(url)
        unsure = is_dead(status) and is_unsure(status, files)
        mark = "unsure" if unsure else "DEAD" if is_dead(status) else "ok"
        print(f"{mark:6} {status} {url}  ({', '.join(files)})")
        if is_dead(status) and not unsure:
            dead.append(url)
    print(f"{len(urls)} link(s) checked, {len(dead)} dead.")
    return 1 if dead else 0


if __name__ == "__main__":
    raise SystemExit(main())
