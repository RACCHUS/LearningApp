"""Sponsor cards, paid links and one ad slot for the public site, built dark.

Marketing plan MKT-201 (sponsor cards), MKT-202 (affiliate links) and MKT-301
(display ads). Nothing here appears on a page unless ALL of these hold:

1. the builder was run with ``--enable`` naming the feature;
2. the entry in ``public_site/content/commercial.json`` carries the owner's
   dated approval;
3. the page it names is published and marked ``commercial_eligible``;
4. no published page still tells readers there is no advertising.

With no feature enabled the builder's output is byte-for-byte what it was
before this module existed (a test checks this). Standard library only; no
network.
"""
from __future__ import annotations

import html
import json
import re
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from urllib.parse import urlsplit

FEATURES = ("sponsor_cards", "affiliate_links", "display_ads")
# Matching feature keys in the app's registry (all OFF). The static site
# cannot read the registry, so the release steps require the key to be turned
# on, with a reason, before the matching --enable flag is used.
REGISTRY_KEYS = {
    "sponsor_cards": "marketing.sponsor_cards",
    "affiliate_links": "marketing.affiliate_links",
    "display_ads": "marketing.display_ads",
}
ELIGIBLE_PAGE_TYPES = {"home", "guide", "roadmap"}
SPONSOR_CATEGORIES = {
    "exam_prep", "school_or_program", "books", "tutoring", "study_tools", "employer_pathway",
}
# Wording no paid placement may use, on top of the editorial list.
BANNED_COMMERCIAL_PHRASES = (
    "guarantee", "risk-free", "risk free", "job placement", "official", "endorsed",
    "act now", "limited time", "accredited", "tax-deductible", "100% pass",
)
# A page that says one of these cannot share a site with the feature.
NO_ADS_CLAIMS = ("no ads", "no advertising", "no paid placement", "no sponsors")
NO_AFFILIATE_CLAIMS = ("not affiliate links", "no paid placement", "no sponsors, paid links")
AFFILIATE_DISCLOSURE = (
    "If you buy through a link in this section, LearningApp may earn a commission at no "
    "additional cost to you. These links were not used to choose the sources above."
)
ADSENSE_LOADER = "https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js"
AD_SLOT_SCRIPT = "(window.adsbygoogle = window.adsbygoogle || []).push({});\n"
ADS_FOOTER = ("Pages marked Advertisement load an advertising script from Google. "
              "No other page loads advertising or tracking scripts.")
ID_PATTERN = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
QUERY_PATTERN = re.compile(r"[A-Za-z0-9=&%+._~-]*")


def _text(value: str) -> str:
    return html.escape(value, quote=True)


def _fail(message: str) -> None:
    raise ValueError("Commercial manifest: " + message)


def _plain(entry: dict, key: str, limit: int) -> str:
    value = entry.get(key)
    if not isinstance(value, str) or not value.strip() or len(value) > limit:
        _fail(f"'{key}' must be text of at most {limit} characters")
    lowered = value.lower()
    for phrase in BANNED_COMMERCIAL_PHRASES:
        if phrase in lowered:
            _fail(f"banned wording '{phrase}' in '{key}'")
    return value


def _link(value: object, allow_query: bool) -> str:
    if not isinstance(value, str) or any(ch.isspace() or ord(ch) < 32 for ch in value):
        _fail("link must be an https address")
    parsed = urlsplit(value)
    if (parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password
            or parsed.fragment or parsed.port not in (None, 443)
            or not re.fullmatch(r"[a-zA-Z0-9.-]+", parsed.hostname)
            or (parsed.query and not allow_query)
            or not QUERY_PATTERN.fullmatch(parsed.query)
            or not re.fullmatch(r"[A-Za-z0-9/._~%-]*", parsed.path)):
        _fail("link must be an https address without credentials"
              + ("" if allow_query else " or query string"))
    return value


def _day(entry: dict, key: str) -> date:
    try:
        return date.fromisoformat(entry[key])
    except (KeyError, TypeError, ValueError):
        _fail(f"'{key}' must be a date such as 2027-01-31")
        raise  # unreachable; keeps type checkers content


def _approved(entry: dict, reference_key: str) -> None:
    review = entry.get("review")
    if not isinstance(review, dict) or review.get("owner_approved") is not True:
        _fail("entry has no owner approval")
    _day(review, "approved_at")
    reference = review.get(reference_key)
    if not isinstance(reference, str) or not reference.strip():
        _fail(f"approval must name '{reference_key}'")


