"""Paid search preparation tool (MKT-302): offline, zero budget by default."""
from __future__ import annotations

import contextlib
import copy
import datetime as dt
import io
import json
import pathlib
import re
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))

import paid_acquisition_plan as pa  # noqa: E402

TODAY = dt.date(2026, 12, 2)

PAGES = {
    "pages": [
        {"slug": "", "type": "home", "status": "published", "review": {"owner_approved": True}},
        {"slug": "algebra-roadmap", "type": "roadmap", "status": "published",
         "review": {"owner_approved": True}},
        {"slug": "about", "type": "about", "status": "published", "review": {"owner_approved": True}},
        {"slug": "draft-guide", "type": "guide", "status": "draft", "review": {"owner_approved": False}},
        {"slug": "unapproved", "type": "guide", "status": "published",
         "review": {"owner_approved": False}},
    ]
}


def campaign(**changes) -> dict:
    base = {
        "id": "algebra-search",
        "network": "google_search",
        "status": "paused",
        "landing_page": "algebra-roadmap",
        "targeting": {
            "audience": "keywords_only",
            "remarketing": False,
            "demographics": "none",
            "exclude_under_18": True,
            "locations": ["US"],
        },
        "keywords": ["clep college algebra study guide", "clep algebra practice"],
        "negative_keywords": ["answers", "cheat"],
        "headlines": ["Free CLEP Algebra Roadmap", "See the Exam Outline", "Study From Official Sources"],
        "descriptions": [
            "The exam format and outline from College Board's page, with free material.",
            "Not affiliated with College Board. Every fact links to its source.",
        ],
        "daily_budget_minor": 500,
        "max_cpc_minor": 150,
        "start_date": "2027-01-04",
        "end_date": "2027-01-10",
    }
    base.update(changes)
    return base


def plan(*campaigns: dict, total: int = 3500, approved: bool = True) -> dict:
    return {
        "schema_version": 1,
        "approved_budget": {
            "currency": "usd",
            "max_total_minor": total,
            "approved_by_owner": approved if total else False,
            "approved_at": "2026-12-01" if total else None,
            "approval_ref": "owner in chat, 1 December 2026" if total else None,
        },
        "campaigns": list(campaigns),
    }


class PaidAcquisitionPlanTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = pathlib.Path(self.tmp.name)
        self.pages = self.dir / "pages.json"
        self.pages.write_text(json.dumps(PAGES), encoding="utf-8")

    def load(self, data: dict) -> pa.Plan:
        path = self.dir / "plan.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return pa.load_plan(path, self.pages, TODAY)

    def refuses(self, data: dict, pattern: str) -> None:
        with self.assertRaisesRegex(ValueError, "Paid acquisition plan: .*" + pattern):
            self.load(data)

    # ---- what ships ---------------------------------------------------------

    def test_shipped_plan_is_empty_with_a_zero_budget_and_no_approval(self) -> None:
        shipped = json.loads(pa.PLAN.read_text(encoding="utf-8"))
        self.assertEqual(shipped["campaigns"], [])
        self.assertEqual(shipped["approved_budget"]["max_total_minor"], 0)
        self.assertFalse(shipped["approved_budget"]["approved_by_owner"])
        loaded = pa.load_plan(today=TODAY)
        self.assertEqual((loaded.planned_total_minor, loaded.approved_total_minor), (0, 0))

    def test_the_tool_cannot_reach_a_network_or_hold_credentials(self) -> None:
        source = pathlib.Path(pa.__file__).read_text(encoding="utf-8")
        imports = set(re.findall(r"^(?:import|from) ([a-z_.]+)", source, flags=re.M))
        self.assertEqual(
            imports,
            {"__future__", "argparse", "csv", "datetime", "json", "pathlib", "re", "sys",
             "dataclasses", "typing"},
        )
        for word in ("api_key", "developer_token", "client_secret", "refresh_token", "os.environ"):
            self.assertNotIn(word, source)

    def test_the_switch_it_names_exists_in_the_registry(self) -> None:
        keys = (ROOT / "lib/models/governance/site_feature_keys.dart").read_text(encoding="utf-8")
        self.assertIn(f"'{pa.REGISTRY_KEY}'", keys)

    # ---- budget -------------------------------------------------------------

    def test_any_spend_is_refused_while_the_approved_total_is_zero(self) -> None:
        self.refuses(plan(campaign(), total=0), r"planned total \(3500\) exceeds the approved total \(0\)")

    def test_a_zero_budget_draft_campaign_is_allowed_with_no_approval(self) -> None:
        loaded = self.load(plan(campaign(daily_budget_minor=0, max_cpc_minor=None), total=0))
        self.assertEqual(loaded.planned_total_minor, 0)

    def test_a_budget_needs_the_owners_dated_approval(self) -> None:
        data = plan(campaign())
        data["approved_budget"]["approved_by_owner"] = False
        self.refuses(data, "needs approved_by_owner")
        data = plan(campaign())
        data["approved_budget"]["approved_at"] = None
        self.refuses(data, "approved_at must be a date")
        data = plan(campaign())
        data["approved_budget"]["approved_at"] = "2027-01-01"
        self.refuses(data, "in the future")
        data = plan(campaign())
        data["approved_budget"]["approval_ref"] = "ok"
        self.refuses(data, "approval_ref")

    def test_approval_cannot_be_claimed_at_zero(self) -> None:
        data = plan(total=0)
        data["approved_budget"]["approved_by_owner"] = True
        self.refuses(data, "must be false while the approved total is 0")

    def test_planned_total_counts_every_day_and_may_not_exceed_approval(self) -> None:
        loaded = self.load(plan(campaign()))  # 7 days x 500
        self.assertEqual(loaded.campaigns[0].days, 7)
        self.assertEqual(loaded.planned_total_minor, 3500)
        self.refuses(plan(campaign(), total=3499), "exceeds the approved total")
        two = plan(campaign(), campaign(id="second-search"), total=6999)
        self.refuses(two, r"planned total \(7000\)")

    def test_amounts_must_be_whole_and_not_negative(self) -> None:
        self.refuses(plan(campaign(daily_budget_minor=-1)), "daily_budget_minor")
        self.refuses(plan(campaign(daily_budget_minor=5.5)), "daily_budget_minor")
        self.refuses(plan(campaign(daily_budget_minor=True)), "daily_budget_minor")
        self.refuses(plan(campaign(max_cpc_minor=None)), "max_cpc_minor")
        self.refuses(plan(campaign(max_cpc_minor=501)), "larger than the daily budget")

    # ---- campaigns ----------------------------------------------------------

    def test_campaigns_are_always_written_paused(self) -> None:
        for status in ("active", "enabled", "", None):
            self.refuses(plan(campaign(status=status)), "status must be 'paused'")

    def test_landing_page_must_be_published_approved_and_a_content_page(self) -> None:
        for slug in ("draft-guide", "unapproved", "missing", None):
            self.refuses(plan(campaign(landing_page=slug)), "published, owner-approved page")
        self.refuses(plan(campaign(landing_page="about")), "cannot be a landing page")
        self.assertEqual(self.load(plan(campaign(landing_page=""))).campaigns[0].landing_page, "")

    def test_only_keyword_targeting_is_allowed(self) -> None:
        good = campaign()["targeting"]
        for change in (
            {"audience": "in_market"},
            {"remarketing": True},
            {"demographics": "age_18_24"},
            {"exclude_under_18": False},
            {"interests": ["students"]},
        ):
            self.refuses(plan(campaign(targeting={**good, **change})), "targeting must be exactly")
        self.refuses(plan(campaign(targeting="broad")), "targeting must be exactly")
        self.refuses(plan(campaign(targeting={**good, "locations": []})), "country codes")
        self.refuses(plan(campaign(targeting={**good, "locations": ["usa"]})), "country codes")

    def test_nothing_may_be_aimed_at_children_or_pupils(self) -> None:
        self.refuses(
            plan(campaign(keywords=["clep for high school students"])),
            "children or school pupils",
        )
        self.refuses(
            plan(campaign(headlines=["CLEP Help for Teens", "See the Outline", "Free Roadmap"])),
            "children or school pupils",
        )

    def test_ad_wording_rules(self) -> None:
        for bad in ("Guaranteed CLEP Pass", "Official CLEP Prep", "You Will Pass", "Act Now"):
            self.refuses(
                plan(campaign(headlines=[bad, "See the Exam Outline", "Free Roadmap"])),
                "wording not allowed",
            )

    def test_ad_text_lengths_and_counts(self) -> None:
        self.refuses(plan(campaign(headlines=["x" * 31, "Two", "Three"])), "the limit is 30")
        self.refuses(plan(campaign(headlines=["One", "Two"])), "3 to 15 entries")
        self.refuses(plan(campaign(descriptions=["Only one description here."])), "2 to 4 entries")
        self.refuses(plan(campaign(descriptions=["y" * 91, "Second description."])), "the limit is 90")
        self.refuses(plan(campaign(headlines=["Same", "same", "Other"])), "repeated entry")
        self.refuses(plan(campaign(keywords=[])), "1 to 50 entries")

    def test_dates_and_ids(self) -> None:
        self.refuses(plan(campaign(end_date="2027-01-01")), "before start_date")
        self.refuses(plan(campaign(end_date="2027-06-30"), total=10**9), "longer than 90 days")
        self.refuses(plan(campaign(start_date="next week")), "YYYY-MM-DD")
        self.refuses(plan(campaign(id="Bad ID")), "lower-case words")
        self.refuses(plan(campaign(), campaign(), total=7000), "used twice")
        self.refuses(plan(campaign(network="meta_feed")), "network must be one of")

    # ---- sheet and report ---------------------------------------------------

    def test_sheet_tells_the_owner_to_create_campaigns_paused_with_a_hard_limit(self) -> None:
        sheet = pa.render_sheet(self.load(plan(campaign())), "https://guides.example.test/")
        self.assertIn("Create every campaign paused.", sheet)
        self.assertIn("account spending limit of USD 35.00", sheet)
        self.assertIn("Final URL: https://guides.example.test/algebra-roadmap/", sheet)
        self.assertIn("Daily budget: USD 5.00; planned total USD 35.00", sheet)
        self.assertIn("That switch does not control the ad account.", sheet)
        self.assertIn("not affiliated with College Board", sheet)
        self.assertNotIn("?", sheet.split("Final URL: ")[1].split("\n")[0])

    def test_sheet_for_the_shipped_plan_says_nothing_is_planned(self) -> None:
        sheet = pa.render_sheet(pa.load_plan(today=TODAY), "https://guides.example.test")
        self.assertIn("No campaigns are planned.", sheet)
        self.assertIn("Approved total: USD 0.00", sheet)

    def spend(self, rows: str) -> pathlib.Path:
        path = self.dir / "spend.csv"
        path.write_text("date,campaign_id,cost_minor,clicks,impressions\n" + rows, encoding="utf-8")
        return path

    def test_report_totals_spend_and_cost_per_click(self) -> None:
        lines, within = pa.summarise_spend(
            self.load(plan(campaign())),
            self.spend("2027-01-04,algebra-search,480,4,300\n2027-01-05,algebra-search,500,6,410\n"),
        )
        self.assertTrue(within)
        self.assertIn(
            "algebra-search: spent USD 9.80, 10 clicks, 710 impressions, cost per click USD 0.98",
            lines[0],
        )
        self.assertIn("Total spent USD 9.80 of approved USD 35.00: within the approved total", lines[1])
        self.assertIn("Clicks are not learners", lines[-1])

    def test_report_flags_overspend_and_unplanned_campaigns(self) -> None:
        lines, within = pa.summarise_spend(
            self.load(plan(campaign())),
            self.spend("2027-01-04,algebra-search,3600,10,900\n2027-01-04,surprise,100,0,50\n"),
        )
        self.assertFalse(within)
        text = "\n".join(lines)
        self.assertIn("OVER its planned USD 35.00", text)
        self.assertIn("surprise: spent USD 1.00, 0 clicks, 50 impressions, cost per click no clicks  NOT IN THE PLAN", text)
        self.assertIn("OVER THE APPROVED TOTAL", text)

    def test_report_refuses_a_file_with_other_columns_or_bad_numbers(self) -> None:
        loaded = self.load(plan(campaign()))
        other = self.dir / "other.csv"
        other.write_text("Day,Campaign,Cost\n2027-01-04,x,1\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "exactly these columns"):
            pa.summarise_spend(loaded, other)
        with self.assertRaisesRegex(ValueError, "line 2"):
            pa.summarise_spend(loaded, self.spend("2027-01-04,algebra-search,4.80,4,300\n"))
        with self.assertRaisesRegex(ValueError, "cannot be negative"):
            pa.summarise_spend(loaded, self.spend("2027-01-04,algebra-search,-5,4,300\n"))

    # ---- command line -------------------------------------------------------

    def run_cli(self, *args: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = pa.main(list(args))
        return code, out.getvalue(), err.getvalue()

    def test_cli_check_passes_on_the_shipped_plan(self) -> None:
        code, out, _ = self.run_cli("check", "--today", "2026-12-02")
        self.assertEqual(code, 0)
        self.assertIn("0 campaign(s), planned USD 0.00, approved USD 0.00", out)
        self.assertIn("Nothing is switched on here.", out)

    def test_cli_exits_1_on_a_refused_plan_and_on_overspend(self) -> None:
        path = self.dir / "plan.json"
        path.write_text(json.dumps(plan(campaign(), total=0)), encoding="utf-8")
        code, _, err = self.run_cli("check", "--plan", str(path), "--pages", str(self.pages),
                                    "--today", "2026-12-02")
        self.assertEqual(code, 1)
        self.assertIn("exceeds the approved total", err)

        path.write_text(json.dumps(plan(campaign())), encoding="utf-8")
        spend = self.spend("2027-01-04,algebra-search,3600,10,900\n")
        code, out, _ = self.run_cli("report", "--plan", str(path), "--pages", str(self.pages),
                                    "--today", "2026-12-02", "--spend", str(spend))
        self.assertEqual(code, 1)
        self.assertIn("OVER THE APPROVED TOTAL", out)

    def test_cli_sheet_writes_a_file(self) -> None:
        out_path = self.dir / "out" / "sheet.md"
        code, out, _ = self.run_cli("sheet", "--today", "2026-12-02", "--out", str(out_path))
        self.assertEqual(code, 0)
        self.assertIn("Nothing was sent anywhere.", out)
        self.assertIn("No campaigns are planned.", out_path.read_text(encoding="utf-8"))

    def test_fixture_is_not_mutated_between_tests(self) -> None:
        before = copy.deepcopy(campaign())
        self.load(plan(campaign()))
        self.assertEqual(campaign(), before)


if __name__ == "__main__":
    unittest.main()
