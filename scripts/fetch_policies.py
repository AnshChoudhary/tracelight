#!/usr/bin/env python3
"""Download the privacy policy of each app in data/top_us_apps.csv into policies_cache/ (git-ignored).

    python3 scripts/fetch_policies.py [--only id1,id2] [--extra URL ...]

Writes policies_cache/index.json (url -> status, final url, retrieved date, sha256, characters) and one .txt per URL with the
page's visible text. Pages that are mostly JavaScript come back short and are flagged needs_render; they must be read another way.
Quotes in reviews are verified against this text (see tracelight/reviews.py), so the cache is the evidence: keep it with the review.
"""
import argparse
import csv
import hashlib
import json
import re
import sys
import urllib.request
from datetime import date
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "policies_cache"
UA = "Mozilla/5.0 (compatible; Tracelight-policy-review; +https://github.com/AnshChoudhary/tracelight)"
SKIP = {"script", "style", "noscript", "svg", "head", "template"}
BLOCK = {"p", "div", "li", "br", "tr", "h1", "h2", "h3", "h4", "h5", "h6", "section", "article", "table", "ul", "ol"}


class Text(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts, self.skip = [], 0

    def handle_starttag(self, tag, attrs):
        if tag in SKIP:
            self.skip += 1
        if tag in BLOCK:
            self.parts.append("\n")

    def handle_endtag(self, tag):
        if tag in SKIP and self.skip:
            self.skip -= 1
        if tag in BLOCK:
            self.parts.append("\n")

    def handle_data(self, data):
        if not self.skip:
            self.parts.append(data)


def visible_text(html: str) -> str:
    p = Text()
    p.feed(html)
    text = "".join(p.parts)
    text = re.sub(r"[ \t\r\f\v ]+", " ", text)
    return re.sub(r"\n\s*\n+", "\n", text).strip()


def key(url: str) -> str:
    return hashlib.sha1(url.encode()).hexdigest()[:16]


def fetch(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "text/html,application/xhtml+xml"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            final = r.geturl()
            status = r.status
            charset = r.headers.get_content_charset() or "utf-8"
    except Exception as e:                                       # noqa: BLE001: report every failure, keep going
        return {"url": url, "ok": False, "error": f"{type(e).__name__}: {e}"[:200]}
    text = visible_text(raw.decode(charset, errors="replace"))
    (CACHE / f"{key(url)}.txt").write_text(text, encoding="utf-8")
    return {"url": url, "ok": True, "status": status, "final_url": final, "retrieved": date.today().isoformat(),
            "sha256": hashlib.sha256(text.encode()).hexdigest(), "chars": len(text), "needs_render": len(text) < 4000}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only")
    ap.add_argument("--extra", nargs="*", default=[], help="more URLs to cache as evidence (regulator decisions, breach notices)")
    a = ap.parse_args()
    CACHE.mkdir(exist_ok=True)
    rows = list(csv.DictReader(open(ROOT / "data" / "top_us_apps.csv", newline="")))
    if a.only:
        want = set(a.only.split(","))
        rows = [r for r in rows if r["id"] in want]
    urls = list(dict.fromkeys([r["policy_url"] for r in rows] + a.extra))
    index_path = CACHE / "index.json"
    index = json.loads(index_path.read_text()) if index_path.exists() else {}
    bad = 0
    for u in urls:
        r = fetch(u)
        index[u] = r
        if r["ok"]:
            note = "  NEEDS RENDER (short page)" if r["needs_render"] else ""
            print(f"ok   {r['chars']:7} chars  {u}{note}")
        else:
            bad += 1
            print(f"FAIL {r['error']}  {u}")
    index_path.write_text(json.dumps(index, indent=1, sort_keys=True))
    print(f"\n{len(urls) - bad} fetched, {bad} failed. Cache: {CACHE}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
