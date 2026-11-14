"""python -m tracelight.cli <command>"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from . import adguard, apk, evaluate, learn, mapbundle, mobileconfig, privacy_report, report, selftrain, selftrain_sim, synth
from .usage import UsageStats
from .mapdb import MapDB
from .matcher import Matcher
from .querylog import load_queries

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"


LEARNED = ROOT / "learned" / "state.json"      # git-ignored: local, private
SELFTRAIN = ROOT / "learned" / "selftrain.json"   # git-ignored: domains this device learned from its own DNS


def load_db(extra: list[str] | None = None, use_learned: bool = True) -> MapDB:
    csvs = [DATA / "v0_map.csv", DATA / "seed_extra.csv", DATA / "device_capture_ios.csv", *map(Path, extra or [])]
    csvs = [p for p in csvs if p.exists()]   # device_capture_ios.csv only exists after an import
    db = MapDB.load(csvs, DATA / "apps.json", DATA / "shared_sdk_domains.csv")
    if use_learned and LEARNED.exists():
        learn.augment(db, learn.load_state(LEARNED))
    if use_learned and SELFTRAIN.exists():
        selftrain.SelfTrainer.load(db, SELFTRAIN)       # syncs the on-device overlay into the map
    return db


def cmd_match(a) -> int:
    db = load_db(a.extra_map)
    usage_file = DATA / "usage_stats.csv"
    usage = UsageStats.load(usage_file) if usage_file.exists() and not a.no_usage else None
    det = Matcher(db, a.window, a.min_confidence, usage=usage, crowd_k=a.crowd_k).match(load_queries(a.log))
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
    db = load_db(use_learned=False)      # reproducible: never depends on a machine's local learned data
    m = Matcher(db, a.window, a.min_confidence)
    qs, sessions, info = synth.generate(db, a.sessions, a.seed)
    syn = evaluate.score_sessions(m, qs, sessions)
    real = evaluate.score_real(m, db, Path(a.real))
    ios = ""
    if a.ios_report:
        ios = evaluate.render_privacy_section(evaluate.score_privacy_report(
            db, privacy_report.load(a.ios_report), a.window, a.min_confidence))
    md = evaluate.render_markdown(syn, info, real, {"window": a.window, "min_confidence": a.min_confidence}, ios)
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
    db = load_db(use_learned=False)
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


def cmd_import_pr(a) -> int:
    meta = json.loads((DATA / "apps.json").read_text())
    db = load_db()
    records = [r for path in a.export for r in privacy_report.load(path)]
    res = privacy_report.propose(records, meta,
                                 lambda h: (db.lookup(h) is not None and db.lookup(h).kind in ("unique", "shared")), db.lookup)
    Path(a.out).write_text(json.dumps(res, indent=1))
    print(f"first-party rows: {len(res['first_party'])}, observed co-owners: {len(res['co_owner'])}, to review: {len(res['review'])}, "
          f"tracker hostnames: {len(res['trackers'])}")
    print("wrote", a.out)
    if not a.apply:
        print("proposal only; re-run with --apply to write data/device_capture_ios.csv and extend the SDK list")
        return 0
    n_fp, n_sdk = privacy_report.apply(res, DATA)
    fam = {m["ios_bundle"]: m.get("family", k) for k, m in meta["apps"].items() if m.get("ios_bundle")}
    n_usage = UsageStats.from_records(records, lambda b: fam.get(b, b)).save(DATA / "usage_stats.csv", privacy_report.SOURCE)
    print(f"applied: {n_fp} first-party rows, {n_sdk} SDK hostnames, usage counts for {n_usage} domains "
          "(rows in 'review' are NOT applied)")
    return 0


def cmd_learn(a) -> int:
    state_path = Path(a.dir) / "state.json"
    db = load_db(use_learned=False)
    caps = [(learn.capture_id(p), privacy_report.load(p)) for p in a.export]
    before = learn.load_state(state_path)
    n_before = len(before["apps"])
    state = learn.learn(caps, db, before)
    learn.save_state(state, state_path)
    s = learn.summary(state)
    print(f"{len(caps)} capture(s), {s['captures']} learned from in total")
    print(f"unknown apps registered: {s['apps']} ({s['apps'] - n_before} new); confirmed domains: {s['confirmed']}; "
          f"candidates awaiting review: {s['candidate']}")
    if s["no_domains"]:
        print(f"no usable domains yet (raw-IP, only shared infrastructure, or too little traffic): {', '.join(s['no_domains'])}")
    for k, v in sorted(s["by_app"].items(), key=lambda x: -(x[1]["confirmed"] + x[1]["candidate"]))[:a.top]:
        print(f"  {k:24} confirmed {v['confirmed']:2}  candidates {v['candidate']:2}")
    print(f"state: {state_path} (git-ignored). Names are guesses from bundle IDs; edit them there.")
    return 0


def cmd_publish(a) -> int:
    n_apps, n_rows = learn.publish(learn.load_state(Path(a.dir) / "state.json"), a.keys, DATA)
    print(f"published {n_apps} app(s), {n_rows} confirmed row(s) into data/. This makes them part of the committed map.")
    return 0


def cmd_selftrain(a) -> int:
    db = load_db(use_learned=True)
    tr = selftrain.SelfTrainer.load(db, a.state)
    res = tr.observe(load_queries(a.log))
    tr.save(a.state)
    print(f"learned overlay: {len(tr.state['learned'])} domain(s); this run promoted {len(res['promoted'])}, "
          f"demoted {len(res['demoted'])}, expired {res['expired']} stale candidate(s)")
    for d, app in res["promoted"]:
        print(f"  + {d} -> {app}")
    for d in res["demoted"]:
        print(f"  - {d}")
    print(f"state: {a.state} (local, git-ignored). Learned domains only corroborate an app; they never identify one alone.")
    return 0


def cmd_selftrain_edit(a) -> int:
    db = load_db(use_learned=True)
    tr = selftrain.SelfTrainer.load(db, a.state)
    if a.cmd == "selftrain-confirm":
        tr.confirm(a.domain, a.app)
        print(f"confirmed: {a.domain} -> {a.app} (now a normal map row on this device)")
    else:
        tr.reject(a.domain)
        print(f"rejected: {a.domain} (forgotten, never learned again)")
    tr.save(a.state)
    return 0


def cmd_selftrain_sim(a) -> int:
    db = evaluate.base_db(DATA)
    out = ["# Self-training simulation", "",
           "Synthetic: this tests the learning RULES (does it learn real new hostnames, and refuse shared SDKs, noise and web "
           "browsing?), not real phones. Regenerate with `python3 -m tracelight.cli selftrain-sim`.", "",
           f"30 apps, 60 new hostnames that truly belong to them, 3 new shared SDKs, 20 noise domains, 300 websites, "
           f"60 sessions a day, 10% of sessions with two apps at once, 20% browsing. Seed {a.seed}.", ""]
    for label, kw in (("Normal use", {}), ("One app takes 60% of sessions", {"heavy": 0.6}), ("One app takes 90% of sessions", {"heavy": 0.9})):
        out += [f"## {label}", "", selftrain_sim.render(selftrain_sim.simulate(db, days=14, seed=a.seed, **kw))]
    r = selftrain_sim.simulate(db, days=14, seed=a.seed, heavy=0.9, trainer_kw={"min_rate_in": 0.0, "max_rate_out": 1.0})
    c = r["curve"][-1]
    out += ["## Why the \"appears when the app is absent\" test exists", "",
            f"With one app at 90% of sessions and that test switched off, day 14 shows **{c['wrong']} wrong promotions** "
            f"({', '.join(f'{k} {v}' for k, v in c['wrong_by_kind'].items()) or 'none'}): a dominant app makes any domain look "
            "associated with it. With the test on, there are none.", "",
            "Looser settings (3 windows, 1 day, 70% share) promoted a noise domain on day 1, so the thresholds are not decoration.", ""]
    Path(a.out).write_text("\n".join(out))
    print("wrote", a.out)
    return 0


def cmd_bundle(a) -> int:
    if a.action == "build":
        b = mapbundle.build(DATA, a.version)
        problems = mapbundle.verify(b)
        if problems:
            print("\n".join(problems)); return 1
        mapbundle.write(b, a.out)
        print(f"built {a.out}: version {b['version']}, {len(b['rows'])} rows, {len(b['sdk'])} SDK domains, sha256 {b['sha256'][:12]}...")
        return 0
    if a.action == "verify":
        problems = mapbundle.verify(json.loads(Path(a.file).read_text()), a.installed)
        print("\n".join(problems) if problems else "bundle ok")
        return 1 if problems else 0
    print(json.dumps(mapbundle.diff(json.loads(Path(a.file).read_text()), json.loads(Path(a.other).read_text())), indent=1))
    return 0


def cmd_holdout(a) -> int:
    train = [r for p in a.train for r in privacy_report.load(p)]
    test = [r for p in a.test for r in privacy_report.load(p)]
    res = evaluate.holdout(DATA, train, test, a.window, a.min_confidence)
    print("# Holdout: train on one capture, score on another\n")
    print(evaluate.render_holdout(res))
    return 0


def cmd_check(a) -> int:
    meta = json.loads((DATA / "apps.json").read_text())
    for path in a.export:
        r = privacy_report.summarize(privacy_report.load(path), meta)
        print(f"{path}: {r['records']} records, {r['apps']} apps over {r['span_minutes']:.0f} min")
        print(f"  mapped apps ({len(r['mapped_apps'])}): {', '.join(r['mapped_apps']) or 'none'}; {r['unmapped_apps']} not in the map yet")
        print(f"  raw-IP (invisible to DNS) {r['raw_ip_share']:.0%} | browser/web {r['web_share']:.0%} | Apple-labelled trackers {r['tracker_share']:.0%}")
        warn = []
        if r["web_share"] > 0.3:
            warn.append("lots of browser/web traffic: it causes false detections; use the apps, not the browser")
        if r["span_minutes"] > 60 * 24 * 3:
            warn.append("long capture: timing inside windows is approximate; short per-app sessions are better")
        for k, n in r["hostnames_per_mapped_app"].items():
            if n < 3:
                warn.append(f"{k}: only {n} hostname(s); open it for longer or log in / browse inside it")
        for w in warn:
            print("  note:", w)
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
    s.add_argument("--no-usage", action="store_true", help="ignore data/usage_stats.csv (observed-usage weighting)")
    s.add_argument("--crowd-k", type=int, default=0, help="experimental browsing-signature filter; off by default")
    s.add_argument("--json"); s.add_argument("--report", help="write the static report page here")
    s.set_defaults(fn=cmd_match)

    s = sub.add_parser("eval", help="precision/recall, writes eval/report.md")
    s.add_argument("--sessions", type=int, default=600); s.add_argument("--seed", type=int, default=7)
    s.add_argument("--window", type=float, default=60.0); s.add_argument("--min-confidence", type=float, default=0.5)
    s.add_argument("--real", default=str(ROOT / "eval" / "real")); s.add_argument("--out", default=str(ROOT / "eval" / "report.md"))
    s.add_argument("--target-precision", type=float, default=0.9)
    s.add_argument("--ios-report", help="iOS App Privacy Report .ndjson export (kept out of git)")
    s.set_defaults(fn=cmd_eval)

    s = sub.add_parser("synth", help="write a synthetic query log")
    s.add_argument("--sessions", type=int, default=12); s.add_argument("--seed", type=int, default=3)
    s.add_argument("--out", required=True); s.set_defaults(fn=cmd_synth)

    s = sub.add_parser("apk", help="extract domains + SDKs from an APK")
    s.add_argument("apk"); s.add_argument("--app"); s.add_argument("--out", required=True); s.set_defaults(fn=cmd_apk)

    s = sub.add_parser("profile", help="write an iPhone .mobileconfig for a DoH URL")
    s.add_argument("doh_url"); s.add_argument("--name", default="Tracelight test DNS")
    s.add_argument("--out", default="tracelight-dns.mobileconfig"); s.set_defaults(fn=cmd_profile)

    s = sub.add_parser("import-privacy-report", help="propose map rows from an iOS App Privacy Report export")
    s.add_argument("export", nargs="+", help="one or more exports; pass all of them each time (usage counts are recomputed)")
    s.add_argument("--out", default="build/proposed_rows.json")
    s.add_argument("--apply", action="store_true", help="write first-party rows and SDK hostnames into data/"); s.set_defaults(fn=cmd_import_pr)

    s = sub.add_parser("learn", help="register unknown apps and learn their domains from a capture")
    s.add_argument("export", nargs="+"); s.add_argument("--dir", default=str(ROOT / "learned")); s.add_argument("--top", type=int, default=15)
    s.set_defaults(fn=cmd_learn)

    s = sub.add_parser("publish-learned", help="copy named learned apps into the committed map (explicit, per app)")
    s.add_argument("keys", nargs="+"); s.add_argument("--dir", default=str(ROOT / "learned")); s.set_defaults(fn=cmd_publish)

    s = sub.add_parser("selftrain", help="learn new domains for known apps from an unlabelled DNS log (on-device overlay)")
    s.add_argument("log"); s.add_argument("--state", default=str(SELFTRAIN)); s.set_defaults(fn=cmd_selftrain)
    for name, hlp in (("selftrain-confirm", "this learned domain really belongs to the app"), ("selftrain-reject", "this learned domain is wrong")):
        s = sub.add_parser(name, help=hlp)
        s.add_argument("domain")
        if name.endswith("confirm"):
            s.add_argument("app")
        s.add_argument("--state", default=str(SELFTRAIN)); s.set_defaults(fn=cmd_selftrain_edit)
    s = sub.add_parser("selftrain-sim", help="simulate weeks of DNS to test the self-trainer")
    s.add_argument("--seed", type=int, default=11); s.add_argument("--out", default=str(ROOT / "eval" / "selftrain.md")); s.set_defaults(fn=cmd_selftrain_sim)

    s = sub.add_parser("bundle", help="build / verify / diff the versioned map bundle the app updates from")
    s.add_argument("action", choices=["build", "verify", "diff"])
    s.add_argument("--version", default="0.0.1"); s.add_argument("--out", default=str(ROOT / "build" / "map-bundle.json"))
    s.add_argument("--file"); s.add_argument("--other"); s.add_argument("--installed"); s.set_defaults(fn=cmd_bundle)

    s = sub.add_parser("holdout", help="learn from one capture, score on another (the fair test)")
    s.add_argument("--train", nargs="+", required=True); s.add_argument("--test", nargs="+", required=True)
    s.add_argument("--window", type=float, default=60.0); s.add_argument("--min-confidence", type=float, default=0.5)
    s.set_defaults(fn=cmd_holdout)

    s = sub.add_parser("check-capture", help="is this App Privacy Report export useful?")
    s.add_argument("export", nargs="+"); s.set_defaults(fn=cmd_check)

    s = sub.add_parser("export-adguard", help="AdGuard Home querylog.json -> JSONL")
    s.add_argument("src"); s.add_argument("--out", default="queries.jsonl"); s.set_defaults(fn=cmd_export)

    a = p.parse_args(argv)
    return a.fn(a)


if __name__ == "__main__":
    sys.exit(main())
