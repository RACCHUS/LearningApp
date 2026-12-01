"""Tests for tool/web_release_postprocess.py (KaTeX fonts off the critical path)."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import web_release_postprocess as post  # noqa: E402

MANIFEST = [
    {"family": "MaterialIcons", "fonts": [{"asset": "fonts/MaterialIcons-Regular.otf"}]},
    {"family": "packages/flutter_math_fork/KaTeX_Main",
     "fonts": [{"asset": "packages/flutter_math_fork/lib/katex_fonts/fonts/KaTeX_Main-Regular.ttf"}]},
    {"family": "packages/flutter_math_fork/KaTeX_Size4",
     "fonts": [{"asset": "packages/flutter_math_fork/lib/katex_fonts/fonts/KaTeX_Size4-Regular.ttf"}]},
    {"family": "Roboto", "fonts": [{"asset": "fonts/fallback/Roboto-Regular.ttf"}]},
]


def make_build(root: Path, manifest, with_katex_files=True) -> Path:
    assets = root / "assets"
    assets.mkdir(parents=True)
    (assets / "FontManifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    if with_katex_files:
        (assets / "packages" / "flutter_math_fork").mkdir(parents=True)
    return root


class WebReleasePostprocessTests(unittest.TestCase):
    def test_removes_only_katex_families(self):
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp) / "web", MANIFEST)
            self.assertEqual(post.main(["--build", str(build)]), 0)
            kept = json.loads((build / "assets" / "FontManifest.json").read_text())
            self.assertEqual([f["family"] for f in kept], ["MaterialIcons", "Roboto"])

    def test_is_idempotent(self):
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp) / "web", MANIFEST)
            post.main(["--build", str(build)])
            first = (build / "assets" / "FontManifest.json").read_text()
            self.assertEqual(post.main(["--build", str(build)]), 0)
            self.assertEqual((build / "assets" / "FontManifest.json").read_text(), first)

    def test_leaves_manifest_alone_when_font_files_are_missing(self):
        with tempfile.TemporaryDirectory() as tmp:
            build = make_build(Path(tmp) / "web", MANIFEST, with_katex_files=False)
            before = (build / "assets" / "FontManifest.json").read_text()
            self.assertEqual(post.main(["--build", str(build)]), 1)
            self.assertEqual((build / "assets" / "FontManifest.json").read_text(), before)

    def test_missing_build_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(post.main(["--build", str(Path(tmp) / "nope")]), 1)


if __name__ == "__main__":
    unittest.main()
