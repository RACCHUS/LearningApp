"""Offline tests for the served-site checker, against a local HTTP server."""
from __future__ import annotations

import copy
import functools
import http.server
import json
import shutil
import sys
import tempfile
import threading
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))
import build_public_site as site  # noqa: E402
import verify_public_site as checker  # noqa: E402

ORIGIN = "https://guides.example.test"
APP = "https://app.example.test"


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass


class CatchAllHandler(QuietHandler):
    """Behaves like a single-page-app host: unknown addresses get the homepage."""

    def send_error(self, code, message=None, explain=None):
        if code == 404:
            self.path = "/"
            return http.server.SimpleHTTPRequestHandler.do_GET(self)
        return super().send_error(code, message, explain)


class VerifyPublicSiteTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def manifest(self, publish: bool) -> Path:
        data = copy.deepcopy(json.loads(site.MANIFEST.read_text(encoding="utf-8")))
        if publish:
            for page in data["pages"]:
                page["status"] = "published"
                page["review"]["owner_approved"] = True
        path = self.root / "pages.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def serve(self, directory: Path, handler=QuietHandler) -> str:
        server = http.server.ThreadingHTTPServer(
            ("127.0.0.1", 0), functools.partial(handler, directory=str(directory)))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()

        def stop():
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)

        self.addCleanup(stop)
        return "http://127.0.0.1:" + str(server.server_port)

    def published(self) -> Path:
        out = self.root / "published"
        site.build(self.manifest(publish=True), out, ORIGIN, APP)
        return out

    def test_published_build_passes_every_check(self):
        base = self.serve(self.published())
        self.assertEqual(checker.verify(base, ORIGIN, "published"), [])

    def test_preview_build_passes_as_preview_and_fails_as_published(self):
        out = self.root / "preview"
        site.build(self.manifest(publish=False), out, ORIGIN, APP, preview=True)
        base = self.serve(out)
        self.assertEqual(checker.verify(base, ORIGIN, "preview"), [])
        failures = checker.verify(base, ORIGIN, "published")
        self.assertIn("/robots.txt: published site disallows everything", failures)
        self.assertIn("/sitemap.xml: homepage is not listed", failures)

    def test_published_build_fails_the_preview_check(self):
        failures = checker.verify(self.serve(self.published()), ORIGIN, "preview")
        self.assertIn("/robots.txt: preview must disallow everything", failures)
        self.assertIn("/sitemap.xml: preview must list no pages", failures)
        self.assertIn("/: preview homepage must be served noindex,nofollow", failures)

    def test_catch_all_host_is_reported_as_a_soft_404(self):
        base = self.serve(self.published(), CatchAllHandler)
        self.assertIn("unknown path returned HTTP 200, expected 404",
                      checker.verify(base, ORIGIN, "published"))

    def test_wrong_canonical_host_missing_page_and_scripts_are_reported(self):
        out = self.published()
        about = out / "about" / "index.html"
        about.write_text(about.read_text(encoding="utf-8").replace(
            "</body>", '<script src="/t.js"></script></body>'), encoding="utf-8")
        shutil.rmtree(out / "how-it-works")
        base = self.serve(out)
        failures = checker.verify(base, "https://other.example.test", "published")
        self.assertIn("/robots.txt: does not name https://other.example.test/sitemap.xml", failures)
        self.assertTrue(any("is not on https://other.example.test" in f for f in failures))
        failures = checker.verify(base, ORIGIN, "published")
        self.assertIn("/about/: contains executable script", failures)
        self.assertIn("/how-it-works/: HTTP 404, expected 200", failures)
        self.assertEqual(len(failures), 2)

    def test_duplicate_title_and_draft_banner_are_reported(self):
        out = self.published()
        home = (out / "index.html").read_text(encoding="utf-8")
        (out / "about" / "index.html").write_text(
            home.replace(ORIGIN + '/"', ORIGIN + '/about/"').replace("<main", "Draft preview<main"),
            encoding="utf-8")
        failures = checker.verify(self.serve(out), ORIGIN, "published")
        self.assertIn("/about/: same title as /", failures)
        self.assertIn("/about/: draft banner on a published page", failures)

    def test_base_must_be_https_or_this_machine(self):
        for base in ("http://example.test", "ftp://example.test", "https://u:p@example.test",
                     "https://example.test/path", "https://example.test/?q=1", "file:///etc/passwd"):
            with self.subTest(base=base), self.assertRaises(ValueError):
                checker.verify(base)


if __name__ == "__main__":
    unittest.main()
