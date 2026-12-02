"""Offline regression tests for the public-site publish and 200/404 contracts."""
from __future__ import annotations

import copy
import functools
import http.server
import json
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))
import build_public_site as site  # noqa: E402

ORIGIN = "https://www.example.test"
APP = "https://app.example.test"


class PublicSiteTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.shipped = json.loads(site.MANIFEST.read_text(encoding="utf-8"))
        # Tests of the approval gate start from the same pages with approval
        # withdrawn, so they do not depend on what is currently published.
        self.data = copy.deepcopy(self.shipped)
        for page in self.data["pages"]:
            page["status"] = "draft"
            page["review"]["owner_approved"] = False
            page["review"].pop("owner_approved_at", None)

    def manifest(self, data):
        path = self.root / "pages.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def approved(self):
        data = copy.deepcopy(self.data)
        for page in data["pages"]:
            if page["slug"] in ("", "how-it-works"):
                page["status"] = "published"
                page["review"]["owner_approved"] = True
                page["review"]["reviewed_at"] = "2026-11-10"
        return data

    def test_drafts_cannot_be_published_without_approval(self):
        with self.assertRaisesRegex(ValueError, "No owner-approved"):
            site.build(self.manifest(self.data), self.root / "public", ORIGIN, APP)
        self.assertFalse((self.root / "public").exists())

    def test_preview_is_noindex_and_sitemap_empty(self):
        out = self.root / "preview"
        self.assertEqual(site.build(self.manifest(self.data), out, ORIGIN, APP, preview=True), len(self.data["pages"]))
        html = (out / "index.html").read_text()
        self.assertIn('content="noindex,nofollow"', html)
        self.assertIn("Draft preview", html)
        self.assertIn('<h1>Learn with a clear path</h1>', html)
        self.assertIn('href="https://app.example.test/#/learn"', html)
        self.assertIn('rel="canonical" href="https://www.example.test/"', html)
        self.assertIn('type="application/ld+json"', html)
        self.assertNotIn('"QAPage"', html)
        self.assertEqual((out / "robots.txt").read_text(), "User-agent: *\nDisallow: /\n")
        self.assertNotIn("<url><loc>", (out / "sitemap.xml").read_text())
        self.assertTrue((out / "404.html").is_file())

    def test_public_build_only_includes_approved_pages(self):
        out = self.root / "published"
        self.assertEqual(site.build(self.manifest(self.approved()), out, ORIGIN, APP), 2)
        self.assertTrue((out / "how-it-works" / "index.html").is_file())
        for name in ("about", "review-standards", "clep-psychology-study-roadmap"):
            self.assertFalse((out / name / "index.html").exists())
        home = (out / "index.html").read_text()
        self.assertIn('content="index,follow"', home)
        self.assertIn('href="/how-it-works/"', home)
        self.assertNotIn('href="/about/"', home)
        sitemap = (out / "sitemap.xml").read_text()
        self.assertEqual(sitemap.count("<url><loc>"), 2)
        self.assertIn("https://www.example.test/how-it-works/", sitemap)
        self.assertNotIn("<lastmod>", sitemap)
        self.assertIn("Sitemap: https://www.example.test/sitemap.xml", (out / "robots.txt").read_text())

    def test_publish_requires_reviewed_home_and_sources(self):
        data = self.approved()
        home = next(p for p in data["pages"] if p["slug"] == "")
        home["review"]["owner_approved"] = False
        with self.assertRaisesRegex(ValueError, "explicit owner approval"):
            site.build(self.manifest(data), self.root / "public", ORIGIN, APP)
        home["review"]["owner_approved"] = True
        home["review"]["sources"] = []
        with self.assertRaisesRegex(ValueError, "review evidence"):
            site.build(self.manifest(data), self.root / "public", ORIGIN, APP)
        home["review"]["sources"] = ["README.md"]
        home["status"] = "draft"
        with self.assertRaisesRegex(ValueError, "homepage"):
            site.build(self.manifest(data), self.root / "public", ORIGIN, APP)

    def test_reject_traversal_reserved_slugs_and_bad_origins(self):
        data = copy.deepcopy(self.data)
        for slug in ("../secrets", "/admin", "admin", "api/private", "a//b", "a?token=b"):
            data["pages"][0]["slug"] = slug
            with self.subTest(slug=slug), self.assertRaises(ValueError):
                site.load_manifest(self.manifest(data))
        for origin in ("http://example.test", "https://u:p@example.test",
                       "https://example.test/path", "https://example.test/?token=s",
                       "javascript:alert(1)"):
            with self.subTest(origin=origin), self.assertRaises(ValueError):
                site.canonical_origin(origin)

    def test_html_escapes_editorial_text_and_script_end(self):
        data = self.approved()
        home = next(p for p in data["pages"] if p["slug"] == "")
        home["title"] = '</script><script>alert("x")</script>'
        home["sections"][0]["paragraphs"][0] = '<img src=x onerror=alert(1)>'
        out = self.root / "published"
        site.build(self.manifest(data), out, ORIGIN, APP)
        page = (out / "index.html").read_text()
        self.assertNotIn('<script>alert(', page)
        self.assertNotIn('<img src=x', page)
        self.assertIn("&lt;img src=x", page)
        self.assertIn("\\u003c/script\\u003e", page)

    def test_psychology_draft_links_to_verified_sources_in_preview(self):
        output = self.root / "preview"
        site.build(self.manifest(self.data), output, ORIGIN, APP, preview=True)
        page = (output / "clep-psychology-study-roadmap" / "index.html").read_text()
        self.assertIn("approximately 95 questions", page)
        self.assertIn("13 areas", page)
        self.assertIn("Original sources and next steps", page)
        self.assertIn('href="https://clep.collegeboard.org/clep-exams/introductory-psychology"', page)
        self.assertIn('rel="noopener noreferrer"', page)
        self.assertIn('content="noindex,nofollow"', page)

    def test_unsafe_source_url_is_rejected_by_renderer(self):
        data = self.approved()
        data["pages"][0]["review"]["sources"] = ["https://user:pass@example.test/path"]
        with self.assertRaisesRegex(ValueError, "Unsafe editorial source"):
            site.build(self.manifest(data), self.root / "published", ORIGIN, APP)
        self.assertFalse((self.root / "published").exists())

    def test_invalid_source_refs_fail_before_writing_any_files(self):
        for source in ("http://example.test/a", "../secret.md",
                       "https://example.test/?private=key",
                       "https://user:secret@example.test/a",
                       "https://example.test/a\\\\b", 42):
            data = self.approved()
            data["pages"][1]["review"]["sources"] = [source]
            with self.subTest(source=source):
                with self.assertRaisesRegex(ValueError, "Unsafe editorial source"):
                    site.build(self.manifest(data), self.root / "not-written",
                               ORIGIN, APP)
                self.assertFalse((self.root / "not-written").exists())

    def test_manual_emergency_artifact_excludes_all_drafts_and_sitemap(self):
        output = self.root / "emergency"
        site.build_emergency(output, ORIGIN)
        home = (output / "index.html").read_text()
        self.assertIn('content="noindex,nofollow"', home)
        self.assertIn("Public guides temporarily unavailable", home)
        self.assertNotIn("CLEP Introductory Psychology", home)
        self.assertNotIn("Learn with a clear path", home)
        self.assertFalse((output / "clep-psychology-study-roadmap").exists())
        self.assertEqual((output / "robots.txt").read_text(),
                         "User-agent: *\nDisallow: /\n")
        self.assertNotIn("<url>", (output / "sitemap.xml").read_text())
        with self.assertRaisesRegex(ValueError, "must be empty"):
            site.build_emergency(output, ORIGIN)

    def test_nonempty_output_is_never_replaced(self):
        out = self.root / "occupied"
        out.mkdir()
        (out / "important.txt").write_text("safe")
        with self.assertRaisesRegex(ValueError, "must be empty"):
            site.build(self.manifest(self.approved()), out, ORIGIN, APP)
        self.assertEqual((out / "important.txt").read_text(), "safe")

    def test_real_local_http_returns_200_for_published_and_404_for_drafts(self):
        out = self.root / "published"
        site.build(self.manifest(self.approved()), out, ORIGIN, APP)

        class QuietHandler(http.server.SimpleHTTPRequestHandler):
            def log_message(self, fmt, *args):
                pass

        handler = functools.partial(QuietHandler, directory=str(out))
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            host = "http://127.0.0.1:" + str(server.server_port)
            with urllib.request.urlopen(host + "/how-it-works/") as response:
                self.assertEqual(response.status, 200)
                self.assertIn(b"<h1>How LearningApp works</h1>", response.read())
            with self.assertRaises(urllib.error.HTTPError) as error:
                urllib.request.urlopen(host + "/clep-psychology-study-roadmap/")
            self.assertEqual(error.exception.code, 404)
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)

    def publish_all(self):
        data = copy.deepcopy(self.data)
        for page in data["pages"]:
            page["status"] = "published"
            page["review"]["owner_approved"] = True
        return data

    def page(self, data, slug):
        return next(p for p in data["pages"] if p["slug"] == slug)

    def test_every_shipped_page_is_ready_to_publish_once_approved(self):
        # Approval must be the only thing between a draft and publication, so
        # a lint failure surfaces here and not on release day.
        out = self.root / "published"
        self.assertEqual(site.build(self.manifest(self.publish_all()), out, ORIGIN, APP), len(self.data["pages"]))
        sitemap = (out / "sitemap.xml").read_text(encoding="utf-8")
        self.assertEqual(sitemap.count("<url><loc>"), len(self.data["pages"]))

    def test_shipped_published_pages_carry_a_dated_owner_approval(self):
        published = [p for p in self.shipped["pages"] if p["status"] == "published"]
        for page in published:
            with self.subTest(slug=page["slug"]):
                self.assertIs(page["review"]["owner_approved"], True)
                date.fromisoformat(page["review"]["owner_approved_at"])
        for page in self.shipped["pages"]:
            if page["status"] != "published":
                self.assertIs(page["review"]["owner_approved"], False)
        out = self.root / "shipped"
        self.assertEqual(site.build(site.MANIFEST, out, ORIGIN, APP), len(published))

    def test_roadmap_links_into_the_app_library_and_home_lists_roadmaps(self):
        out = self.root / "published"
        site.build(self.manifest(self.publish_all()), out, ORIGIN, APP)
        algebra = (out / "clep-college-algebra-study-roadmap" / "index.html").read_text(encoding="utf-8")
        self.assertIn('<p class="cta"><a href="https://app.example.test/#/library?search=CLEP%20College%20Algebra">'
                      "Open CLEP College Algebra in LearningApp</a></p>", algebra)
        self.assertIn("<li>Functions and their properties (30%)</li>", algebra)
        self.assertIn(">College Board: CLEP College Algebra exam page</a>", algebra)
        home = (out / "index.html").read_text(encoding="utf-8")
        self.assertIn('<a href="/clep-college-algebra-study-roadmap/">', home)
        self.assertIn('<a href="/clep-psychology-study-roadmap/">', home)
        self.assertIn('<p class="cta"><a href="https://app.example.test/#/learn">', home)

    def test_home_does_not_link_to_unpublished_roadmaps(self):
        out = self.root / "published"
        site.build(self.manifest(self.approved()), out, ORIGIN, APP)
        home = (out / "index.html").read_text(encoding="utf-8")
        self.assertNotIn("Study roadmaps", home)
        self.assertNotIn("clep-college-algebra-study-roadmap", home)

    def test_app_links_are_limited_to_public_destinations(self):
        for app_path in ("/admin/features", "//evil.test", "/library?x=<script>", "/learn#x",
                         "https://evil.test/", "/settings", "/library/../admin", ""):
            data = copy.deepcopy(self.data)
            data["pages"][0]["cta"] = {"label": "Open", "app_path": app_path}
            with self.subTest(app_path=app_path), self.assertRaisesRegex(ValueError, "Invalid app link"):
                site.load_manifest(self.manifest(data))
        data = copy.deepcopy(self.data)
        data["pages"][0]["cta"] = {"label": " ", "app_path": "/learn"}
        with self.assertRaisesRegex(ValueError, "Invalid app link"):
            site.load_manifest(self.manifest(data))

    def test_published_pages_say_who_checked_them(self):
        data = self.approved()
        self.page(data, "how-it-works")["review"]["reviewer_kind"] = "human"
        out = self.root / "published"
        site.build(self.manifest(data), out, ORIGIN, APP)
        home = (out / "index.html").read_text(encoding="utf-8")
        self.assertIn(">Checked by an AI assistant on 10 November 2026. Approved for publication by the site owner.<", home)
        self.assertNotIn("sources above", home)
        linked = self.publish_all()
        site.build(self.manifest(linked), self.root / "all", ORIGIN, APP)
        roadmap = (self.root / "all" / "clep-college-algebra-study-roadmap" / "index.html").read_text(encoding="utf-8")
        self.assertIn(">Checked against the sources above by an AI assistant on 2 December 2026.", roadmap)
        self.assertLess(roadmap.index("Original sources and next steps"), roadmap.index('class="reviewed"'))
        self.assertNotIn("by a person", home)
        guide = (out / "how-it-works" / "index.html").read_text(encoding="utf-8")
        self.assertIn("by a person on 10 November 2026.", guide)
        self.assertNotIn("AI assistant on", guide)
        for kind in (None, "expert", ""):
            broken = self.approved()
            self.page(broken, "")["review"]["reviewer_kind"] = kind
            with self.subTest(kind=kind), self.assertRaisesRegex(ValueError, "AI or a person"):
                site.load_manifest(self.manifest(broken))

    def test_preview_never_claims_a_review_or_owner_approval(self):
        out = self.root / "preview"
        site.build(self.manifest(self.data), out, ORIGIN, APP, preview=True)
        for path in out.rglob("index.html"):
            html = path.read_text(encoding="utf-8")
            self.assertNotIn("Approved for publication", html)
            self.assertNotIn('class="reviewed"', html)

    def test_editorial_lint_blocks_weak_or_misleading_published_pages(self):
        cases = [
            ("title over", lambda p: p.update(title="T" * 71)),
            ("description must be", lambda p: p.update(description="Too short.")),
            ("description must be", lambda p: p.update(description="D" * 161)),
            ("banned wording 'guaranteed pass'",
             lambda p: p["sections"][0]["paragraphs"].append("A Guaranteed Pass for everyone.")),
            ("banned wording 'not yet approved'",
             lambda p: p.update(summary="Independent draft; not yet approved for publication.")),
            ("banned wording 'accredited'",
             lambda p: p["sections"][0].update(items=["An accredited course"])),
        ]
        for message, mutate in cases:
            data = self.approved()
            mutate(self.page(data, "how-it-works"))
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, "Editorial lint: " + message):
                site.load_manifest(self.manifest(data))
        # The same wording in a page that stays a draft does not block a build.
        data = self.approved()
        self.page(data, "about")["summary"] = "Not yet approved."
        site.load_manifest(self.manifest(data))

    def test_published_pages_need_distinct_titles_and_roadmaps_need_public_sources(self):
        data = self.approved()
        self.page(data, "how-it-works")["title"] = self.page(data, "")["title"]
        with self.assertRaisesRegex(ValueError, "share the same title"):
            site.load_manifest(self.manifest(data))
        data = self.publish_all()
        self.page(data, "clep-college-algebra-study-roadmap")["review"]["sources"] = ["README.md"]
        with self.assertRaisesRegex(ValueError, "roadmap needs a public source link"):
            site.load_manifest(self.manifest(data))

    def test_labelled_sources_are_validated_and_escaped(self):
        for source in ({"url": "http://example.test/a", "label": "x"},
                       {"url": "https://example.test/a", "label": " "},
                       {"url": "https://example.test/a"},
                       {"url": "README.md", "label": "repo file"},
                       {"url": "https://example.test/a", "label": "x", "rel": "sponsored"}):
            data = self.approved()
            data["pages"][0]["review"]["sources"] = [source]
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, "Unsafe editorial source"):
                site.load_manifest(self.manifest(data))
        data = self.approved()
        data["pages"][0]["review"]["sources"] = [{"url": "https://example.test/a", "label": "<b>Bold</b>"}]
        out = self.root / "published"
        site.build(self.manifest(data), out, ORIGIN, APP)
        home = (out / "index.html").read_text(encoding="utf-8")
        self.assertIn('href="https://example.test/a">&lt;b&gt;Bold&lt;/b&gt;</a>', home)

    def test_sections_need_text_and_list_items_are_escaped(self):
        data = self.approved()
        data["pages"][0]["sections"][0] = {"heading": "Empty"}
        with self.assertRaisesRegex(ValueError, "plain text paragraphs"):
            site.load_manifest(self.manifest(data))
        data = self.approved()
        data["pages"][0]["sections"][0] = {"heading": "List", "items": ["<i>one</i>"]}
        out = self.root / "published"
        site.build(self.manifest(data), out, ORIGIN, APP)
        self.assertIn("<ul><li>&lt;i&gt;one&lt;/i&gt;</li></ul>",
                      (out / "index.html").read_text(encoding="utf-8"))

    def test_search_verification_token_only_on_published_home(self):
        token = "abcDEF123_-abcDEF123_-xyz"
        out = self.root / "published"
        site.build(self.manifest(self.approved()), out, ORIGIN, APP, site_verification=token)
        tag = '<meta name="google-site-verification" content="' + token + '">'
        self.assertIn(tag, (out / "index.html").read_text(encoding="utf-8"))
        self.assertNotIn("google-site-verification",
                         (out / "how-it-works" / "index.html").read_text(encoding="utf-8"))
        preview = self.root / "preview"
        site.build(self.manifest(self.data), preview, ORIGIN, APP, preview=True, site_verification=token)
        self.assertNotIn("google-site-verification", (preview / "index.html").read_text(encoding="utf-8"))
        for bad in ('x"><script>', "short", "a b" * 10):
            with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, "verification token"):
                site.build(self.manifest(self.approved()), self.root / "never", ORIGIN, APP,
                           site_verification=bad)
            self.assertFalse((self.root / "never").exists())

    def test_hosting_config_is_a_separate_static_site_without_script_allowance(self):
        config = json.loads((ROOT / "firebase.public-site.json").read_text(encoding="utf-8"))["hosting"]
        app_site = json.loads((ROOT / ".firebaserc").read_text(encoding="utf-8"))["projects"]["default"]
        self.assertNotEqual(config["site"], app_site)
        self.assertEqual(config["public"], "build/public-site")
        # A catch-all rewrite would turn every unknown address into a 200.
        self.assertNotIn("rewrites", config)
        headers = {h["key"]: h["value"] for h in config["headers"][0]["headers"]}
        csp = headers["Content-Security-Policy"]
        self.assertIn("default-src 'none'", csp)
        self.assertNotIn("script-src", csp)
        self.assertNotIn("unsafe", csp)
        self.assertNotIn("http", csp)

    def test_app_crawler_files_name_only_the_live_app_host(self):
        robots = (ROOT / "web" / "robots.txt").read_text(encoding="utf-8")
        sitemap = (ROOT / "web" / "sitemap.xml").read_text(encoding="utf-8")
        for text in (robots, sitemap):
            self.assertNotIn("learningapp.io", text)
        self.assertIn("Sitemap: https://learningapp-2ed8a.web.app/sitemap.xml", robots)
        self.assertEqual(sitemap.count("<loc>"), 1)
        self.assertIn("<loc>https://learningapp-2ed8a.web.app/</loc>", sitemap)

    def test_pages_outside_the_main_navigation_are_linked_from_the_footer_once_published(self):
        out = self.root / "published"
        site.build(self.manifest(self.approved()), out, ORIGIN, APP)
        self.assertNotIn("More pages", (out / "index.html").read_text(encoding="utf-8"))
        data = self.approved()
        educators = self.page(data, "for-educators")
        educators["status"] = "published"
        educators["review"]["owner_approved"] = True
        out = self.root / "with-educators"
        site.build(self.manifest(data), out, ORIGIN, APP)
        home = (out / "index.html").read_text(encoding="utf-8")
        self.assertIn('<nav aria-label="More pages"><a href="/for-educators/">For educators</a></nav>', home)
        self.assertNotIn('href="/press/"', home)
        main_nav = home[home.index('<nav aria-label="Main navigation">'):home.index("</nav>")]
        self.assertNotIn("for-educators", main_nav)

    def test_outreach_and_policy_pages_are_published_with_the_owners_dated_approval(self):
        # The owner approved these three as written on 2026-12-02. They stay
        # out of the main navigation and are reached from the footer.
        slugs = ("for-educators", "press", "paid-placement-policy")
        for slug in slugs:
            shipped = self.page(self.shipped, slug)
            with self.subTest(slug=slug):
                self.assertEqual(shipped["status"], "published")
                self.assertIs(shipped["review"]["owner_approved"], True)
                self.assertEqual(shipped["review"]["owner_approved_at"], "2026-12-02")
        out = self.root / "shipped"
        site.build(site.MANIFEST, out, ORIGIN, APP)
        home = (out / "index.html").read_text(encoding="utf-8")
        main_nav = home[home.index('<nav aria-label="Main navigation">'):home.index("</nav>")]
        for slug in slugs:
            self.assertTrue((out / slug / "index.html").is_file())
            self.assertIn(f'href="/{slug}/"', home)
            self.assertNotIn(slug, main_nav)
        # The policy page says there is no paid content today; that must stay
        # true of the build it ships in.
        policy = (out / "paid-placement-policy" / "index.html").read_text(encoding="utf-8")
        self.assertIn("has no sponsors, paid links or advertising today", policy)
        for page in out.rglob("*.html"):
            text = page.read_text(encoding="utf-8")
            self.assertNotIn("Sponsored by", text)
            self.assertNotIn(">Advertisement<", text)


if __name__ == "__main__":
    unittest.main()