def _entry_id(entry: object, seen: set[str]) -> str:
    if not isinstance(entry, dict):
        _fail("each entry must be an object")
    identifier = entry.get("id")
    if not isinstance(identifier, str) or not ID_PATTERN.fullmatch(identifier) or identifier in seen:
        _fail("each entry needs a unique lowercase id")
    seen.add(identifier)
    return identifier


def _window(entry: dict) -> tuple[date, date]:
    start, end = _day(entry, "starts_on"), _day(entry, "ends_on")
    if end < start:
        _fail("'ends_on' is before 'starts_on'")
    return start, end


@dataclass
class Placements:
    """What the builder adds to each page. Empty unless a feature is enabled."""

    blocks: dict[str, list[str]] = field(default_factory=dict)
    ad_pages: set[str] = field(default_factory=set)
    notes: list[str] = field(default_factory=list)

    def html_for(self, slug: str) -> str:
        return "".join("\n" + block for block in self.blocks.get(slug, []))

    @property
    def footer(self) -> str | None:
        return ADS_FOOTER if self.ad_pages else None

    @property
    def assets(self) -> dict[str, str]:
        return {"ad-slot.js": AD_SLOT_SCRIPT} if self.ad_pages else {}


def _page_text(page: dict) -> str:
    parts = [page["title"], page["description"], page["heading"], page["summary"]]
    for section in page["sections"]:
        parts.append(section["heading"])
        parts.extend(section.get("paragraphs", []))
        parts.extend(section.get("items", []))
    return "\n".join(parts).lower()


def _eligible(slug: object, pages: dict[str, dict]) -> dict:
    page = pages.get(slug) if isinstance(slug, str) else None
    if page is None:
        _fail(f"page '{slug}' is not in this build")
    if page.get("commercial_eligible") is not True or page["type"] not in ELIGIBLE_PAGE_TYPES:
        _fail(f"page '{slug}' is not marked eligible for paid placements")
    return page


def _refuse_contradiction(pages: dict[str, dict], claims: tuple[str, ...], feature: str) -> None:
    for slug, page in pages.items():
        lowered = _page_text(page)
        for claim in claims:
            if claim in lowered:
                _fail(f"page '{slug or 'home'}' says '{claim}'; change the page text "
                      f"(with the owner's approval) before enabling {feature}")


def _sponsor_block(card: dict) -> str:
    return (
        '<aside class="sponsor" aria-label="Sponsored">'
        '<p class="paid-label">Sponsored by ' + _text(card["sponsor"]) + "</p>"
        '<p class="sponsor-headline">' + _text(card["headline"]) + "</p>"
        "<p>" + _text(card["text"]) + "</p>"
        '<p><a rel="sponsored noopener noreferrer" href="' + _text(card["url"]) + '">'
        + _text(card["link_label"]) + "</a></p></aside>"
    )


def _affiliate_block(links: list[dict]) -> str:
    return (
        '<section class="paid-links"><h2>Paid links</h2>'
        '<p class="paid-label">' + _text(AFFILIATE_DISCLOSURE) + "</p><ul>"
        + "".join(
            '<li><a rel="sponsored nofollow noopener noreferrer" href="' + _text(link["url"]) + '">'
            + _text(link["label"]) + "</a> (" + _text(link["merchant"]) + ")</li>"
            for link in links
        )
        + "</ul></section>"
    )


def _ad_block(client_id: str, slot_id: str) -> str:
    return (
        '<aside class="ad-slot" aria-label="Advertisement"><p class="paid-label">Advertisement</p>'
        '<ins class="adsbygoogle" data-ad-client="' + _text(client_id) + '" data-ad-slot="'
        + _text(slot_id) + '" data-ad-format="auto" data-full-width-responsive="true"></ins></aside>\n'
        '<script async src="' + ADSENSE_LOADER + "?client=" + _text(client_id)
        + '" crossorigin="anonymous"></script>\n<script src="/assets/ad-slot.js"></script>'
    )


