"""python -m tracelight.cli <command>"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from . import adguard, apk, evaluate, mobileconfig, report, synth
from .mapdb import MapDB
from .matcher import Matcher
from .querylog import load_queries

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"


def load_db(extra: list[str] | None = None) -> MapDB:
    csvs = [DATA / "v0_map.csv", DATA / "seed_extra.csv", *map(Path, extra or [])]
    return MapDB.load(csvs, DATA / "apps.json", DATA / "shared_sdk_domains.csv")


def cmd_match(a) -> int:
    db = load_db(a.extra_map)
    det = Matcher(db, a.window, a.min_confidence).match(load_queries(a.log))
    out = {"apps": [d.to_dict() for d in det]}
    if a.json:
        Path(a.json).parent.mkdir(parents=True, exist_ok=True)
        Path(a.json).write_text(json.dumps(out, indent=1))
    for d in det:
        top = ", ".join(e["domain"] for e in d.evidence[:3])
        print(f"{d.confidence:5.2f}  {d.name:<12} {d.windows:>3} window(s)  evidence: {top}")
    if not det:
        print("no apps detected")
    if a.report:
        fixtures = json.loads((DATA / "fixtures.json").read_text())
        report.render(report.build_data(det, fixtures), a.report)
        print(f"report page: {a.report}")
    return 0


def cmd_eval(a) -> int:
    db = load_db()
    m = Matcher(db, a.window, a.min_confidence)
    qs, sessions, info = synth.generate(db, a.sessions, a.seed)
    syn = evaluate.score_sessions(m, qs, sessions)
    real = evaluate.score_real(m, db, Path(a.real))
    md = evaluate.render_markdown(syn, info, real, {"window": a.window, "min_confidence": a.min_confidence})
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text(md)
    print(f"synthetic: precision={syn['precision']:.3f} recall={syn['recall']:.3f}  "
          f"(tp={syn['tp']} fp={syn['fp']} fn={syn['fn']})")
    if real:
        print(f"real: precision={real['precision']} recall={real['recall']}")
    else:
        print("real: no capture in", a.real)
    print("wrote", a.out)
    return 0 if (syn["precision"] or 0) >= a.target_precision else 1


def cmd_synth(a) -> int:
    db = load_db()
    qs, _, _ = synth.generate(db, a.sessions, a.seed)
    with open(a.out, "w") as f:
        for q in qs:
            f.write(json.dumps({"ts": q.ts, "client": q.client, "domain": q.domain, "blocked": q.blocked}) + "\n")
    print(f"wrote {len(qs)} queries to {a.out}")
    return 0


def cmd_apk(a) -> int:
    res = apk.extract(a.apk, apk.load_sdk_prefixes(DATA / "sdk_prefixes.json"))
    app = a.app or Path(a.apk).stem
    apk.write_rows(a.out, apk.to_rows(app, res["domains"]))
    print(f"{len(res['domains'])} domains -> {a.out} (source=apk-static)")
    for p, s in res["sdks"].items():
        print(f"  SDK {s['label']} ({s['category']}): {p}")
    return 0


def cmd_profile(a) -> int:
    Path(a.out).write_bytes(mobileconfig.build(a.doh_url, a.name))
    print("wrote", a.out)
    return 0


def cmd_export(a) -> int:
    print(f"exported {adguard.export(a.src, a.out)} queries to {a.out}")
    return 0


def main(argv=None) -> int:
    p = argparse.ArgumentParser(prog="tracelight")
    sub = p.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("match", help="detect apps in a query log")
    s.add_argument("log"); s.add_argument("--window", type=float, default=60.0)
    s.add_argument("--min-confidence", type=float, default=0.5)
    s.add_argument("--extra-map", action="append", help="extra map CSV, e.g. apk-static output")
    s.add_argument("--json"); s.add_argument("--report", help="write the static report page here")
    s.set_defaults(fn=cmd_match)

    s = sub.add_parser("eval", help="precision/recall, writes eval/report.md")
    s.add_argument("--sessions", type=int, default=600); s.add_argument("--seed", type=int, default=7)
    s.add_argument("--window", type=float, default=60.0); s.add_argument("--min-confidence", type=float, default=0.5)
    s.add_argument("--real", default=str(ROOT / "eval" / "real")); s.add_argument("--out", default=str(ROOT / "eval" / "report.md"))
    s.add_argument("--target-precision", type=float, default=0.9)
    s.set_defaults(fn=cmd_eval)

    s = sub.add_parser("synth", help="write a synthetic query log")
    s.add_argument("--sessions", type=int, default=12); s.add_argument("--seed", type=int, default=3)
    s.add_argument("--out", required=True); s.set_defaults(fn=cmd_synth)

    s = sub.add_parser("apk", help="extract domains + SDKs from an APK")
    s.add_argument("apk"); s.add_argument("--app"); s.add_argument("--out", required=True); s.set_defaults(fn=cmd_apk)

    s = sub.add_parser("profile", help="write an iPhone .mobileconfig for a DoH URL")
    s.add_argument("doh_url"); s.add_argument("--name", default="Tracelight test DNS")
    s.add_argument("--out", default="tracelight-dns.mobileconfig"); s.set_defaults(fn=cmd_profile)

    s = sub.add_parser("export-adguard", help="AdGuard Home querylog.json -> JSONL")
    s.add_argument("src"); s.add_argument("--out", default="queries.jsonl"); s.set_defaults(fn=cmd_export)

    a = p.parse_args(argv)
    return a.fn(a)


if __name__ == "__main__":
    sys.exit(main())
