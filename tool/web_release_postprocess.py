#!/usr/bin/env python3
"""Post-process a Flutter web release build before it is deployed.

Removes flutter_math_fork's KaTeX font families from
`build/web/assets/FontManifest.json`. Flutter web downloads every manifest
font before drawing the first frame; the 20 KaTeX files (~300 KB) are only
needed for math, so `lib/widgets/math/katex_fonts.dart` loads them after the
first frame instead. The font files stay in the build; only the eager load is
removed.

    flutter build web --release ...
    python tool/web_release_postprocess.py [--build build/web]

Idempotent. Skipping it is safe: the app then behaves as before (math fonts
load up front, and KatexFonts does nothing).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

KATEX_PREFIX = "packages/flutter_math_fork/KaTeX_"


def strip_katex(manifest: list[dict]) -> tuple[list[dict], list[str]]:
    kept = [f for f in manifest if not str(f.get("family", "")).startswith(KATEX_PREFIX)]
    removed = [f["family"] for f in manifest if f not in kept]
    return kept, removed


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--build", default="build/web", help="Flutter web build directory")
    args = ap.parse_args(argv)
    path = Path(args.build) / "assets" / "FontManifest.json"
    if not path.is_file():
        print(f"No font manifest at {path}; build the web app first.", file=sys.stderr)
        return 1
    manifest = json.loads(path.read_text(encoding="utf-8"))
    kept, removed = strip_katex(manifest)
    if not removed:
        print("FontManifest.json already has no KaTeX families.")
        return 0
    if not (Path(args.build) / "assets" / "packages" / "flutter_math_fork").is_dir():
        print("KaTeX font files are missing from the build; leaving the manifest unchanged.",
              file=sys.stderr)
        return 1
    path.write_text(json.dumps(kept, separators=(",", ":")), encoding="utf-8")
    print(f"Removed {len(removed)} KaTeX families from {path}; they load after the first frame.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
