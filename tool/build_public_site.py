#!/usr/bin/env python3
"""Dependency-free, offline static public LearningApp website builder.

No Supabase credentials, learner records, AI calls, remote content or network.
Editorial material is DRAFT until an explicit approved publication record is
provided. Preview output is universally noindex and may never be deployed.
"""
from __future__ import annotations

import argparse
import html
import json
import re
from datetime import date
from pathlib import Path
from urllib.parse import urlsplit
from xml.sax.saxutils import escape as xml_escape

import public_site_commercial as commercial

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "public_site" / "content" / "pages.json"
CSS = ROOT / "public_site" / "assets" / "site.css"
COMMERCIAL = ROOT / "public_site" / "content" / "commercial.json"
MAIN_NAV = ("", "how-it-works", "review-standards", "about")
NO_SCRIPTS_FOOTER ="No advertising or tracking scripts are used on these static pages."
VALID_TYPES = {"home", "guide", "roadmap", "about", "standards"}
REVIEWER_KINDS = {"ai", "human"}
# Only the app's public, guest-reachable destinations may be deep-linked.
APP_PATH_PATTERN = re.compile(r"/(?:learn|library)(?:\?[A-Za-z0-9=&%+._~-]+)?")
SITE_VERIFICATION_PATTERN = re.compile(r"[A-Za-z0-9_-]{20,100}")
DEFAULT_CTA = {"label": "Go to Learn in LearningApp", "app_path": "/learn"}
TITLE_MAX = 70
DESCRIPTION_RANGE = (50, 160)
# Wording a published page may never carry: promises nobody can keep, and
# leftovers that say the page is still a draft.
BANNED_PUBLISHED_PHRASES = (
    "guaranteed pass", "guarantee you will pass", "100% pass", "tax-deductible",
    "accredited", "official score", "not yet approved", "editorial draft",
)
RESERVED = {"admin", "api", "auth", "login", "settings", "account", "drafts"}
SLUG_PATTERN = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*(?:/[a-z0-9]+(?:-[a-z0-9]+)*)*")


def canonical_origin(value: str) -> str:
    parsed = urlsplit(value)
    if (parsed.scheme != "https" or not parsed.netloc or parsed.username or parsed.password
            or parsed.path not in ("", "/") or parsed.query or parsed.fragment):
        raise ValueError("Origin must be an HTTPS site root without credentials, path, query, or fragment")
    if not re.fullmatch(r"[a-zA-Z0-9.-]+(?::[0-9]{2,5})?", parsed.netloc):
        raise ValueError("Invalid origin host")
    return value.rstrip("/")


def valid_editorial_source(source: object) -> bool:
    """Validate every source reference before generating any output files.

    Sources can be HTTPS evidence links or safe relative repository file
    references. This is syntax-only validation, NOT editorial verification.
    """
    if (not isinstance(source, str) or not source
            or any(ch.isspace() or ord(ch) < 32 or ch == "\\" for ch in source)):
        return False
    if source.startswith("https://"):
        try:
            parsed = urlsplit(source)
            host = parsed.hostname or ""
            return (
                parsed.scheme == "https" and bool(host)
                and parsed.username is None and parsed.password is None
                and parsed.query == "" and parsed.fragment == ""
                and parsed.port in (None, 443)
                and re.fullmatch(r"[a-zA-Z0-9.-]+", host) is not None
            )
        except ValueError:
            return False
    if "://" in source or source.startswith(("/", ".")):
        return False
    parts = source.split("/")
    return (
        len(parts) > 0 and all(part not in ("", ".", "..") for part in parts)
        and re.fullmatch(r"[A-Za-z0-9_./-]+", source) is not None
        and "." in parts[-1]
    )


def source_url(source: object) -> object:
    """A source is a bare reference, or {"url": ..., "label": ...} for a link."""
    return source.get("url") if isinstance(source, dict) else source


def valid_source_entry(source: object) -> bool:
    if isinstance(source, dict):
        label = source.get("label")
        return (
            set(source) == {"url", "label"}
            and isinstance(source["url"], str) and source["url"].startswith("https://")
            and valid_editorial_source(source["url"])
            and isinstance(label, str) and bool(label.strip())
        )
    return valid_editorial_source(source)