def load_placements(path: Path, selected_pages: list[dict], enabled: set[str], today: date) -> Placements:
    """Validate the manifest (always) and return what the enabled features add."""
    unknown = enabled - set(FEATURES)
    if unknown:
        _fail("unknown feature " + ", ".join(sorted(unknown)))
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, dict) or payload.get("schema_version") != 1:
        _fail("unsupported version")
    sponsors = payload.get("sponsor_cards", [])
    affiliates = payload.get("affiliate_links", [])
    ads = payload.get("display_ads", {})
    if not isinstance(sponsors, list) or not isinstance(affiliates, list) or not isinstance(ads, dict):
        _fail("sponsor_cards and affiliate_links are lists; display_ads is an object")

    pages = {page["slug"]: page for page in selected_pages}
    placements = Placements()
    seen: set[str] = set()

    # Shape is checked for every entry even when its feature is off, so a
    # broken manifest is caught long before anyone enables it.
    for card in sponsors:
        identifier = _entry_id(card, seen)
        for key, limit in (("sponsor", 60), ("headline", 80), ("text", 240), ("link_label", 60)):
            _plain(card, key, limit)
        _link(card.get("url"), allow_query=False)
        if card.get("category") not in SPONSOR_CATEGORIES:
            _fail(f"sponsor '{identifier}' has no allowed category")
        if card.get("audience") != "adult":
            _fail(f"sponsor '{identifier}' must be for an adult audience")
        if not isinstance(card.get("pages"), list) or not card["pages"]:
            _fail(f"sponsor '{identifier}' names no page")
        _window(card)
    for link in affiliates:
        identifier = _entry_id(link, seen)
        for key, limit in (("label", 80), ("merchant", 60)):
            _plain(link, key, limit)
        _link(link.get("url"), allow_query=True)
        if not isinstance(link.get("page"), str):
            _fail(f"paid link '{identifier}' names no page")

    if "sponsor_cards" in enabled and sponsors:
        _refuse_contradiction(pages, NO_ADS_CLAIMS, "sponsor cards")
        taken: dict[str, str] = {}
        for card in sponsors:
            _approved(card, "contract_ref")
            start, end = _window(card)
            if today < start:
                placements.notes.append(f"Sponsor '{card['id']}' starts on {start}; not shown yet.")
                continue
            if today > end:
                placements.notes.append(f"Sponsor '{card['id']}' ended on {end}; not shown.")
                continue
            placements.notes.append(
                f"Sponsor '{card['id']}' is shown until {end}. A static site cannot expire it: "
                f"rebuild and release after that date.")
            for slug in card["pages"]:
                _eligible(slug, pages)
                if slug in taken:
                    _fail(f"page '{slug}' would carry two sponsors ('{taken[slug]}' and '{card['id']}')")
                taken[slug] = card["id"]
                placements.blocks.setdefault(slug, []).append(_sponsor_block(card))

    if "affiliate_links" in enabled and affiliates:
        _refuse_contradiction(pages, NO_AFFILIATE_CLAIMS, "paid links")
        by_page: dict[str, list[dict]] = {}
        for link in affiliates:
            _approved(link, "program_ref")
            page = _eligible(link["page"], pages)
            sources = page.get("review", {}).get("sources", [])
            urls = [s.get("url") if isinstance(s, dict) else s for s in sources]
            if not any(isinstance(u, str) and u.startswith("https://") for u in urls):
                _fail(f"page '{link['page']}' has no free or official source to sit beside a paid link")
            by_page.setdefault(link["page"], []).append(link)
        for slug, links in by_page.items():
            # Paid links come before any sponsor card and after everything editorial.
            placements.blocks.setdefault(slug, []).insert(0, _affiliate_block(links))

    if "display_ads" in enabled and ads.get("pages"):
        _refuse_contradiction(pages, NO_ADS_CLAIMS, "display ads")
        _approved(ads, "consent_ref")
        client_id, slot_id = ads.get("client_id"), ads.get("slot_id")
        if ads.get("provider") != "adsense" or not isinstance(client_id, str) \
                or not re.fullmatch(r"ca-pub-[0-9]{16}", client_id) \
                or not isinstance(slot_id, str) or not re.fullmatch(r"[0-9]{4,20}", slot_id):
            _fail("display ads need provider 'adsense', a ca-pub client id and a numeric slot id")
        if not isinstance(ads["pages"], list):
            _fail("display_ads.pages must be a list")
        for slug in ads["pages"]:
            _eligible(slug, pages)
            if any('class="sponsor"' in block for block in placements.blocks.get(slug, [])):
                _fail(f"page '{slug}' would carry both a sponsor and an ad")
            if slug in placements.ad_pages:
                _fail(f"page '{slug}' is listed twice for ads")
            placements.ad_pages.add(slug)
            placements.blocks.setdefault(slug, []).append(_ad_block(client_id, slot_id))

    return placements
