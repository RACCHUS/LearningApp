import socket
import ssl
import sys
import unittest
import urllib.error
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_official_links as c  # noqa: E402


def http_error(code: int) -> urllib.error.HTTPError:
    return urllib.error.HTTPError("https://example.org/", code, "x", {}, None)


class ClassifyTests(unittest.TestCase):
    def test_gone_pages_and_hosts_are_broken(self):
        self.assertEqual(c.classify_error(http_error(404)), (c.BROKEN, "HTTP 404"))
        self.assertEqual(c.classify_error(http_error(410)), (c.BROKEN, "HTTP 410"))
        self.assertEqual(c.classify_error(urllib.error.URLError(socket.gaierror(11001, "x")))[0], c.BROKEN)
        self.assertEqual(c.classify_error(urllib.error.URLError(ConnectionRefusedError()))[0], c.BROKEN)
        self.assertEqual(c.classify_error(urllib.error.URLError(ssl.SSLCertVerificationError()))[0], c.BROKEN)

    def test_answers_that_only_refuse_scripts_are_unsure(self):
        for code in (401, 403, 429, 500, 503):
            self.assertEqual(c.classify_error(http_error(code))[0], c.UNSURE, code)
        self.assertEqual(c.classify_error(urllib.error.URLError(TimeoutError())), (c.UNSURE, "timed out"))
        self.assertEqual(c.classify_error(TimeoutError()), (c.UNSURE, "timed out"))


class CheckTests(unittest.TestCase):
    def test_a_server_refusing_head_is_retried_with_get(self):
        def opener(url, method):
            if method == "HEAD":
                raise http_error(405)
            return 200
        self.assertEqual(c.check_url("https://example.org/", opener), (c.OK, "HTTP 200"))

    def test_only_links_broken_twice_are_broken(self):
        calls = {}

        def opener(url, method):
            calls[url] = calls.get(url, 0) + 1
            if url.endswith("/gone"):
                raise http_error(404)
            if url.endswith("/blip") and calls[url] <= 2:
                raise http_error(404)
            return 200

        links = [{"item_kind": "official_link", "item_key": k, "label": k, "url": f"https://example.org/{k}"}
                 for k in ("fine", "gone", "blip")]
        pauses = []
        rows = {r["item_key"]: r for r in c.run(links, opener, pauses.append, retry_after=30)}
        self.assertEqual(rows["fine"]["state"], c.OK)
        self.assertEqual(rows["gone"]["state"], c.BROKEN)
        self.assertEqual(rows["gone"]["detail"], "HTTP 404")
        self.assertEqual(rows["blip"]["state"], c.UNSURE, "a link that answers on the retry is not reported")
        self.assertIn(30, pauses, "the retry waits")

    def test_nothing_broken_means_no_retry_wait(self):
        pauses = []
        c.run([{"item_kind": "official_link", "item_key": "a", "label": "a", "url": "https://example.org/a"}],
              lambda url, method: 200, pauses.append)
        self.assertNotIn(30.0, pauses)


if __name__ == "__main__":
    unittest.main()
