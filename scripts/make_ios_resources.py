#!/usr/bin/env python3
"""Generate the files the iOS app and tunnel bundle: the map bundle, a compact blocklist and the review fixtures.

    python3 scripts/make_ios_resources.py [--version 0.1.0]

Output goes to ios/App/Resources/ (git-ignored). No network.
"""
import argparse
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tracelight import mapbundle   # noqa: E402

BLOCK_CATEGORIES = {"ads", "tracker", "attribution", "analytics"}     # "backend" etc. are needed for apps to work


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", default="0.1.0")
    a = ap.parse_args()
    out = ROOT / "ios" / "App" / "Resources"
    out.mkdir(parents=True, exist_ok=True)
    bundle = mapbundle.build(ROOT / "data", a.version)
    problems = mapbundle.verify(bundle)
    if problems:
        print("\n".join(problems))
        return 1
    mapbundle.write(bundle, out / "map-bundle.json")
    blocklist = {r[0] for r in bundle["sdk"] if r[1] in BLOCK_CATEGORIES}
    bl = ROOT / "data" / "blocklist.csv"
    if bl.exists():
        import csv
        with open(bl, newline="", encoding="utf-8") as f:
            blocklist |= {r["domain"] for r in csv.DictReader(f)}
    blocklist = sorted(blocklist)
    (out / "blocklist.json").write_text(json.dumps(blocklist))
    shutil.copy(ROOT / "data" / "fixtures.json", out / "fixtures.json")
    print(f"wrote {out.relative_to(ROOT)}: map {len(bundle['rows'])} rows, blocklist {len(blocklist)} domains, fixtures")
    return 0


if __name__ == "__main__":
    sys.exit(main())
