#!/usr/bin/env python3
"""Write the golden test vectors that pin the Swift core to the Python reference.

Python (tracelight/) is the reference implementation. This script runs it on fixed inputs and records the answers in
ios/Tests/TracelightCoreTests/Resources/golden.json, together with the exact map bundle the Swift tests load. The Swift
tests must reproduce every answer. tests/test_golden.py fails if these files are stale.

    python3 scripts/make_golden.py            # rewrite
    python3 scripts/make_golden.py --check    # exit 1 if stale
"""
import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tracelight import mapbundle, rubric, synth                      # noqa: E402
from tracelight.cli import load_db                                  # noqa: E402
from tracelight.mapdb import clean_domain, is_lookalike, registrable_label    # noqa: E402
from tracelight.matcher import Matcher                              # noqa: E402
from tracelight.privacy_report import registrable                   # noqa: E402
from tracelight.querylog import load_queries                        # noqa: E402
from tracelight.usage import UsageStats                             # noqa: E402

OUT = ROOT / "ios" / "Tests" / "TracelightCoreTests" / "Resources"
VERSION = "golden"


def hit_json(h):
    if h is None:
        return None
    return {"matched": h.matched, "kind": h.kind, "owners": list(h.owners), "weight": h.weight,
            "label": h.label, "category": h.category}


def detected_json(ds):
    return [{"key": d.key, "name": d.name, "android_package": d.android_package, "ios_bundle": d.ios_bundle,
             "confidence": d.confidence, "windows": d.windows, "clients": d.clients,
             "first_seen": d.first_seen, "last_seen": d.last_seen,
             "evidence": [{"domain": e["domain"], "matched": e["matched"], "kind": e["kind"], "why": e.get("why"),
                           "count": e["count"], "blocked": e["blocked"]} for e in d.evidence],
             "trackers_seen": [{"domain": t["domain"], "label": t["label"], "category": t["category"], "count": t["count"]}
                               for t in d.trackers_seen]} for d in ds]


def qjson(qs):
    return [{"ts": q.ts, "client": q.client, "domain": q.domain, "blocked": q.blocked} for q in qs]


def build():
    db = load_db(use_learned=False)
    usage = UsageStats.load(ROOT / "data" / "usage_stats.csv")
    rng = random.Random(42)

    # -- helper functions
    helpers = {
        "clean": [[r, clean_domain(r)] for r in ["Example.COM.", "nicegram.app # https://x", "*.foo.org", ".bar.net", "youtube",
                                                "_spotify-connect._tcp.local", "a.b", "-bad.com", "bad-.com", "ok_name.com", "x.local",
                                                "UPPER.Case.IO...", "a..b", "  spaced.com  ", "ünï.com", "1.2.3.4"]],
        "registrable": [[h, registrable(h)] for h in ["a.b.example.com", "example.com", "bbc.co.uk", "x.y.bbc.co.uk", "localhost",
                                                      "api.foo.com.au", "foo.net", "a.net"]],
        "registrable_label": [[d, registrable_label(d)] for d in ["whatsapp-plus.info", "x.whatsapp.com", "foo.co.uk", "a.b.gov.in", "bar.com"]],
        "lookalike": [[a, d, is_lookalike(a, d)] for a, d in [("whatsapp", "whatsapp-plus.info"), ("whatsapp", "whatsapp.com"),
                                                              ("whatsapp", "wa.me"), ("tiktok", "tiktok-mod.com"), ("tiktok", "tiktok2gb.net"),
                                                              ("alpha", "alpha-plus.info"), ("alpha", "alpha.com")]],
    }

    # -- lookups against the real map
    hosts = []
    all_domains = sorted({r["domain"] for r in db.rows})
    for d in rng.sample(all_domains, 220):
        hosts.append(d)
        hosts.append(rng.choice(["api.", "www.", "cdn.", "x.y."]) + d)
    hosts += list(db.sdk) + ["x." + d for d in list(db.sdk)[:15]]
    hosts += db.platform_only_domains()[:40] + db.lookalike_domains()[:30]
    hosts += ["Media.WhatsApp.NET", "media.whatsapp.net.", "api.careemapis.com", "www.talabat.com", "bing.com", "youtube.com", "facebook.com",
              "graph.facebook.com", "ep2.facebook.com", "1.2.3.4", "localhost", "unknown-host.example", "a.b.c.d.e.f.g.example.org", "com"]
    hosts = list(dict.fromkeys(hosts))
    lookups = [{"host": h, "expect": hit_json(db.lookup(h))} for h in hosts]

    # -- matcher cases
    cases = []

    def case(name, qs, window=60.0, min_conf=0.5, with_usage=False):
        m = Matcher(db, window, min_conf, usage=usage if with_usage else None)
        cases.append({"name": name, "window": window, "min_confidence": min_conf, "usage": with_usage,
                      "queries": qjson(qs), "expected": detected_json(m.match(qs))})

    sample = load_queries(ROOT / "data" / "sample_queries.jsonl")
    case("sample log", sample)
    case("sample log + usage", sample, with_usage=True)
    qs, _, _ = synth.generate(db, 120, 3)
    case("synthetic 120 sessions", qs)
    case("synthetic 120 sessions + usage", qs, with_usage=True)
    case("synthetic, window 20s, min confidence 0.9", qs, window=20.0, min_conf=0.9)
    from tracelight.querylog import Query
    hand = [Query(0, "a", "media.whatsapp.net"), Query(1, "a", "wa.me"), Query(2, "a", "www.facebook.com", True),
            Query(3, "a", "graph.facebook.com", True), Query(4, "a", "ep2.facebook.com"), Query(5, "a", "app-measurement.com", True),
            Query(6, "a", "whatsapp-plus.info"), Query(7, "a", "www.google.com"),
            Query(500, "a", "api.instagram.com"), Query(501, "a", "scontent.cdninstagram.com"), Query(502, "a", "www.facebook.com"),
            Query(503, "a", "bing.com"), Query(504, "a", "youtube.com"),
            Query(900, "b", "api.careemapis.com"), Query(901, "b", "identity.careem.com"), Query(902, "b", "analytics.adjust.com", True),
            Query(903, "b", "api.talabat.com"), Query(1400, "b", "wa.me"), Query(1401, "b", "api.whatsapp.com"),
            Query(1500, "b", "wa.me")]
    case("hand-written, two clients", hand)
    case("hand-written, two clients + usage", hand, with_usage=True)

    # -- rubric
    fixtures = json.loads((ROOT / "data" / "fixtures.json").read_text())["apps"]
    rub = [{"app": k, "signals": [{"code": s["code"], "points": s["points"]} for s in f["signals"]],
            **{kk: rubric.score(f["signals"])[kk] for kk in ("score", "grade")}} for k, f in fixtures.items()]
    grades = [{"score": s, "grade": rubric.grade(s)} for s in (100, 85, 84, 70, 69, 55, 54, 40, 39, 0)]

    return {"helpers": helpers, "lookups": lookups, "matcher": cases, "rubric": rub, "grades": grades}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    golden = json.dumps(build(), sort_keys=True, indent=0, ensure_ascii=False)
    bundle = json.dumps(mapbundle.build(ROOT / "data", VERSION), sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    files = {OUT / "golden.json": golden, OUT / "bundle.json": bundle}
    if "--check" in sys.argv:
        stale = [p.name for p, c in files.items() if not p.exists() or p.read_text() != c]
        print("stale: " + ", ".join(stale) if stale else "golden files up to date")
        return 1 if stale else 0
    for p, c in files.items():
        p.write_text(c)
        print(f"wrote {p.relative_to(ROOT)} ({len(c) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
