import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_external_links as c  # noqa: E402


class LinkCheckTests(unittest.TestCase):
    def test_collects_every_source_and_companion_url(self):
        urls = c.collect_urls()
        self.assertTrue(urls)
        self.assertTrue(all(u.startswith("https://") for u in urls))
        # Companion resources and Bridge sources are both included.
        files = {f for fs in urls.values() for f in fs}
        self.assertTrue(any(f.endswith(".companion.json") for f in files))
        self.assertTrue(any(f.endswith(".bridge.json") for f in files))
        # So are the readiness checklists' sources.
        self.assertIn("readiness_checklists.json", files)
        # And the hand-off cards of Help me figure it out (plan §4.2).
        self.assertIn("question_map.json", files)
        self.assertIn("https://www.onetinterestprofiler.org/", urls)

    def test_collects_the_topic_directory(self):
        urls = c.collect_urls()
        self.assertIn("life_tests.json", {f for fs in urls.values() for f in fs})

    def test_directory_links_refused_to_scripts_are_unsure_not_dead(self):
        self.assertTrue(c.is_unsure(403, ["life_tests.json"]))
        self.assertTrue(c.is_unsure(503, ["life_tests.json"]))
        self.assertTrue(c.is_unsure(405, ["skills.json"]))
        self.assertFalse(c.is_unsure(404, ["life_tests.json"]))
        self.assertFalse(c.is_unsure(403, ["life_tests.json", "question_map.json"]))
        self.assertFalse(c.is_unsure(403, ["x.companion.json"]))

    def test_blocks_scripts_entries_are_dated_and_still_cited(self):
        urls = c.collect_urls()
        for url, (date, why) in c.BLOCKS_SCRIPTS.items():
            self.assertRegex(date, r"^\d{4}-\d{2}-\d{2}$", url)
            self.assertTrue(why, url)
            self.assertIn(url, urls, f"no longer cited, drop it from BLOCKS_SCRIPTS: {url}")

    def test_a_head_error_is_tried_again_with_get(self):
        calls = []

        class Resp:
            status = 200

            def __enter__(self):
                return self

            def __exit__(self, *a):
                return False

        def fake(req, timeout):
            calls.append(req.get_method())
            if req.get_method() == "HEAD":
                raise c.urllib.error.HTTPError(req.full_url, 404, "x", {}, None)
            return Resp()

        real = c.urllib.request.urlopen
        c.urllib.request.urlopen = fake
        try:
            self.assertEqual(c.check("https://example.org/"), 200)
        finally:
            c.urllib.request.urlopen = real
        self.assertEqual(calls, ["HEAD", "GET"])

    def test_dead_means_an_error_status_or_no_response(self):
        self.assertFalse(c.is_dead(200))
        self.assertFalse(c.is_dead(301))
        self.assertTrue(c.is_dead(404))
        self.assertTrue(c.is_dead(500))
        self.assertTrue(c.is_dead("URLError"))


if __name__ == "__main__":
    unittest.main()
