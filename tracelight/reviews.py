"""Policy reviews: format, evidence checks and scoring.

A review is a JSON file in data/reviews/<id>.json. Its scoring signals come from the rubric (tracelight/rubric.py) and every one
must carry evidence: a short quote, the URL it came from and the date it was retrieved. The quote must appear WORD FOR WORD in the
cached copy of that page (scripts/fetch_policies.py). A quote that does not match is refused, so a review cannot say a company
wrote something it did not. Signals we could not check are listed as not checked and the grade is marked provisional: we never
grade on evidence we do not have, and we never call an app safe.

{
  "id": "example", "name": "Example", "reviewed": "2026-11-05",
  "policy": {"url": "...", "last_updated": "text as shown on the page, or null"},
  "checked": {"label_tracking": "how it was checked", "sensitive_data": "...", "fine_or_breach": "...", "inadequate_transfer": "..."},
  "signals": [{"code": "label_tracking", "points": 10, "label": "...",
               "evidence": [{"kind": "policy|regulator|news", "url": "...", "retrieved": "2026-11-05", "quote": "exact words"}]}],
  "verdict": "...", "findings": ["..."], "knows": ["..."], "says": "...", "breaches": "...",
  "fixes": [{"t": "...", "ios": "...", "android": "..."}], "sources": [{"title": "...", "url": "..."}]
}
"""
from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

from . import rubric

# The six things the rubric can look at. ad_sdk / ad_sdk_many are one group.
GROUPS = {"ad_sdk": "ad_sdk", "ad_sdk_many": "ad_sdk", "label_tracking": "label_tracking", "sensitive_data": "sensitive_data",
          "fine_or_breach_recent": "fine_or_breach", "fine_or_breach_old": "fine_or_breach",
          "inadequate_transfer": "inadequate_transfer", "says_vs_does": "says_vs_does"}
GROUP_NAMES = {"ad_sdk": "Ad SDKs in the app", "label_tracking": "Cross-app tracking or third-party ads",
               "sensitive_data": "Sensitive data collected", "fine_or_breach": "Regulator fines and breaches",
               "inadequate_transfer": "Transfers to a jurisdiction found inadequate", "says_vs_does": "What it says vs what it does"}
KINDS = {"policy", "regulator", "news", "store-label"}
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# Groups a policy review can check without the app binary or behaviour data.
POLICY_CHECKABLE = ["label_tracking", "sensitive_data", "fine_or_breach", "inadequate_transfer"]


def normalize(s: str) -> str:
    """Make quote matching robust to typography only: curly quotes, dashes, spaces. Words must still match exactly."""
    s = (s.replace("’", "'").replace("‘", "'").replace("“", '"').replace("”", '"')
          .replace("–", "-").replace("—", "-").replace(" ", " ").replace("…", "..."))
    return re.sub(r"\s+", " ", s).strip()


def quote_in(quote: str, text: str) -> bool:
    q = normalize(quote)
    return len(q) >= 25 and "..." not in q and q in normalize(text)


class Cache:
    """policies_cache/: url -> text, written by scripts/fetch_policies.py."""
    def __init__(self, directory: str | Path):
        self.dir = Path(directory)
        idx = self.dir / "index.json"
        self.index = json.loads(idx.read_text()) if idx.exists() else {}

    def text(self, url: str) -> str | None:
        meta = self.index.get(url)
        if not meta or not meta.get("ok"):
            return None
        f = self.dir / f"{hashlib.sha1(url.encode()).hexdigest()[:16]}.txt"
        return f.read_text(encoding="utf-8") if f.exists() else None


def validate(review: dict, cache: Cache) -> list[str]:
    """Problems that make a review unfit to publish. Empty list = ok."""
    p: list[str] = []
    for k in ("id", "name", "reviewed", "policy", "checked", "signals", "verdict", "findings", "sources"):
        if k not in review:
            p.append(f"missing field {k!r}")
    if p:
        return p
    if not DATE.match(review["reviewed"]):
        p.append("reviewed must be YYYY-MM-DD")
    if not review["policy"].get("url"):
        p.append("policy.url missing")
    elif cache.text(review["policy"]["url"]) is None:
        p.append(f"policy page is not in the cache: {review['policy']['url']}")
    checked = review["checked"]
    for g, note in checked.items():
        if g not in GROUP_NAMES:
            p.append(f"checked: unknown group {g!r}")
        elif not str(note).strip():
            p.append(f"checked[{g}] needs a note saying how it was checked")
    seen = set()
    for s in review["signals"]:
        code, pts = s.get("code"), s.get("points")
        if code not in rubric.SIGNALS:
            p.append(f"unknown signal {code!r}"); continue
        if pts not in rubric.SIGNALS[code]:
            p.append(f"{code}: {pts} points not allowed by the rubric {rubric.SIGNALS[code]}")
        g = GROUPS[code]
        if g not in checked:
            p.append(f"{code}: group {g!r} has a signal but is not listed under 'checked'")
        if g in seen and code != "sensitive_data":
            p.append(f"{code}: two signals for group {g!r}")
        seen.add(g)
        ev = s.get("evidence") or []
        if not ev:
            p.append(f"{code}: no evidence")
        for e in ev:
            if e.get("kind") not in KINDS:
                p.append(f"{code}: evidence kind {e.get('kind')!r} not in {sorted(KINDS)}")
            if not DATE.match(str(e.get("retrieved", ""))):
                p.append(f"{code}: evidence needs a retrieved date")
            url, quote = e.get("url"), e.get("quote", "")
            text = cache.text(url) if url else None
            if text is None:
                p.append(f"{code}: evidence page not in the cache: {url}")
            elif not quote_in(quote, text):
                p.append(f"{code}: quote not found word for word at {url}: {quote[:70]!r}")
    codes = [s.get("code") for s in review["signals"] if s.get("code") in rubric.SIGNALS]
    if "ad_sdk" in codes and "ad_sdk_many" in codes:
        p.append("ad_sdk and ad_sdk_many are exclusive")
    return p


def coverage(review: dict) -> dict:
    checked = [g for g in GROUP_NAMES if g in review["checked"]]
    return {"checked": checked, "not_checked": [g for g in GROUP_NAMES if g not in checked], "of": len(GROUP_NAMES)}


def score(review: dict) -> dict:
    r = rubric.score([{"code": s["code"], "points": s["points"], "label": s.get("label", s["code"])} for s in review["signals"]])
    cov = coverage(review)
    r["coverage"] = cov
    r["provisional"] = bool(cov["not_checked"])       # true unless all six groups were checked
    return r


def load_reviews(directory: str | Path) -> list[dict]:
    return [json.loads(p.read_text()) for p in sorted(Path(directory).glob("*.json"))]
