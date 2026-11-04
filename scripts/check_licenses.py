#!/usr/bin/env python3
"""CI guard for BRIEF constraint: no DuckDuckGo / non-commercial data in shipped artefacts.

Fails if any map CSV has a licence outside the allowlist, a source/licence that mentions
DuckDuckGo or CC BY-NC, or if a ddg_android.json file is in the tree.
"""
import csv
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ALLOWED = {"MIT", "own"}
BANNED = ("duckduckgo", "ddg", "cc by-nc", "cc-by-nc", "by-nc-sa")
errors = []

for p in sorted((ROOT / "data").glob("*.csv")):
    with open(p, newline="", encoding="utf-8") as f:
        for n, row in enumerate(csv.DictReader(f), start=2):
            lic, src = row.get("license", ""), row.get("source", "")
            if lic not in ALLOWED:
                errors.append(f"{p.name}:{n}: license {lic!r} not in {sorted(ALLOWED)}")
            if any(b in (src + " " + lic).lower() for b in BANNED):
                errors.append(f"{p.name}:{n}: banned source/licence {src!r}/{lic!r}")
            if len(errors) > 20:
                break

for p in ROOT.rglob("ddg_android*"):
    if ".git" not in p.parts:
        errors.append(f"{p.relative_to(ROOT)}: DuckDuckGo tracker data must not be in the repo")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("licence check ok")
