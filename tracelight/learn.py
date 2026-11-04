"""Learn unknown apps from labelled captures (iOS App Privacy Report today; Android UID-attributed logs later).

For every bundle ID not yet in the map:
  1. register it as a new, *provisional* app key (name guessed from the bundle ID, flagged for review)
  2. take its non-web, app-initiated, non-tracker hostnames, reduce to registrable domains
  3. drop what cannot identify one app: raw IPs, generic infrastructure (cloud, CDN), domains the map already
     owns or treats as platform/SDK, and domains contacted by more than one app
  4. a remaining domain is CONFIRMED if its name matches the app (hints from the bundle ID / app name) or it was
     seen in two or more separate captures; otherwise it stays a CANDIDATE for human review

State lives in `learned/state.json` (git-ignored: it is effectively the phone's app list). Nothing reaches the
committed map until `publish-learned` is run for named apps. Confirmed rows join the in-memory map via augment().
"""
from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

from .mapdb import MapDB
from .privacy_report import BROWSERS, Record, SOURCE, registrable

GENERIC_TOKENS = {"com", "org", "net", "io", "app", "apps", "ios", "iphone", "mobile", "client", "prod", "production",
                  "release", "enterprise", "main", "native", "buyerapp", "consumer", "user", "users", "inc", "ltd",
                  "co", "ai", "dev", "beta", "lite", "pro", "free", "the", "my", "new", "sdk", "stormbreaker"}
INFRA = {"amazonaws.com", "cloudfront.net", "googleapis.com", "gstatic.com", "googleusercontent.com", "apple.com",
         "icloud.com", "akamaized.net", "akamaihd.net", "akamai.net", "edgekey.net", "fastly.net", "fastlylb.net",
         "cloudflare.com", "cloudflare.net", "azureedge.net", "windows.net", "azure.com", "trafficmanager.net",
         "digicert.com", "ntp.org", "ipify.org", "firebaseio.com", "web.app", "firebaseapp.com",
         "herokuapp.com", "vercel.app", "netlify.app", "github.io", "b-cdn.net", "gvt2.com"}


def capture_id(path: str | Path) -> str:
    return hashlib.sha1(Path(path).read_bytes()).hexdigest()[:12]


def tokens(bundle: str) -> list[str]:
    parts = [t.lower() for t in re.split(r"[._-]+", bundle)]
    return [t for t in parts if len(t) >= 4 and t not in GENERIC_TOKENS and not t.isdigit()]


def derive_key(bundle: str, taken: set[str]) -> str:
    """First meaningful bundle token (com.noon.buyerapp -> noon). If that is taken or a platform namespace
    (com.google.Gmail -> google), try the last token (gmail), then fall back to the whole bundle ID."""
    toks = tokens(bundle) or [re.sub(r"[^a-z0-9]", "", bundle.lower()) or "app"]
    for cand in (toks[0], toks[-1]):
        if cand not in taken:
            return cand
    return re.sub(r"[^a-z0-9]+", "_", bundle.lower()).strip("_")


def hints_for(bundle: str, key: str) -> list[str]:
    return sorted(set(tokens(bundle)) | {key})


def matches_hint(domain: str, hints: list[str]) -> bool:
    label = registrable(domain).split(".")[0]
    return len(label) >= 4 and any(h in label or label in h for h in hints if len(h) >= 4)


def is_infra(reg: str) -> bool:
    return reg in INFRA or ".".join(reg.split(".")[-2:]) in INFRA


def new_state() -> dict:
    return {"version": 1, "captures": [], "apps": {}, "rows": {}}


def load_state(path: str | Path) -> dict:
    p = Path(path)
    return json.loads(p.read_text()) if p.exists() else new_state()


def save_state(state: dict, path: str | Path) -> None:
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(state, indent=1, sort_keys=True))


