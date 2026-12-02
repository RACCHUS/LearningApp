#!/usr/bin/env python3
"""Paid search campaign preparation, offline (marketing plan MKT-302).

This tool spends nothing and contacts nothing. It holds no advertiser
credentials and makes no network request. It does three things:

  check   validate the campaign plan against the rules below
  sheet   write a sheet the owner can copy into an ad account by hand
  report  summarise a spend file the owner exported or typed in

Rules it enforces on `public_site/content/paid_acquisition.json`:

* The approved total starts at 0. A budget above 0 needs the owner's dated
  approval in the file, and the planned total may never exceed it.
* Every campaign is written as paused. Switching one on is done by the owner
  in the ad account, never here.
* Landing pages must be published, owner-approved pages of the public site.
* Targeting is by search keyword only: no remarketing, no audience lists, no
  demographic targeting, and nothing aimed at children or school pupils.
* Ad text follows the public site's wording rules (no promise of passing, no
  claim of being official) and the search-ad length limits.

It cannot stop spending in an advertising account. A campaign switched on
there spends what that account allows. The independent controls are at the
provider: paused campaigns, a hard account and campaign budget, and a billing
review.

Standard library only. Never run against a real ad account or a real export.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import pathlib
import re
import sys
from dataclasses import dataclass, field
from typing import NoReturn

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAN = ROOT / "public_site" / "content" / "paid_acquisition.json"
PAGES = ROOT / "public_site" / "content" / "pages.json"

REGISTRY_KEY = "marketing.paid_acquisition"
NETWORKS = {"google_search"}
LANDING_PAGE_TYPES = {"home", "guide", "roadmap"}
REQUIRED_TARGETING = {
    "audience": "keywords_only",
    "remarketing": False,
    "demographics": "none",
    "exclude_under_18": True,
}
# Responsive search ad limits: 3 to 15 headlines of at most 30 characters,
# 2 to 4 descriptions of at most 90.
HEADLINE_MAX, HEADLINES = 30, (3, 15)
DESCRIPTION_MAX, DESCRIPTIONS = 90, (2, 4)
KEYWORDS = (1, 50)
KEYWORD_MAX = 80
MAX_DAYS = 90
SLUG = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
CURRENCY = re.compile(r"[a-z]{3}")
COUNTRY = re.compile(r"[A-Z]{2}")

BANNED_TEXT = (
    "guarantee",
    "guaranteed",
    "pass first time",
    "you will pass",
    "100%",
    "official clep",
    "official college board",
    "college board approved",
    "endorsed by",
    "accredited",
    "tax-deductible",
    "act now",
    "last chance",
    "limited time",
)
# Nothing aimed at children or school pupils.
MINOR_TERMS = (
    "kid",
    "child",
    "teen",
    "minor",
    "under 18",
    "elementary",
    "middle school",
    "high school",
    "grade school",
    "homeschool",
)

PREFIX = "Paid acquisition plan: "


def fail(message: str) -> NoReturn:
    raise ValueError(PREFIX + message)


@dataclass
class Campaign:
    id: str
    network: str
    landing_page: str
    keywords: list[str]
    negative_keywords: list[str]
    headlines: list[str]
    descriptions: list[str]
    locations: list[str]
    daily_budget_minor: int
    max_cpc_minor: int | None
    start_date: dt.date
    end_date: dt.date

    @property
    def days(self) -> int:
        return (self.end_date - self.start_date).days + 1

    @property
    def planned_total_minor(self) -> int:
        return self.daily_budget_minor * self.days


@dataclass
class Plan:
    currency: str
    approved_total_minor: int
    approval_ref: str | None
    approved_at: dt.date | None
    campaigns: list[Campaign] = field(default_factory=list)

    @property
    def planned_total_minor(self) -> int:
        return sum(c.planned_total_minor for c in self.campaigns)


def _date(value: object, what: str) -> dt.date:
    if not isinstance(value, str):
        fail(f"{what} must be a date written YYYY-MM-DD")
    try:
        return dt.date.fromisoformat(value)
    except ValueError:
        fail(f"{what} must be a date written YYYY-MM-DD")


def _money(value: object, what: str, minimum: int = 0) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        fail(f"{what} must be a whole number of the smallest currency unit, at least {minimum}")
    return value  # type: ignore[return-value]


def _texts(value: object, what: str, count: tuple[int, int], longest: int) -> list[str]:
    if not isinstance(value, list) or not count[0] <= len(value) <= count[1]:
        fail(f"{what} must be a list of {count[0]} to {count[1]} entries")
    out: list[str] = []
    for entry in value:  # type: ignore[union-attr]
        if not isinstance(entry, str) or not entry.strip() or entry != entry.strip():
            fail(f"{what} entries must be non-empty text without surrounding spaces")
        if len(entry) > longest:
            fail(f"{what} entry is {len(entry)} characters; the limit is {longest}: {entry!r}")
        out.append(entry)
    if len(set(t.lower() for t in out)) != len(out):
        fail(f"{what} has a repeated entry")
    return out


def _lint(campaign_id: str, texts: list[str]) -> None:
    for text in texts:
        lowered = text.lower()
        for phrase in BANNED_TEXT:
            if phrase in lowered:
                fail(f"campaign {campaign_id}: wording not allowed ({phrase!r}) in {text!r}")
        for term in MINOR_TERMS:
            if re.search(rf"\b{re.escape(term)}", lowered):
                fail(
                    f"campaign {campaign_id}: nothing may be aimed at children or "
                    f"school pupils ({term!r}) in {text!r}"
                )


def published_pages(pages_path: pathlib.Path) -> dict[str, str]:
    """Slug -> type for pages the owner has approved and published."""
    data = json.loads(pages_path.read_text(encoding="utf-8"))
    out: dict[str, str] = {}
    for page in data.get("pages", []):
        review = page.get("review") or {}
        if page.get("status") == "published" and review.get("owner_approved") is True:
            out[page.get("slug", "")] = page.get("type", "")
    return out


def load_plan(
    path: pathlib.Path = PLAN,
    pages_path: pathlib.Path = PAGES,
    today: dt.date | None = None,
) -> Plan:
    today = today or dt.date.today()
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot read {path.name}: {error}")
    if not isinstance(data, dict) or data.get("schema_version") != 1:
        fail("schema_version must be 1")

    budget = data.get("approved_budget")
    if not isinstance(budget, dict):
        fail("approved_budget is required")
    currency = budget.get("currency")
    if not isinstance(currency, str) or not CURRENCY.fullmatch(currency):
        fail("approved_budget.currency must be a three-letter code in lower case")
    approved_total = _money(budget.get("max_total_minor"), "approved_budget.max_total_minor")
    approved_at: dt.date | None = None
    approval_ref = budget.get("approval_ref")
    if approved_total > 0:
        if budget.get("approved_by_owner") is not True:
            fail("a budget above 0 needs approved_by_owner: true, set by the owner")
        approved_at = _date(budget.get("approved_at"), "approved_budget.approved_at")
        if approved_at > today:
            fail("approved_budget.approved_at is in the future")
        if not isinstance(approval_ref, str) or len(approval_ref.strip()) < 8:
            fail("a budget above 0 needs approval_ref: where the owner's approval is recorded")
    elif budget.get("approved_by_owner") not in (False, None):
        fail("approved_by_owner must be false while the approved total is 0")

    campaigns_raw = data.get("campaigns")
    if not isinstance(campaigns_raw, list):
        fail("campaigns must be a list")
    pages = published_pages(pages_path)
    plan = Plan(currency, approved_total, approval_ref if approved_total else None, approved_at)
    seen: set[str] = set()
    for raw in campaigns_raw:  # type: ignore[union-attr]
        if not isinstance(raw, dict):
            fail("each campaign must be an object")
        cid = raw.get("id")
        if not isinstance(cid, str) or not SLUG.fullmatch(cid):
            fail("campaign id must be lower-case words joined by hyphens")
        if cid in seen:
            fail(f"campaign {cid}: the id is used twice")
        seen.add(cid)
        if raw.get("network") not in NETWORKS:
            fail(f"campaign {cid}: network must be one of {sorted(NETWORKS)}")
        if raw.get("status") != "paused":
            fail(
                f"campaign {cid}: status must be 'paused'. Campaigns are prepared here "
                "and switched on by the owner in the ad account"
            )
        landing = raw.get("landing_page")
        if not isinstance(landing, str) or landing not in pages:
            fail(f"campaign {cid}: landing_page must be a published, owner-approved page")
        if pages[landing] not in LANDING_PAGE_TYPES:
            fail(f"campaign {cid}: a {pages[landing]} page cannot be a landing page")
        targeting = raw.get("targeting")
        if not isinstance(targeting, dict) or targeting != {
            **REQUIRED_TARGETING,
            "locations": targeting.get("locations"),
        }:
            fail(
                f"campaign {cid}: targeting must be exactly keywords only, no remarketing, "
                "no demographics, under-18s excluded, plus a list of locations"
            )
        locations = targeting["locations"]
        if (
            not isinstance(locations, list)
            or not locations
            or any(not isinstance(c, str) or not COUNTRY.fullmatch(c) for c in locations)
        ):
            fail(f"campaign {cid}: targeting.locations must list two-letter country codes")
        keywords = _texts(raw.get("keywords"), f"campaign {cid}: keywords", KEYWORDS, KEYWORD_MAX)
        negatives = raw.get("negative_keywords", [])
        if negatives:
            negatives = _texts(negatives, f"campaign {cid}: negative_keywords", (1, 200), KEYWORD_MAX)
        headlines = _texts(raw.get("headlines"), f"campaign {cid}: headlines", HEADLINES, HEADLINE_MAX)
        descriptions = _texts(
            raw.get("descriptions"), f"campaign {cid}: descriptions", DESCRIPTIONS, DESCRIPTION_MAX
        )
        _lint(cid, keywords + headlines + descriptions)
        daily = _money(raw.get("daily_budget_minor"), f"campaign {cid}: daily_budget_minor")
        max_cpc = raw.get("max_cpc_minor")
        if daily > 0:
            max_cpc = _money(max_cpc, f"campaign {cid}: max_cpc_minor", minimum=1)
            if max_cpc > daily:
                fail(f"campaign {cid}: max_cpc_minor is larger than the daily budget")
        elif max_cpc is not None:
            max_cpc = _money(max_cpc, f"campaign {cid}: max_cpc_minor", minimum=1)
        start = _date(raw.get("start_date"), f"campaign {cid}: start_date")
        end = _date(raw.get("end_date"), f"campaign {cid}: end_date")
        if end < start:
            fail(f"campaign {cid}: end_date is before start_date")
        if (end - start).days + 1 > MAX_DAYS:
            fail(f"campaign {cid}: runs longer than {MAX_DAYS} days; plan a shorter run and review")
        plan.campaigns.append(
            Campaign(cid, raw["network"], landing, keywords, list(negatives), headlines,
                     descriptions, list(locations), daily, max_cpc, start, end)
        )

    if plan.planned_total_minor > plan.approved_total_minor:
        fail(
            f"the planned total ({plan.planned_total_minor}) exceeds the approved total "
            f"({plan.approved_total_minor}). Nothing may be planned beyond what the owner approved"
        )
    return plan


def amount(minor: int, currency: str) -> str:
    return f"{currency.upper()} {minor // 100}.{minor % 100:02d}"


def render_sheet(plan: Plan, origin: str) -> str:
    origin = origin.rstrip("/")
    lines = [
        "# Paid search preparation sheet",
        "",
        "Copy these settings into the ad account by hand. This sheet spends nothing.",
        "",
        "Before switching any campaign on, in the ad account:",
        "",
        "1. Create every campaign paused.",
        f"2. Set an account spending limit of {amount(plan.approved_total_minor, plan.currency)}"
        " and the daily budget below on each campaign.",
        "3. Check the billing page: payment method, threshold and any promotional credit.",
        "4. Search network only. Turn off display, partner sites, audience lists and"
        " remarketing. Exclude under-18s where the network offers it.",
        f"5. Switch `{REGISTRY_KEY}` on in LearningApp's feature registry, with a reason, to"
        " keep one record. That switch does not control the ad account.",
        "",
        f"Approved total: {amount(plan.approved_total_minor, plan.currency)}"
        + (f" (approved {plan.approved_at.isoformat()}; {plan.approval_ref})" if plan.approved_at else ""),
        f"Planned total: {amount(plan.planned_total_minor, plan.currency)}",
        "",
    ]
    if not plan.campaigns:
        lines += ["No campaigns are planned.", ""]
    for c in plan.campaigns:
        final_url = f"{origin}/{c.landing_page}/" if c.landing_page else f"{origin}/"
        lines += [
            f"## {c.id}",
            "",
            f"- Network: {c.network}; status when created: paused",
            f"- Final URL: {final_url}",
            f"- Locations: {', '.join(c.locations)}",
            f"- Dates: {c.start_date.isoformat()} to {c.end_date.isoformat()} ({c.days} days)",
            f"- Daily budget: {amount(c.daily_budget_minor, plan.currency)};"
            f" planned total {amount(c.planned_total_minor, plan.currency)}",
            "- Maximum cost per click: "
            + (amount(c.max_cpc_minor, plan.currency) if c.max_cpc_minor else "not set"),
            "- Keywords: " + "; ".join(c.keywords),
            "- Negative keywords: " + ("; ".join(c.negative_keywords) or "none"),
            "- Headlines:",
            *[f"  - {h}" for h in c.headlines],
            "- Descriptions:",
            *[f"  - {d}" for d in c.descriptions],
            "",
        ]
    lines += [
        "CLEP is a trademark of College Board. Ad networks may restrict trademarks in ad",
        "text; LearningApp is not affiliated with College Board and no ad may suggest it is.",
        "",
    ]
    return "\n".join(lines)


SPEND_COLUMNS = ("date", "campaign_id", "cost_minor", "clicks", "impressions")


def summarise_spend(plan: Plan, spend_path: pathlib.Path) -> tuple[list[str], bool]:
    """Returns report lines and whether spend is within the approved total."""
    totals: dict[str, dict[str, int]] = {}
    with spend_path.open(encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        if tuple(reader.fieldnames or ()) != SPEND_COLUMNS:
            fail(f"the spend file must have exactly these columns: {', '.join(SPEND_COLUMNS)}")
        for number, row in enumerate(reader, start=2):
            try:
                dt.date.fromisoformat(row["date"])
                cost, clicks, shown = (int(row[k]) for k in ("cost_minor", "clicks", "impressions"))
            except (TypeError, ValueError):
                fail(f"spend file line {number}: dates are YYYY-MM-DD and numbers are whole")
            if min(cost, clicks, shown) < 0:
                fail(f"spend file line {number}: numbers cannot be negative")
            bucket = totals.setdefault(row["campaign_id"], {"cost": 0, "clicks": 0, "shown": 0})
            bucket["cost"] += cost
            bucket["clicks"] += clicks
            bucket["shown"] += shown

    planned = {c.id: c.planned_total_minor for c in plan.campaigns}
    lines: list[str] = []
    for cid in sorted(totals):
        t = totals[cid]
        per_click = amount(round(t["cost"] / t["clicks"]), plan.currency) if t["clicks"] else "no clicks"
        note = ""
        if cid not in planned:
            note = "  NOT IN THE PLAN"
        elif t["cost"] > planned[cid]:
            note = f"  OVER its planned {amount(planned[cid], plan.currency)}"
        lines.append(
            f"{cid}: spent {amount(t['cost'], plan.currency)}, {t['clicks']} clicks, "
            f"{t['shown']} impressions, cost per click {per_click}{note}"
        )
    spent = sum(t["cost"] for t in totals.values())
    within = spent <= plan.approved_total_minor
    lines.append(
        f"Total spent {amount(spent, plan.currency)} of approved "
        f"{amount(plan.approved_total_minor, plan.currency)}: "
        + ("within the approved total" if within else "OVER THE APPROVED TOTAL")
    )
    lines.append("Clicks are not learners. This file says nothing about who studied or passed.")
    return lines, within


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("command", nargs="?", default="check", choices=("check", "sheet", "report"))
    parser.add_argument("--plan", type=pathlib.Path, default=PLAN)
    parser.add_argument("--pages", type=pathlib.Path, default=PAGES)
    parser.add_argument("--origin", default="https://learningapp-guides.web.app")
    parser.add_argument("--out", type=pathlib.Path, help="sheet: file to write")
    parser.add_argument("--spend", type=pathlib.Path, help="report: the spend file (CSV)")
    parser.add_argument("--today", type=dt.date.fromisoformat, default=None)
    args = parser.parse_args(argv)
    try:
        plan = load_plan(args.plan, args.pages, args.today)
        if args.command == "sheet":
            if not args.out:
                fail("sheet needs --out")
            args.out.parent.mkdir(parents=True, exist_ok=True)
            args.out.write_text(render_sheet(plan, args.origin), encoding="utf-8", newline="\n")
            print(f"Wrote {args.out}. Nothing was sent anywhere.")
            return 0
        if args.command == "report":
            if not args.spend:
                fail("report needs --spend")
            lines, within = summarise_spend(plan, args.spend)
            print("\n".join(lines))
            return 0 if within else 1
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    print(
        f"Paid acquisition plan OK: {len(plan.campaigns)} campaign(s), planned "
        f"{amount(plan.planned_total_minor, plan.currency)}, approved "
        f"{amount(plan.approved_total_minor, plan.currency)}. Nothing is switched on here."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
