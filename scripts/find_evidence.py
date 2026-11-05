#!/usr/bin/env python3
"""List candidate sentences in each cached policy for every rubric-relevant topic, so a reviewer can pick exact quotes.

    python3 scripts/find_evidence.py [--only id1,id2] [--max 4]

This only narrows what a human has to read. It decides nothing: a review's evidence is a quote someone chose, and
tracelight/reviews.py refuses any quote that is not word for word in the cached policy text.
"""
import argparse
import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from scripts.fetch_policies import key, CACHE     # noqa: E402

TOPICS = {
    "label_tracking": [r"\bsell\b|\bsold\b|\bselling\b", r"cross-context behavio(u)?ral advertising", r"targeted advertising|interest-based advertising|personalized ads",
                       r"\bshar(e|ing)\b.{0,80}advertis", r"across (other )?(apps|websites|services|devices)"],
    "precise_location": [r"precise (geo)?location|exact location|gps"],
    "contacts": [r"address book|\bcontacts?\b.{0,60}(upload|sync|import|access|collect)"],
    "messages_calls": [r"text messages|\bsms\b|call logs?|call history"],
    "biometric_keystroke": [r"biometric|faceprint|voiceprint|face geometry|keystroke|typing (pattern|rhythm)"],
    "ai_training": [r"(train|improv\w+|develop\w*).{0,80}(machine learning|artificial intelligence|\bAI\b|generative|models)"],
    "retention_deletion": [r"delet\w+.{0,60}(account|data|information)", r"retain|retention"],
    "transfers": [r"china|people.s republic", r"outside (of )?the (united states|u\.s\.|eea|european)"],
}


def sentences(text: str):
    for para in text.split("\n"):
        for s in re.split(r"(?<=[.!?])\s+(?=[A-Z“\"'(])", para):
            s = s.strip()
            if 30 <= len(s) <= 420:
                yield s


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only")
    ap.add_argument("--max", type=int, default=4)
    a = ap.parse_args()
    rows = list(csv.DictReader(open(ROOT / "data" / "top_us_apps.csv", newline="")))
    if a.only:
        rows = [r for r in rows if r["id"] in set(a.only.split(","))]
    out = {}
    for r in rows:
        f = CACHE / f"{key(r['policy_url'])}.txt"
        if not f.exists():
            out[r["id"]] = {"error": "policy not cached"}
            continue
        sents = list(dict.fromkeys(sentences(f.read_text(encoding="utf-8"))))
        found = {}
        for topic, pats in TOPICS.items():
            hits = [s for s in sents if any(re.search(p, s, re.I) for p in pats)]
            found[topic] = hits[: a.max]
        out[r["id"]] = {"policy_url": r["policy_url"], "candidates": found}
    print(json.dumps(out, indent=1, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