def public_text(page: dict) -> str:
    parts = [page["title"], page["description"], page["heading"], page["summary"]]
    for section in page["sections"]:
        parts.append(section["heading"])
        parts.extend(section.get("paragraphs", []))
        parts.extend(section.get("items", []))
    return "\n".join(parts)


def lint_published(page: dict) -> None:
    """Editorial quality gate (MKT-102) for pages that will be indexed."""
    name = page["slug"] or "home"
    if len(page["title"]) > TITLE_MAX:
        raise ValueError(f"Editorial lint: title over {TITLE_MAX} characters on {name}")
    low, high = DESCRIPTION_RANGE
    if not low <= len(page["description"]) <= high:
        raise ValueError(f"Editorial lint: description must be {low}-{high} characters on {name}")
    lowered = public_text(page).lower()
    for phrase in BANNED_PUBLISHED_PHRASES:
        if phrase in lowered:
            raise ValueError(f"Editorial lint: banned wording '{phrase}' on {name}")
    if page["type"] == "roadmap" and not any(
            str(source_url(src)).startswith("https://") for src in page["review"]["sources"]):
        raise ValueError(f"Editorial lint: roadmap needs a public source link on {name}")


def load_manifest(path: Path) -> list[dict]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, dict) or payload.get("schema_version") != 1:
        raise ValueError("Unsupported editorial manifest version")
    pages = payload.get("pages")
    if not isinstance(pages, list) or not pages:
        raise ValueError("Editorial manifest requires pages")
    slugs: set[str] = set()
    for page in pages:
        if not isinstance(page, dict):
            raise ValueError("Each page must be an object")
        slug = page.get("slug")
        if not isinstance(slug, str) or (slug and not SLUG_PATTERN.fullmatch(slug)):
            raise ValueError("Invalid page slug")
        if slug in slugs or any(part in RESERVED for part in slug.split("/")):
            raise ValueError("Duplicate or reserved page slug")
        slugs.add(slug)
        if page.get("status") not in ("draft", "published") or page.get("type") not in VALID_TYPES:
            raise ValueError("Invalid status/type")
        for key in ("title", "description", "heading", "summary"):
            if not isinstance(page.get(key), str) or not page[key].strip():
                raise ValueError("Missing required public text: " + key)
        if not isinstance(page.get("commercial_eligible", False), bool):
            raise ValueError("commercial_eligible must be true or false")
        nav_label = page.get("nav_label")
        if nav_label is not None and (not isinstance(nav_label, str) or not nav_label.strip()):
            raise ValueError("Missing required public text: nav_label")
        sections = page.get("sections")
        if not isinstance(sections, list) or not sections:
            raise ValueError("Each page needs substantive sections")
        for section in sections:
            if not isinstance(section, dict) or not isinstance(section.get("heading"), str) or not section["heading"].strip():
                raise ValueError("Section heading required")
            paragraphs = section.get("paragraphs", [])
            items = section.get("items", [])
            for block in (paragraphs, items):
                if not isinstance(block, list) or any(not isinstance(p, str) or not p.strip() for p in block):
                    raise ValueError("Sections require plain text paragraphs")
            if not paragraphs and not items:
                raise ValueError("Sections require plain text paragraphs")
        cta = page.get("cta", DEFAULT_CTA)
        if (not isinstance(cta, dict) or set(cta) != {"label", "app_path"}
                or not isinstance(cta["label"], str) or not cta["label"].strip()
                or not isinstance(cta["app_path"], str)
                or not APP_PATH_PATTERN.fullmatch(cta["app_path"])):
            raise ValueError("Invalid app link: only /learn and /library destinations are allowed")
        # Validate draft and published source references before ANY output
        # is written, rather than raising halfway through a static build.
        review_sources = page.get("review", {}).get("sources", [])
        if not isinstance(review_sources, list):
            raise ValueError("Editorial source references must be a list")
        if any(not valid_source_entry(src) for src in review_sources):
            raise ValueError("Unsafe editorial source reference")
        if page["status"] == "published":
            review = page.get("review")
            if not isinstance(review, dict) or review.get("owner_approved") is not True:
                raise ValueError("Published page missing explicit owner approval")
            try:
                date.fromisoformat(review["reviewed_at"])
            except (ValueError, TypeError, KeyError):
                raise ValueError("Published page needs an ISO review date") from None
            if not isinstance(review.get("sources"), list) or not review["sources"]:
                raise ValueError("Published page must have a review evidence reference")
            if review.get("reviewer_kind") not in REVIEWER_KINDS:
                raise ValueError("Published page must say whether an AI or a person checked it")
            lint_published(page)
    published = [p for p in pages if p["status"] == "published"]
    for key in ("title", "description"):
        values = [p[key] for p in published]
        if len(values) != len(set(values)):
            raise ValueError(f"Editorial lint: published pages share the same {key}")
    return pages


