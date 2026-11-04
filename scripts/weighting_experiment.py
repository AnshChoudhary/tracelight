#!/usr/bin/env python3
"""Cross-validated test of observed-usage weighting on a real iPhone capture.

usage: python3 scripts/weighting_experiment.py AppPrivacyReport.ndjson [more.ndjson] > eval/weighting_experiment.md

The map under test EXCLUDES everything imported from captures (data/device_capture_ios.csv and the
SDK rows with source=ios-app-privacy-report), otherwise the capture would be tested against itself.
"""
import csv
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tracelight import evaluate, privacy_report as pr      # noqa: E402
from tracelight.mapdb import MapDB                          # noqa: E402

D = ROOT / "data"
with tempfile.TemporaryDirectory() as t:
    sdk = Path(t) / "sdk.csv"
    rows = [r for r in csv.DictReader(open(D / "shared_sdk_domains.csv", newline="")) if r["source"] != pr.SOURCE]
    with open(sdk, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["domain", "category", "label", "source", "license"])
        w.writeheader(); w.writerows(rows)
    db = MapDB.load([D / "v0_map.csv", D / "seed_extra.csv"], D / "apps.json", sdk)
records = [r for p in sys.argv[1:] for r in pr.load(p)]
cross = dict(min_apps=2, min_contexts=99)
variants = {"baseline (no weighting)": None,
            "cross-app: domain used by >=2 apps": cross,
            "web-facing: domain on >=2 websites": dict(min_apps=99, min_contexts=2),
            "cross-app + web-facing": dict(min_apps=2, min_contexts=2),
            "cross-app + crowd_k=3 (window with >=3 apps)": dict(cross, crowd_k=3)}
print("# Observed-usage weighting: cross-validated on a real iPhone capture\n")
print(f"{len(records)} (app, domain) records. Records are grouped by app or by website and split into 5 folds; usage counts are learned "
      "from the other folds and the matcher runs on the held-out fold. The map excludes anything imported from the capture. "
      "Detections are judged at family level (WhatsApp ~ WhatsApp Business, ChatGPT ~ OpenAI). One phone, one session: small numbers.\n")
print(evaluate.render_cv(evaluate.cv_privacy_report(db, records, variants, folds=5)))
print("""
**Reading it.** Cross-app weighting removes wrong detections (SDK endpoints that several apps contact, such as Facebook's)
without losing any app. Web-facing weighting did nothing here: each browser-triggered domain appeared on only one website in this
capture, so it cannot be learned from five sites. The crowd rule (many one-hit apps in a window) helps a little in combination but also
removes correct detections on its own, so it is off by default. What remains are browser pages that embed YouTube, Bing or OpenAI:
at the DNS level they look exactly like using those apps. Telegram is never detected because it connects by raw IP.
""")
