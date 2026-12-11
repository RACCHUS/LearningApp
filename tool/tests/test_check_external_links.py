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

    def test_dead_means_an_error_status_or_no_response(self):
        self.assertFalse(c.is_dead(200))
        self.assertFalse(c.is_dead(301))
        self.assertTrue(c.is_dead(404))
        self.assertTrue(c.is_dead(500))
        self.assertTrue(c.is_dead("URLError"))


if __name__ == "__main__":
    unittest.main()