def review_note(page: dict) -> str:
    """Say honestly who checked a published page; never present AI as a person."""
    review = page["review"]
    checked = date.fromisoformat(review["reviewed_at"])
    when = f"{checked.day} {checked.strftime('%B %Y')}"
    # Only pages with public source links show a source list to point at.
    linked = any(str(source_url(src)).startswith("https://") for src in review["sources"])
    what = "Checked against the sources above" if linked else "Checked"
    who = "an AI assistant" if review["reviewer_kind"] == "ai" else "a person"
    return f"{what} by {who} on {when}. Approved for publication by the site owner."


def path_for(slug: str) -> str:
    return "/" if not slug else "/" + slug + "/"


def text(value: str) -> str:
    return html.escape(value, quote=True)


def json_ld(value: dict) -> str:
    # Escape all script-end openers even for manually reviewed source content.
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c").replace(">", "\\u003e").replace("&", "\\u0026")


def render_page(page: dict, pages: list[dict], origin: str, app_origin: str, preview: bool,
                site_verification: str | None = None,
                placements: commercial.Placements | None = None) -> str:
    slug = page["slug"]
    # Paid placements go after everything editorial; empty unless enabled.
    paid = placements.html_for(slug) if placements else ""
    footer_note = (placements.footer if placements else None) or NO_SCRIPTS_FOOTER
    url = origin + path_for(slug)
    is_home = slug == ""
    def links(group: list[dict]) -> str:
        return "".join(
            '<a href="' + text(path_for(p["slug"])) + '">' + text(p.get("nav_label") or p["heading"]) + "</a>"
            for p in group)

    nav = links([p for p in pages if p["slug"] in MAIN_NAV])
    # Pages outside the main navigation and the roadmap list are linked from
    # the footer, so no published page is an orphan.
    more = [p for p in pages if p["slug"] not in MAIN_NAV and p["type"] != "roadmap"]
    more_nav = '<nav aria-label="More pages">' + links(more) + "</nav>\n" if more else ""
    sections = "".join(
        "<section><h2>" + text(s["heading"]) + "</h2>"
        + "".join("<p>" + text(p) + "</p>" for p in s.get("paragraphs", []))
        + ("<ul>" + "".join("<li>" + text(i) + "</li>" for i in s["items"]) + "</ul>"
           if s.get("items") else "")
        + "</section>"
        for s in page["sections"]
    )
    roadmaps = [p for p in pages if p["type"] == "roadmap"]
    if is_home and roadmaps:
        sections += (
            '<section><h2>Study roadmaps</h2><ul class="resource-links">'
            + "".join(
                '<li><a href="' + text(path_for(p["slug"])) + '">' + text(p["heading"])
                + "</a></li>" for p in roadmaps
            )
            + "</ul></section>"
        )
    # Editorial evidence links are supplied as owner-review source references.
    # Internal repository filenames are audit evidence, not web links.
    external_sources = [
        (source_url(source), source["label"] if isinstance(source, dict) else None)
        for source in page.get("review", {}).get("sources", [])
        if isinstance(source_url(source), str) and source_url(source).startswith("https://")
    ]
    for source, _label in external_sources:
        parsed = urlsplit(source)
        if (parsed.scheme != "https" or not parsed.hostname or parsed.username
                or parsed.password or parsed.fragment or parsed.query
                or not re.fullmatch(r"[a-zA-Z0-9.-]+", parsed.hostname)):
            raise ValueError("Unsafe public source reference")
    if external_sources:
        sections += (
            "<section><h2>Original sources and next steps</h2><ul class=\"resource-links\">"
            + "".join(
                '<li><a rel="noopener noreferrer" href="' + text(source)
                + '">' + text(label or urlsplit(source).hostname or source) + "</a></li>"
                for source, label in external_sources
            )
            + "</ul></section>"
        )
    app_link = app_origin + "/#/learn"
    cta = page.get("cta", DEFAULT_CTA)
    cta_link = app_origin + "/#" + cta["app_path"]
    reviewed = ("" if preview or page["status"] != "published"
                else '<p class="reviewed">' + text(review_note(page)) + "</p>")
    verification = (
        '<meta name="google-site-verification" content="' + text(site_verification) + '">\n'
        if is_home and site_verification and not preview else "")
    breadcrumbs = [] if is_home else [{
        "@type": "ListItem", "position": 1, "name": "Home", "item": origin + "/"
    }, {
        "@type": "ListItem", "position": 2, "name": page["heading"], "item": url
    }]
    structured = [{
        "@context": "https://schema.org",
        "@type": "WebPage",
        "name": page["title"],
        "url": url,
        "description": page["description"],
    }]
    if is_home:
        structured.append({
            "@context": "https://schema.org",
            "@type": "WebSite", "name": "LearningApp", "url": origin + "/"
        })
    else:
        structured.append({
            "@context": "https://schema.org",
            "@type": "BreadcrumbList", "itemListElement": breadcrumbs
        })
    robots = "noindex,nofollow" if preview else "index,follow"
    preview_banner = ('<p class="preview" role="status">Draft preview — not indexed or approved for release</p>'
                      if preview else "")
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="{robots}">
<meta name="referrer" content="strict-origin-when-cross-origin">
{verification}<title>{text(page["title"])}</title>
<meta name="description" content="{text(page["description"])}">
<link rel="canonical" href="{text(url)}">
<meta property="og:type" content="website">
<meta property="og:title" content="{text(page["title"])}">
<meta property="og:description" content="{text(page["description"])}">
<meta property="og:url" content="{text(url)}">
<meta name="twitter:card" content="summary">
<link rel="stylesheet" href="/assets/site.css">
<script type="application/ld+json">{json_ld(structured)}</script>
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header class="site-header"><div class="wrap">
<a class="wordmark" href="/">LearningApp</a>
<nav aria-label="Main navigation">{nav}</nav>
<a class="app-link" href="{text(app_link)}">Open LearningApp</a>
</div></header>
<main id="main" class="wrap">
{preview_banner}
<p class="eyebrow">Independent learning guidance</p>
<h1>{text(page["heading"])}</h1>
<p class="lead">{text(page["summary"])}</p>
{sections}
{reviewed}
<p class="cta"><a href="{text(cta_link)}">{text(cta["label"])}</a></p>{paid}
</main>
<footer><div class="wrap">{more_nav}<p>LearningApp provides learning tools, not official exam or licensing decisions. Verify requirements with the relevant issuer.</p>
<p>CLEP is a trademark registered by College Board, which is not affiliated with, and does not endorse, LearningApp.</p>
<p>{text(footer_note)}</p></div></footer>
</body>
</html>
"""


def build(manifest: Path, output: Path, origin: str, app_origin: str, preview: bool = False,
          site_verification: str | None = None, enabled: frozenset[str] = frozenset(),
          commercial_manifest: Path = COMMERCIAL, today: date | None = None,
          notes: list[str] | None = None) -> int:
    if site_verification is not None and not SITE_VERIFICATION_PATTERN.fullmatch(site_verification):
        raise ValueError("Invalid search-engine verification token")
    origin = canonical_origin(origin)
    app_origin = canonical_origin(app_origin)
    pages = load_manifest(manifest)
    selected = pages if preview else [p for p in pages if p["status"] == "published"]
    if not preview and (not selected or not any(p["slug"] == "" for p in selected)):
        raise ValueError("No owner-approved published homepage; refusing public build")
    if preview and not any(p["slug"] == "" for p in selected):
        raise ValueError("Preview requires a homepage")
    # Checked before anything is written, like every other manifest rule.
    placements = commercial.load_placements(
        commercial_manifest, selected, set(enabled), today or date.today())
    if notes is not None:
        notes.extend(placements.notes)
    if output.exists() and any(output.iterdir()):
        raise ValueError("Output directory must be empty (no destructive cleanup)")
    output.mkdir(parents=True, exist_ok=True)
    (output / "assets").mkdir(exist_ok=True)
    (output / "assets" / "site.css").write_text(CSS.read_text(encoding="utf-8"), encoding="utf-8")
    for name, content in placements.assets.items():
        (output / "assets" / name).write_text(content, encoding="utf-8")
    for page in selected:
        slug = page["slug"]
        target = output / slug / "index.html" if slug else output / "index.html"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(
            render_page(page, selected, origin, app_origin, preview, site_verification, placements),
            encoding="utf-8")
    sitemap_lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    ]
    if not preview:
        for page in selected:
            sitemap_lines.append("  <url><loc>" + xml_escape(origin + path_for(page["slug"])) + "</loc></url>")
    sitemap_lines.append("</urlset>")
    (output / "sitemap.xml").write_text("\n".join(sitemap_lines) + "\n", encoding="utf-8")
    robots = ("User-agent: *\nDisallow: /\n" if preview
              else "User-agent: *\nAllow: /\nSitemap: " + origin + "/sitemap.xml\n")
    (output / "robots.txt").write_text(robots, encoding="utf-8")
    (output / "404.html").write_text("""<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="robots" content="noindex,nofollow">
