"""Off-path and gate tests for sponsor cards, paid links and the ad slot."""
from __future__ import annotations

import copy
import functools
import http.server
import json
import sys
import tempfile
import threading
import unittest
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))
import build_public_site as site  # noqa: E402
import public_site_commercial as commercial  # noqa: E402
import verify_public_site as checker  # noqa: E402

ORIGIN = "https://guides.example.test"
APP = "https://app.example.test"
TODAY = date(2027, 3, 15)
ALL = frozenset(commercial.FEATURES)


def page(slug: str, kind: str, eligible: bool, title: str) -> dict:
    return {
        "slug": slug, "type": kind, "status": "published", "commercial_eligible": eligible,
        "title": title,
        "description": title + ": a neutral description long enough for the editorial length rule.",
        "heading": title, "summary": "A neutral summary.",
        "sections": [{"heading": "Section", "paragraphs": ["Neutral editorial text."]}],
        "review": {"owner_approved": True, "reviewer_kind": "ai", "reviewed_at": "2027-03-01",
                   "sources": [{"url": "https://official.example.test/exam", "label": "Official page"}]},
    }


PAGES = {"schema_version": 1, "pages": [
    page("", "home", False, "Fixture home"),
    page("algebra", "roadmap", True, "Fixture algebra roadmap"),
    page("psychology", "roadmap", True, "Fixture psychology roadmap"),
    page("about", "about", False, "Fixture about"),
]}

SPONSOR = {
    "id": "acme-prep", "sponsor": "Acme Prep", "headline": "Practice tests for College Algebra",
    "text": "Timed practice sets with worked solutions.", "link_label": "Visit Acme Prep",
    "url": "https://acme.example.test/algebra", "category": "exam_prep", "audience": "adult",
    "pages": ["algebra"], "starts_on": "2027-03-01", "ends_on": "2027-03-31",
    "review": {"owner_approved": True, "approved_at": "2027-02-20", "contract_ref": "contract-2027-01"},
}
AFFILIATE = {
    "id": "algebra-book", "page": "algebra", "label": "College Algebra workbook",
    "merchant": "Example Books", "url": "https://books.example.test/item/123?tag=learningapp-20",
    "review": {"owner_approved": True, "approved_at": "2027-02-20", "program_ref": "program-agreement-7"},
}
ADS = {
    "provider": "adsense", "client_id": "ca-pub-1234567890123456", "slot_id": "5678901234",
    "pages": ["psychology"],
    "review": {"owner_approved": True, "approved_at": "2027-02-20", "consent_ref": "consent-review-3"},
}
FULL = {"schema_version": 1, "sponsor_cards": [SPONSOR], "affiliate_links": [AFFILIATE], "display_ads": ADS}


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass


class CommercialTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.count = 0

    def write(self, name: str, data: dict) -> Path:
        path = self.root / name
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def build(self, manifest=None, enabled=frozenset(), pages=None, today=TODAY, notes=None) -> Path:
        self.count += 1
        out = self.root / f"out{self.count}"
        site.build(self.write(f"pages{self.count}.json", pages or PAGES), out, ORIGIN, APP,
                   enabled=enabled, today=today, notes=notes,
                   commercial_manifest=self.write(f"commercial{self.count}.json", manifest or FULL))
        return out

    def tree(self, out: Path) -> dict[str, bytes]:
        return {str(p.relative_to(out)): p.read_bytes() for p in sorted(out.rglob("*")) if p.is_file()}

    def read(self, out: Path, slug: str) -> str:
        return (out / slug / "index.html").read_text(encoding="utf-8")

    def refuses(self, message: str, **kwargs):
        with self.assertRaisesRegex(ValueError, "Commercial manifest: .*" + message):
            self.build(**kwargs)
        self.assertFalse((self.root / f"out{self.count}").exists(), "nothing may be written on refusal")

    # --- off path -------------------------------------------------------

    def test_shipped_manifest_is_empty_and_every_flag_changes_nothing(self):
        shipped = json.loads(site.COMMERCIAL.read_text(encoding="utf-8"))
        self.assertEqual(shipped["sponsor_cards"], [])
        self.assertEqual(shipped["affiliate_links"], [])
        self.assertEqual(shipped["display_ads"]["pages"], [])
        plain = self.root / "plain"
        flagged = self.root / "flagged"
        site.build(site.MANIFEST, plain, ORIGIN, APP)
        site.build(site.MANIFEST, flagged, ORIGIN, APP, enabled=ALL)
        self.assertEqual(self.tree(plain), self.tree(flagged))
        for raw in self.tree(plain).values():
            self.assertNotIn(b"<script src", raw)
            self.assertNotIn(b"<script async", raw)

    def test_no_shipped_page_is_eligible_for_paid_placements(self):
        for shipped in json.loads(site.MANIFEST.read_text(encoding="utf-8"))["pages"]:
            self.assertIsNot(shipped.get("commercial_eligible"), True, shipped["slug"])

    def test_approved_entries_without_the_flag_leave_output_byte_identical(self):
        empty = {"schema_version": 1, "sponsor_cards": [], "affiliate_links": [], "display_ads": {}}
        baseline = self.tree(self.build(manifest=empty))
        dark = self.tree(self.build(manifest=FULL))
        self.assertEqual(baseline, dark)
        self.assertNotIn(str(Path("assets") / "ad-slot.js"), dark)
        joined = b"".join(dark.values())
        for marker in (b"Sponsored", b"Paid links", b"Advertisement", b"adsbygoogle", b"acme", b"commission"):
            self.assertNotIn(marker, joined)

    def test_each_flag_enables_only_its_own_feature(self):
        only_sponsor = b"".join(self.tree(self.build(enabled=frozenset({"sponsor_cards"}))).values())
        self.assertIn(b"Sponsored by Acme Prep", only_sponsor)
        self.assertNotIn(b"Paid links", only_sponsor)
        self.assertNotIn(b"adsbygoogle", only_sponsor)
        only_links = b"".join(self.tree(self.build(enabled=frozenset({"affiliate_links"}))).values())
        self.assertIn(b"Paid links", only_links)
        self.assertNotIn(b"Sponsored by", only_links)
        self.assertNotIn(b"<script async", only_links)

    # --- sponsor cards --------------------------------------------------

    def test_sponsor_card_is_labelled_placed_last_and_leaves_editorial_text_untouched(self):
        plain = self.read(self.build(), "algebra")
        notes: list[str] = []
        sponsored = self.read(self.build(enabled=frozenset({"sponsor_cards"}), notes=notes), "algebra")
        cut = sponsored.index('<aside class="sponsor"')
        # Everything up to and including the call to action is identical.
        self.assertEqual(sponsored[:cut].rstrip("\n"), plain[:plain.index("</main>")].rstrip("\n"))
        self.assertGreater(cut, sponsored.index('class="cta"'))
        self.assertGreater(cut, sponsored.index("Original sources and next steps"))
        self.assertIn('<p class="paid-label">Sponsored by Acme Prep</p>', sponsored)
        self.assertIn('<a rel="sponsored noopener noreferrer" href="https://acme.example.test/algebra">', sponsored)
        self.assertEqual(sponsored.count('class="sponsor"'), 1)
        self.assertNotIn("<script src", sponsored)
        self.assertNotIn("Sponsored", self.read(self.build(enabled=frozenset({"sponsor_cards"})), "psychology"))
        self.assertTrue(any("rebuild and release after that date" in note for note in notes))

    def test_sponsor_outside_its_dates_is_not_shown(self):
        for today, word in ((date(2027, 2, 28), "starts on"), (date(2027, 4, 1), "ended on")):
            notes: list[str] = []
            out = self.build(enabled=frozenset({"sponsor_cards"}), today=today, notes=notes)
            with self.subTest(today=today):
                self.assertNotIn("Sponsored", self.read(out, "algebra"))
                self.assertTrue(any(word in note for note in notes))
        for today in (date(2027, 3, 1), date(2027, 3, 31)):
            out = self.build(enabled=frozenset({"sponsor_cards"}), today=today)
            self.assertIn("Sponsored by Acme Prep", self.read(out, "algebra"))

    def test_sponsor_gates(self):
        def changed(**fields):
            manifest = copy.deepcopy(FULL)
            manifest["sponsor_cards"][0].update(fields)
            return manifest
        on = frozenset({"sponsor_cards"})
        self.refuses("entry has no owner approval",
                     manifest=changed(review={"owner_approved": False}), enabled=on)
        self.refuses("approval must name 'contract_ref'",
                     manifest=changed(review={"owner_approved": True, "approved_at": "2027-02-20"}), enabled=on)
        self.refuses("page 'about' is not marked eligible", manifest=changed(pages=["about"]), enabled=on)
        self.refuses("page '' is not marked eligible", manifest=changed(pages=[""]), enabled=on)
        self.refuses("page 'missing' is not in this build", manifest=changed(pages=["missing"]), enabled=on)
        # Shape rules apply even while the feature is off.
        self.refuses("has no allowed category", manifest=changed(category="payday_loans"))
        self.refuses("must be for an adult audience", manifest=changed(audience="all"))
        self.refuses("banned wording 'guarantee'", manifest=changed(text="We guarantee you will pass."))
        self.refuses("banned wording 'official'", manifest=changed(headline="The official CLEP course"))
        self.refuses("link must be an https address", manifest=changed(url="http://acme.example.test/"))
        self.refuses("link must be an https address", manifest=changed(url="https://acme.example.test/?utm=x"))
        self.refuses("link must be an https address", manifest=changed(url="javascript:alert(1)"))
        self.refuses("'ends_on' is before 'starts_on'", manifest=changed(ends_on="2027-02-01"))
        second = copy.deepcopy(FULL)
        second["sponsor_cards"].append(dict(copy.deepcopy(SPONSOR), id="other-prep"))
        self.refuses("would carry two sponsors", manifest=second, enabled=on)
        duplicate = copy.deepcopy(FULL)
        duplicate["sponsor_cards"].append(copy.deepcopy(SPONSOR))
        self.refuses("unique lowercase id", manifest=duplicate)

    def test_placement_text_is_escaped(self):
        manifest = copy.deepcopy(FULL)
        manifest["sponsor_cards"][0]["sponsor"] = "<b>Acme</b> & Co"
        out = self.build(manifest=manifest, enabled=frozenset({"sponsor_cards"}))
        html = self.read(out, "algebra")
        self.assertIn("Sponsored by &lt;b&gt;Acme&lt;/b&gt; &amp; Co", html)
        self.assertNotIn("<b>Acme</b>", html)

    # --- honesty gate ---------------------------------------------------

    def test_features_cannot_be_enabled_while_a_page_says_there_are_none(self):
        pages = copy.deepcopy(PAGES)
        pages["pages"][3]["sections"][0]["paragraphs"] = ["LearningApp shows no advertising."]
        self.refuses("page 'about' says 'no advertising'", pages=pages, enabled=frozenset({"sponsor_cards"}))
        self.refuses("page 'about' says 'no advertising'", pages=pages, enabled=frozenset({"display_ads"}))
        pages["pages"][3]["sections"][0]["paragraphs"] = ["The links are not affiliate links."]
        self.refuses("page 'about' says 'not affiliate links'", pages=pages,
                     enabled=frozenset({"affiliate_links"}))
        # The live pages make these promises today, so nothing can be enabled on them as written.
        with self.assertRaisesRegex(ValueError, "says 'no ad"):
            site.build(site.MANIFEST, self.root / "live", ORIGIN, APP, enabled=ALL,
                       commercial_manifest=self.write("full.json", FULL))

    # --- paid links -----------------------------------------------------

    def test_paid_links_sit_in_their_own_disclosed_section_after_the_editorial_part(self):
        plain = self.read(self.build(), "algebra")
        linked = self.read(self.build(enabled=frozenset({"affiliate_links"})), "algebra")
        cut = linked.index('<section class="paid-links">')
        self.assertEqual(linked[:cut].rstrip("\n"), plain[:plain.index("</main>")].rstrip("\n"))
        section = linked[cut:linked.index("</section>", cut)]
        self.assertIn("LearningApp may earn a commission at no additional cost to you", section)
        self.assertLess(section.index("may earn a commission"), section.index("<a rel="))
        self.assertIn('<a rel="sponsored nofollow noopener noreferrer" '
                      'href="https://books.example.test/item/123?tag=learningapp-20">', section)
        self.assertIn("(Example Books)", section)
        # The paid link never appears among the sources.
        sources = linked[linked.index("Original sources and next steps"):cut]
        self.assertNotIn("books.example.test", sources)
        both = self.read(self.build(enabled=frozenset({"affiliate_links", "sponsor_cards"})), "algebra")
        self.assertLess(both.index('class="paid-links"'), both.index('class="sponsor"'))

    def test_paid_link_gates(self):
        on = frozenset({"affiliate_links"})
        manifest = copy.deepcopy(FULL)
        manifest["affiliate_links"][0]["review"] = {"owner_approved": True, "approved_at": "2027-02-20"}
        self.refuses("approval must name 'program_ref'", manifest=manifest, enabled=on)
        manifest = copy.deepcopy(FULL)
        manifest["affiliate_links"][0]["page"] = "about"
        self.refuses("page 'about' is not marked eligible", manifest=manifest, enabled=on)
        manifest = copy.deepcopy(FULL)
        manifest["affiliate_links"][0]["url"] = "https://books.example.test/item?tag=<script>"
        self.refuses("link must be an https address", manifest=manifest)
        pages = copy.deepcopy(PAGES)
        pages["pages"][1]["type"] = "guide"
        pages["pages"][1]["review"]["sources"] = ["README.md"]
        self.refuses("has no free or official source", pages=pages, enabled=on)

    # --- display ads ----------------------------------------------------

    def test_ad_slot_appears_only_on_listed_pages_and_changes_the_footer_claim(self):
        out = self.build(enabled=frozenset({"display_ads"}))
        ad_page = self.read(out, "psychology")
        other = self.read(out, "algebra")
        self.assertIn('<aside class="ad-slot" aria-label="Advertisement"><p class="paid-label">Advertisement</p>', ad_page)
        self.assertIn('data-ad-client="ca-pub-1234567890123456" data-ad-slot="5678901234"', ad_page)
        self.assertIn('<script async src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js'
                      '?client=ca-pub-1234567890123456" crossorigin="anonymous"></script>', ad_page)
        self.assertEqual(ad_page.count("<ins "), 1)
        self.assertGreater(ad_page.index('class="ad-slot"'), ad_page.index('class="cta"'))
        self.assertNotIn("adsbygoogle", other)
        self.assertNotIn("<script src", other)
        self.assertEqual((out / "assets" / "ad-slot.js").read_text(encoding="utf-8"), commercial.AD_SLOT_SCRIPT)
        for html in (ad_page, other):
            self.assertNotIn(site.NO_SCRIPTS_FOOTER, html)
            self.assertIn("Pages marked Advertisement load an advertising script from Google.", html)
        self.assertIn(site.NO_SCRIPTS_FOOTER, self.read(self.build(), "psychology"))

    def test_ad_gates(self):
        def changed(**fields):
            manifest = copy.deepcopy(FULL)
            manifest["display_ads"].update(fields)
            return manifest
        on = frozenset({"display_ads"})
        self.refuses("entry has no owner approval", manifest=changed(review={}), enabled=on)
        self.refuses("approval must name 'consent_ref'",
                     manifest=changed(review={"owner_approved": True, "approved_at": "2027-02-20"}), enabled=on)
        self.refuses("display ads need provider", manifest=changed(client_id="ca-pub-123"), enabled=on)
        self.refuses("display ads need provider", manifest=changed(client_id='ca-pub-1234567890123456"><script>'), enabled=on)
        self.refuses("display ads need provider", manifest=changed(provider="other-network"), enabled=on)
        self.refuses("display ads need provider", manifest=changed(slot_id="abc"), enabled=on)
        self.refuses("page 'about' is not marked eligible", manifest=changed(pages=["about"]), enabled=on)
        self.refuses("listed twice for ads", manifest=changed(pages=["psychology", "psychology"]), enabled=on)
        self.refuses("would carry both a sponsor and an ad", manifest=changed(pages=["algebra"]), enabled=ALL)
        with self.assertRaisesRegex(ValueError, "unknown feature"):
            commercial.load_placements(self.write("m.json", FULL), [], {"popups"}, TODAY)

    def test_default_hosting_policy_and_checker_both_reject_the_ad_script(self):
        config = json.loads((ROOT / "firebase.public-site.json").read_text(encoding="utf-8"))["hosting"]
        csp = {h["key"]: h["value"] for h in config["headers"][0]["headers"]}["Content-Security-Policy"]
        self.assertIn("default-src 'none'", csp)
        self.assertNotIn("script-src", csp)
        self.assertNotIn("googlesyndication", csp)

        out = self.build(enabled=frozenset({"display_ads"}))
        server = http.server.ThreadingHTTPServer(
            ("127.0.0.1", 0), functools.partial(QuietHandler, directory=str(out)))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            base = "http://127.0.0.1:" + str(server.server_port)
            self.assertEqual(checker.verify(base, ORIGIN), ["/psychology/: contains executable script"])
            self.assertEqual(checker.verify(base, ORIGIN, allow_ads=True), [])
            # Allowing ads does not excuse a script on a page with no labelled slot.
            algebra = out / "algebra" / "index.html"
            algebra.write_text(algebra.read_text(encoding="utf-8").replace(
                "</body>", '<script src="/assets/ad-slot.js"></script></body>'), encoding="utf-8")
            self.assertEqual(checker.verify(base, ORIGIN, allow_ads=True),
                             ["/algebra/: contains executable script"])
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)

    def test_registry_keys_exist_for_every_feature(self):
        keys = (ROOT / "lib" / "models" / "governance" / "site_feature_keys.dart").read_text(encoding="utf-8")
        self.assertEqual(set(commercial.REGISTRY_KEYS), set(commercial.FEATURES))
        for key in commercial.REGISTRY_KEYS.values():
            self.assertIn("'" + key + "'", keys)


if __name__ == "__main__":
    unittest.main()
