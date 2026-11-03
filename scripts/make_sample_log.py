#!/usr/bin/env python3
"""Write data/sample_queries.jsonl: a small hand-built log for `make demo`.

Sessions, five minutes apart: five fixture apps with SDK chatter, plus decoys that must NOT
produce an app (platform-only, shared-only, lookalike-only).
"""
import json
from pathlib import Path

T0 = 1_790_000_000.0
SESSIONS = [
    ("whatsapp", [("media.whatsapp.net", 0), ("graph.facebook.com", 1), ("wa.me", 0), ("app-measurement.com", 1)]),
    ("careem", [("api.careem.com", 0), ("app-measurement.com", 1), ("crashlytics.com", 1)]),
    ("tiktok", [("log.tiktokv.com", 1), ("api16.tiktokv.com", 0), ("v16.tiktokcdn.com", 0), ("doubleclick.net", 1)]),
    ("truecaller", [("api4.truecaller.com", 0), ("appsflyer.com", 1), ("googleadservices.com", 1)]),
    ("talabat", [("www.talabat.com", 0), ("connect.facebook.net", 1)]),
    ("spotify", [("api.spotify.com", 0), ("sentry.io", 1)]),
    ("decoy: platform only", [("www.google.com", 0), ("gsp-ssl.ls.apple.com", 0), ("settings-win.data.microsoft.com", 0)]),
    ("decoy: lookalike only", [("whatsapp-plus.info", 0), ("www.whatsapp-plus.me", 0)]),
    ("decoy: ad SDKs only", [("app-measurement.com", 1), ("doubleclick.net", 1), ("graph.facebook.com", 1)]),
]
out = Path(__file__).resolve().parent.parent / "data" / "sample_queries.jsonl"
t = T0
with open(out, "w") as f:
    for _name, hosts in SESSIONS:
        for host, blocked in hosts:
            f.write(json.dumps({"ts": t, "client": "192.168.1.50", "domain": host, "blocked": bool(blocked)}) + "\n")
            t += 2.5
        t += 300
print("wrote", out)
