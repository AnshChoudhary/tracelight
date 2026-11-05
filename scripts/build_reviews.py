#!/usr/bin/env python3
"""Validate data/reviews/*.json against the policy cache and write data/reviews_built.json (what the app and site read).

    python3 scripts/build_reviews.py

Refuses to write anything if any review has a problem (a quote that is not word for word in the cached page, a signal without
evidence, a points value the rubric does not allow...). The built file records, for every evidence page, the SHA-256 of the cached
text it was checked against, so a later reader can see exactly which version of the page the quotes were verified on.
"""
import csv
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tracelight import reviews as rv     # noqa: E402


def main() -> int:
    cache = rv.Cache(ROOT / "policies_cache")
    apps = {r["id"]: r for r in csv.DictReader(open(ROOT / "data" / "top_us_apps.csv", newline=""))}
    built, failed = [], 0
    for r in rv.load_reviews(ROOT / "data" / "reviews"):
        problems = rv.validate(r, cache)
        if r.get("id") not in apps:
            problems.append("id is not in data/top_us_apps.csv")
        if problems:
            failed += 1
            print(f"REFUSED {r.get('id')}:")
            for p in problems:
                print("   -", p)
            continue
        s = rv.score(r)
        urls = {e["url"] for sig in r["signals"] for e in sig["evidence"]} | {r["policy"]["url"]}
        built.append({**r, "score": s["score"], "grade": s["grade"], "provisional": s["provisional"], "coverage": s["coverage"],
                      "developer": apps[r["id"]]["developer"], "category": apps[r["id"]]["category"],
                      "verified_against": {u: hashlib.sha256((cache.text(u) or "").encode()).hexdigest() for u in sorted(urls)}})
    if failed:
        print(f"\n{failed} review(s) refused; nothing written.")
        return 1
    (ROOT / "data" / "reviews_built.json").write_text(json.dumps({"apps_total": len(apps), "reviews": built}, indent=1, ensure_ascii=False))
    print(f"wrote data/reviews_built.json: {len(built)} of {len(apps)} apps reviewed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
