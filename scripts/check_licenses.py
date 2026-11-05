#!/usr/bin/env python3
"""CI guard for BRIEF constraint: no DuckDuckGo / non-commercial data in shipped artefacts.

Fails if any map CSV has a licence outside the allowlist, a source/licence that mentions
DuckDuckGo or CC BY-NC, or if a ddg_android.json file is in the tree.
"""
import csv
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ALLOWED = {"MIT", "own", "CC0-1.0", "CC BY 3.0", "CC BY 4.0"}     # CC BY needs attribution: see docs/NOTICES.md
BANNED = ("duckduckgo", "ddg", "cc by-nc", "cc-by-nc", "by-nc-sa", "by-sa", "gpl", "non-commercial", "noncommercial")
errors = []

for p in sorted((ROOT / "data").glob("*.csv")):
    with open(p, newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        if "license" not in (reader.fieldnames or []):       # our own lists (e.g. top_us_apps.csv) carry no third-party data
            continue
        for n, row in enumerate(reader, start=2):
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

# every blocklist source in use must be a source we recorded as permitted, and be credited in docs/NOTICES.md
import json
src_file = ROOT / "data" / "blocklist_sources.json"
meta = json.loads(src_file.read_text())["sources"] if src_file.exists() else {}
for name, info in meta.items():
    if info["include"] and (info["license"] not in ALLOWED or any(b in str(info["license"]).lower() for b in BANNED)):
        errors.append(f"blocklist_sources.json: {name} is included but its licence {info['license']!r} is not allowed")
bl = ROOT / "data" / "blocklist.csv"
if bl.exists() and meta:
    notices = (ROOT / "docs" / "NOTICES.md").read_text() if (ROOT / "docs" / "NOTICES.md").exists() else ""
    with open(bl, newline="", encoding="utf-8") as f:
        used = {r["source"].split(":", 1)[-1] for r in csv.DictReader(f)}
    for u in sorted(used):
        if u not in meta or not meta[u]["include"]:
            errors.append(f"blocklist.csv uses source {u!r} that is not an included source in blocklist_sources.json")
        elif f"[{u}]" not in notices:
            errors.append(f"blocklist.csv uses {u!r} but docs/NOTICES.md does not credit it")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("licence check ok")
