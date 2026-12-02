#!/usr/bin/env python3
"""Check a served copy of the public site: real 200/404, canonicals, robots.

Run it against a preview channel before promoting, and against the live host
after. It only reads pages; it changes nothing.

    python3 tool/verify_public_site.py --base https://HOST --expect published
    python3 tool/verify_public_site.py --base https://PREVIEW-HOST \
        --origin https://HOST --expect published

``--base`` is where pages are fetched from. ``--origin`` is the host the pages
must name as canonical (defaults to ``--base``); the two differ on a preview
channel. ``--expect preview`` checks a noindex draft build instead.

Exit 0 when every check passes, 1 otherwise (all failures are printed).
Standard library only.
"""
from __future__ import annotations

import argparse
import re
import sys
import urllib.error
import urllib.request
from urllib.parse import urlsplit

TIMEOUT_SECONDS = 20
USER_AGENT = "LearningApp-public-site-check/1"
MISSING_PATH = "/this-page-should-not-exist-7f3a9c/"
# The only scripts an ad page may carry, and only with --allow-ads.
AD_SCRIPTS = ('src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=ca-pub-',
              'src="/assets/ad-slot.js"')
LOOPBACK = {"127.0.0.1", "localhost", "[::1]", "::1"}


def checked_base(value: str) -> str:
    parsed = urlsplit(value)
    local = parsed.scheme == "http" and (parsed.hostname or "") in LOOPBACK
    if not (parsed.scheme == "https" or local) or not parsed.netloc or parsed.username \
            or parsed.path not in ("", "/") or parsed.query or parsed.fragment:
        raise ValueError("Base must be an HTTPS site root (or http on this machine)")
    return value.rstrip("/")


def fetch(url: str) -> tuple[int, str]:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
            return response.status, response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode("utf-8", "replace")


def meta(html: str, name: str) -> str | None:
    match = re.search(r'<meta name="' + re.escape(name) + r'" content="([^"]*)"', html)
    return match.group(1) if match else None


def check_page(base: str, loc: str, origin: str, titles: dict[str, str],
               allow_ads: bool = False) -> list[str]:
    failures: list[str] = []
    path = loc[len(origin):]
    status, html = fetch(base + path)
    if status != 200:
        return [f"{path}: HTTP {status}, expected 200"]
    canonical = re.search(r'<link rel="canonical" href="([^"]*)"', html)
    if not canonical or canonical.group(1) != loc:
        failures.append(f"{path}: canonical is not {loc}")
    if meta(html, "robots") != "index,follow":
        failures.append(f"{path}: robots meta is not index,follow")
    if len(re.findall(r"<h1[ >]", html)) != 1:
        failures.append(f"{path}: expected exactly one h1")
    if not meta(html, "description"):
        failures.append(f"{path}: missing meta description")
    title = re.search(r"<title>([^<]*)</title>", html)
    if not title or not title.group(1).strip():
        failures.append(f"{path}: missing title")
    elif title.group(1) in titles:
        failures.append(f"{path}: same title as {titles[title.group(1)]}")
    else:
        titles[title.group(1)] = path
    scripts = [attrs for attrs in re.findall(r"<script\b([^>]*)>", html)
               if 'type="application/ld+json"' not in attrs]
    labelled_ad = 'aria-label="Advertisement"' in html
    if allow_ads and labelled_ad:
        scripts = [attrs for attrs in scripts if not any(known in attrs for known in AD_SCRIPTS)]
    if scripts:
        failures.append(f"{path}: contains executable script")
    if "Draft preview" in html:
        failures.append(f"{path}: draft banner on a published page")
    return failures


def verify(base: str, origin: str | None = None, expect: str = "published",
           allow_ads: bool = False) -> list[str]:
    base = checked_base(base)
    origin = checked_base(origin) if origin else base
    failures: list[str] = []

    status, robots = fetch(base + "/robots.txt")
    if status != 200:
        failures.append(f"/robots.txt: HTTP {status}")
    status, sitemap = fetch(base + "/sitemap.xml")
    if status != 200:
        failures.append(f"/sitemap.xml: HTTP {status}")
        sitemap = ""
    locs = re.findall(r"<loc>([^<]+)</loc>", sitemap)

    status, _ = fetch(base + MISSING_PATH)
    if status != 404:
        failures.append(f"unknown path returned HTTP {status}, expected 404")

    blocks_everything = any(line.strip() == "Disallow: /" for line in robots.splitlines())
    if expect == "preview":
        if not blocks_everything:
            failures.append("/robots.txt: preview must disallow everything")
        if locs:
            failures.append("/sitemap.xml: preview must list no pages")
        status, home = fetch(base + "/")
        if status != 200 or meta(home, "robots") != "noindex,nofollow":
            failures.append("/: preview homepage must be served noindex,nofollow")
        return failures

    if blocks_everything:
        failures.append("/robots.txt: published site disallows everything")
    if f"Sitemap: {origin}/sitemap.xml" not in robots:
        failures.append(f"/robots.txt: does not name {origin}/sitemap.xml")
    if origin + "/" not in locs:
        failures.append("/sitemap.xml: homepage is not listed")
    titles: dict[str, str] = {}
    for loc in locs:
        if not loc.startswith(origin + "/"):
            failures.append(f"/sitemap.xml: {loc} is not on {origin}")
            continue
        failures.extend(check_page(base, loc, origin, titles, allow_ads))
    return failures


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--base", required=True, help="Site root to fetch from")
    parser.add_argument("--origin", help="Canonical site root the pages must name")
    parser.add_argument("--expect", choices=("published", "preview"), default="published")
    parser.add_argument("--allow-ads", action="store_true",
                        help="Accept the ad loader on pages that carry a labelled ad slot "
                             "(only when display ads were enabled on purpose)")
    args = parser.parse_args()
    failures = verify(args.base, args.origin, args.expect, args.allow_ads)
    for failure in failures:
        print("FAIL " + failure)
    if not failures:
        print(f"OK: {args.expect} site at {args.base} passed every check.")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