def learn(captures: list[tuple[str, list[Record]]], db: MapDB, state: dict | None = None) -> dict:
    """captures: [(capture_id, records)]. Returns the updated state. Idempotent per capture id."""
    state = state or new_state()
    known = {m["ios_bundle"]: k for k, m in db.apps_meta.items() if m.get("ios_bundle")}
    mapped_bundles = set(known)
    known.update({a["ios_bundle"]: k for k, a in state["apps"].items() if a.get("ios_bundle")})
    taken = set(db.apps_meta) | set(state["apps"]) | db.apps() | set(db.platform)
    fresh = [(cid, recs) for cid, recs in captures if cid not in state["captures"]]
    # which apps contact each registrable domain: everything already learned + the fresh captures
    apps_of: dict[str, set[str]] = {}
    for row in state["rows"].values():
        apps_of.setdefault(row["domain"], set()).add(row["app"])
    for _cid, recs in fresh:
        for r in recs:
            if not r.web and r.app_initiated and not r.raw_ip:
                apps_of.setdefault(registrable(r.domain), set()).add(known.get(r.bundle, r.bundle))
    for cid, recs in fresh:
        for bundle in sorted({r.bundle for r in recs}):
            if bundle in BROWSERS or bundle.startswith("com.apple.") or bundle in mapped_bundles:
                continue        # mapped apps are handled by privacy_report.propose
            key = known.get(bundle)
            if key is None:
                key = derive_key(bundle, taken)
                taken.add(key)
                known[bundle] = key
                state["apps"][key] = {"name": key.replace("_", " ").title(), "ios_bundle": bundle, "android_package": None,
                                      "first_party_hints": hints_for(bundle, key), "provisional": True,
                                      "name_needs_review": True, "source": SOURCE}
            hints = state["apps"][key]["first_party_hints"]
            for r in recs:
                if r.bundle != bundle or r.web or not r.app_initiated or r.raw_ip or r.tracker:
                    continue
                reg = registrable(r.domain)
                if is_infra(reg):
                    continue
                hit = db.lookup(r.domain)
                if hit is not None and hit.kind in ("unique", "shared", "platform", "sdk"):
                    continue
                if len(apps_of.get(reg, ())) > 1:
                    continue    # several apps contact it: not a fingerprint
                row = state["rows"].setdefault(f"{key}|{reg}", {"app": key, "domain": reg, "captures": [],
                                                                  "hint": matches_hint(r.domain, hints)})
                if cid not in row["captures"]:
                    row["captures"].append(cid)
    state["captures"] = sorted(set(state["captures"]) | {cid for cid, _ in fresh})
    return state


def status(row: dict) -> str:
    return "confirmed" if row["hint"] or len(row["captures"]) >= 2 else "candidate"


def summary(state: dict) -> dict:
    by_app: dict[str, dict] = {k: {"confirmed": 0, "candidate": 0} for k in state["apps"]}
    for r in state["rows"].values():
        by_app[r["app"]][status(r)] += 1
    return {"apps": len(state["apps"]), "captures": len(state["captures"]),
            "confirmed": sum(v["confirmed"] for v in by_app.values()),
            "candidate": sum(v["candidate"] for v in by_app.values()),
            "no_domains": sorted(k for k, v in by_app.items() if not v["confirmed"] and not v["candidate"]),
            "by_app": by_app}


def augment(db: MapDB, state: dict) -> MapDB:
    """Add learned apps and their CONFIRMED rows to an in-memory map. Candidates are never used for matching."""
    for key, meta in state["apps"].items():
        db.apps_meta.setdefault(key, dict(meta))
    for row in state["rows"].values():
        if status(row) == "confirmed":
            db.add(row["app"], row["domain"], SOURCE, "own")
    return db


def publish(state: dict, keys: list[str], data_dir: str | Path) -> tuple[int, int]:
    """Copy named learned apps (confirmed rows only) into the committed map files. Explicit, per app."""
    import csv
    d = Path(data_dir)
    apps = json.loads((d / "apps.json").read_text())
    p = d / "device_capture_ios.csv"
    rows = list(csv.DictReader(open(p, newline=""))) if p.exists() else []
    seen = {(r["app"], r["domain"]) for r in rows}
    n_rows = 0
    for k in keys:
        if k not in state["apps"]:
            raise KeyError(f"{k!r} is not a learned app")
        apps["apps"][k] = {kk: vv for kk, vv in state["apps"][k].items() if kk != "source"}
        for r in state["rows"].values():
            if r["app"] == k and status(r) == "confirmed" and (k, r["domain"]) not in seen:
                rows.append({"app": k, "domain": r["domain"], "source": SOURCE, "license": "own"})
                seen.add((k, r["domain"]))
                n_rows += 1
    rows.sort(key=lambda r: (r["app"], r["domain"]))
    with open(p, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["app", "domain", "source", "license"])
        w.writeheader(); w.writerows(rows)
    (d / "apps.json").write_text(json.dumps(apps, indent=2, ensure_ascii=False))
    return len(keys), n_rows