<title>Page not found | LearningApp</title><meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="stylesheet" href="/assets/site.css"></head><body><main class="wrap">
<h1>Page not found</h1><p>This guide may have moved or is not published.</p>
<a href="/">Go to LearningApp guides</a></main></body></html>""", encoding="utf-8")
    return len(selected)


def build_emergency(output: Path, origin: str) -> None:
    """Create a draft-free emergency stand-down artifact for manual host swap.

    This is NOT an instant 503 or a remotely enforced feature flag. The
    hosting provider must replace the live deployment atomically, invalidate
    caches, and return appropriate status codes after a separately approved
    operations runbook and live emergency drill.
    """
    canonical_origin(origin)
    if output.exists() and any(output.iterdir()):
        raise ValueError("Output directory must be empty (no destructive cleanup)")
    output.mkdir(parents=True, exist_ok=True)
    page = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="robots" content="noindex,nofollow">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Temporarily unavailable | LearningApp</title></head>
<body><main><h1>Public guides temporarily unavailable</h1>
<p>The LearningApp public information site is temporarily unavailable.</p>
<p>No private learning data is stored on this static site.</p>
</main></body></html>"""
    (output / "index.html").write_text(page, encoding="utf-8")
    (output / "404.html").write_text(page, encoding="utf-8")
    (output / "robots.txt").write_text("User-agent: *\nDisallow: /\n", encoding="utf-8")
    (output / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"></urlset>\n',
        encoding="utf-8",
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--origin", required=True, help="Approved HTTPS canonical public-site root")
    parser.add_argument("--app-origin", required=True,
                        help="Host that serves the LearningApp web app, no path")
    parser.add_argument("--site-verification",
                        help="Search Console HTML-tag token; added to the published homepage only")
    parser.add_argument("--manifest", type=Path, default=MANIFEST)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--enable", action="append", default=[], choices=commercial.FEATURES,
                        help="Turn on one paid-placement feature for this build (repeatable); "
                             "all are off by default")
    parser.add_argument("--commercial", type=Path, default=COMMERCIAL,
                        help="Sponsor, paid-link and ad manifest")
    parser.add_argument("--today", type=date.fromisoformat,
                        help="Date used for sponsor start and end dates (default: today)")
    parser.add_argument("--preview", action="store_true",
                        help="Render unapproved drafts with universal noindex and robots disallow")
    parser.add_argument("--emergency-off", action="store_true",
                        help="Build an empty, noindex emergency stand-down artifact; deploy manually")
    args = parser.parse_args()
    if args.emergency_off:
        if args.preview:
            parser.error("--preview and --emergency-off cannot be combined")
        build_emergency(args.out, args.origin)
        print("Generated a content-free emergency artifact; not deployed.")
        return 0
    notes: list[str] = []
    result = build(args.manifest, args.out, args.origin, args.app_origin, args.preview,
                   args.site_verification, frozenset(args.enable), args.commercial,
                   args.today, notes)
    for note in notes:
        print("NOTE " + note)
    if args.enable:
        print("Paid placements enabled for this build: " + ", ".join(sorted(set(args.enable))))
    print(f"Generated {result} {'preview' if args.preview else 'published'} pages; no network requests.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
