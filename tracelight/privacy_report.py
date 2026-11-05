"""Import an iOS App Privacy Report export (Settings > Privacy & Security > App Privacy Report > Save).

The export is NDJSON. `networkActivity` records carry: bundleID, domain, initiatedType,
context (the website the app was showing, when it is a web view or browser), domainType
(1 = Apple-known tracker, with domainOwner), domainClassification (2 = raw IP, no hostname),
firstTimeStamp/timeStamp/hits. Records are aggregated per (app, domain): one record per
domain, not one per lookup, so timing is approximate.

PRIVACY: an export contains browsing context and your app list. Keep raw exports out of git.
"""
from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

from .mapdb import clean_domain
from .querylog import Query

BROWSERS = {"com.google.chrome.ios", "com.apple.mobilesafari", "org.mozilla.ios.Firefox",
            "com.microsoft.msedge", "com.brave.ios.browser", "com.duckduckgo.mobile.ios"}
SOURCE = "ios-app-privacy-report"
LICENSE = "own"


@dataclass(frozen=True)
class Record:
    bundle: str
    domain: str
    first: float
    last: float
    hits: int
    app_initiated: bool
    context: str
    tracker: bool
    owner: str
    raw_ip: bool

    @property
    def web(self) -> bool:
        """Traffic caused by a web page (browser, or a web view showing a site), not by the app itself."""
        return bool(self.context) or self.bundle in BROWSERS


def load(path: str | Path) -> list[Record]:
    out = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            r = json.loads(line)
            if r.get("type") != "networkActivity" or not r.get("domain") or not r.get("bundleID"):
                continue
            out.append(Record(
                bundle=r["bundleID"], domain=r["domain"].lower().rstrip("."),
                first=datetime.fromisoformat(r.get("firstTimeStamp") or r["timeStamp"]).timestamp(),
                last=datetime.fromisoformat(r["timeStamp"]).timestamp(), hits=int(r.get("hits", 1)),
                app_initiated=r.get("initiatedType") == "AppInitiated", context=r.get("context") or "",
                tracker=r.get("domainType") == 1, owner=r.get("domainOwner") or "",
                raw_ip=r.get("domainClassification") == 2))
    return out


def to_queries(records: list[Record], client: str = "iphone") -> tuple[list[Query], dict[int, Record]]:
    """One query per record at its first timestamp. Returns queries and id(query) -> record."""
    qs, src = [], {}
    for r in records:
        if r.raw_ip:
            continue            # no hostname: DNS never sees it
        q = Query(r.first, client, r.domain, None)
        qs.append(q)
        src[id(q)] = r
    qs_sorted = sorted(qs, key=lambda q: q.ts)
    return qs_sorted, src


def registrable(host: str) -> str:
    p = host.split(".")
    return ".".join(p[-3:]) if len(p) >= 3 and p[-2] in {"co", "com", "org", "net"} else ".".join(p[-2:])


def propose(records: list[Record], apps_meta: dict, is_app_domain=lambda host: False, lookup=None) -> dict:
    """Proposed map rows from a capture. Only for apps whose bundle ID is in apps.json.

    first_party: non-web, app-initiated, non-tracker hostnames matching the app's first_party_hints.
    review: the app's other non-web hostnames (CDNs, cloud, SDK back-ends): a human decides.
    trackers: Apple-labelled tracker hostnames seen in non-web, app-initiated traffic, labelled with their owner.
    Web-context hits are skipped (a browser reaching facebook.com is not an SDK), and so is anything the map
    already treats as an app's own domain (is_app_domain).
    Nothing here is added to the shipped map automatically.
    """
    by_bundle = {m["ios_bundle"]: k for k, m in apps_meta.get("apps", {}).items() if m.get("ios_bundle")}
    first_party, review, trackers = [], [], {}
    for r in records:
        if r.raw_ip:
            continue
        if r.tracker:
            if not r.web and r.app_initiated and not is_app_domain(r.domain):
                trackers.setdefault(r.domain, r.owner or "tracker")
            continue
        key = by_bundle.get(r.bundle)
        if not key or r.web or not r.app_initiated or not clean_domain(r.domain):
            continue
        hints = apps_meta["apps"][key].get("first_party_hints") or [key]
        reg = registrable(r.domain)
        bucket = first_party if any(h in reg for h in hints) else review
        bucket.append({"app": key, "domain": reg if bucket is first_party else r.domain,
                       "source": SOURCE, "license": LICENSE})
    dedupe = lambda rows: [dict(t) for t in {tuple(sorted(x.items())) for x in rows}]
    co_owner = co_owner_rows(records, apps_meta, lookup) if lookup else []
    return {"first_party": sorted(dedupe(first_party), key=lambda x: (x["app"], x["domain"])),
            "co_owner": co_owner,
            "review": sorted(dedupe(review), key=lambda x: (x["app"], x["domain"])),
            "trackers": dict(sorted(trackers.items()))}


def apply(proposal: dict, data_dir: str | Path) -> tuple[int, int]:
    """Write first-party rows to device_capture_ios.csv and tracker hostnames to shared_sdk_domains.csv.
    Idempotent: existing rows are kept, duplicates skipped. 'review' rows are never applied."""
    import csv
    data_dir = Path(data_dir)

    def read(p, key):
        if not p.exists():
            return [], set()
        rows = list(csv.DictReader(open(p, newline="", encoding="utf-8")))
        return rows, {key(r) for r in rows}

    p1 = data_dir / "device_capture_ios.csv"
    rows, seen = read(p1, lambda r: (r["app"], r["domain"]))
    for r in list(proposal["first_party"]) + list(proposal.get("co_owner", [])):
        if (r["app"], r["domain"]) not in seen:
            rows.append(r)
            seen.add((r["app"], r["domain"]))
    rows.sort(key=lambda r: (r["app"], r["domain"]))
    with open(p1, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["app", "domain", "source", "license"])
        w.writeheader(); w.writerows(rows)

    p2 = data_dir / "shared_sdk_domains.csv"
    sdk, seen2 = read(p2, lambda r: r["domain"])
    added = 0
    for host, owner in proposal["trackers"].items():
        if host not in seen2:
            sdk.append({"domain": host, "category": "tracker", "label": owner, "source": SOURCE, "license": LICENSE})
            added += 1
    with open(p2, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["domain", "category", "label", "source", "license"])
        w.writeheader(); w.writerows(sdk)
    return len(proposal["first_party"]), added


def co_owner_rows(records: list[Record], apps_meta: dict, lookup) -> list[dict]:
    """Observed co-ownership: a known app (bundle ID in apps_meta) is seen contacting, from inside the app, a domain the map
    assigns uniquely to a DIFFERENT app (not the same family). Apple labels who contacted what, so this is ground truth that the
    domain is not specific to the app that owns it in the map (Instagram on Meta's shared CDN fbcdn.net, an app embedding YouTube
    video from googlevideo.com). The row makes the domain shared, so it can no longer identify the owner alone.

    lookup(host) -> Hit-like with .kind, .owners, .matched (MapDB.lookup). SDK and tracker hosts are skipped: they are already
    treated as non-identifying."""
    by_bundle = {m["ios_bundle"]: k for k, m in apps_meta.get("apps", apps_meta).items() if m.get("ios_bundle")}
    meta = apps_meta.get("apps", apps_meta)
    fam = {k: m.get("family", k) for k, m in meta.items()}
    pairs = set()
    for r in records:
        a = by_bundle.get(r.bundle)
        if not a or r.web or not r.app_initiated or r.raw_ip or r.tracker:
            continue
        hit = lookup(r.domain)
        if hit is None or hit.kind != "unique":
            continue
        b = hit.owners[0]
        if b == a or fam.get(a, a) == fam.get(b, b):
            continue
        pairs.add((a, hit.matched))
    return [{"app": a, "domain": d, "source": SOURCE, "license": LICENSE} for a, d in sorted(pairs)]


def summarize(records: list[Record], apps_meta: dict) -> dict:
    """Quick quality check of a capture. Names only apps already in the map; others are counted, not listed."""
    by_bundle = {m["ios_bundle"]: k for k, m in apps_meta.get("apps", {}).items() if m.get("ios_bundle")}
    bundles = {r.bundle for r in records}
    mapped = sorted(by_bundle[b] for b in bundles if b in by_bundle)
    host_counts = {by_bundle[b]: len({r.domain for r in records if r.bundle == b and not r.web and not r.raw_ip})
                   for b in bundles if b in by_bundle}
    n = len(records) or 1
    return {"records": len(records), "apps": len(bundles), "mapped_apps": mapped,
            "unmapped_apps": len(bundles) - len(mapped),
            "raw_ip_share": sum(r.raw_ip for r in records) / n,
            "web_share": sum(r.web for r in records) / n,
            "tracker_share": sum(r.tracker for r in records) / n,
            "hostnames_per_mapped_app": dict(sorted(host_counts.items())),
            "span_minutes": (max(r.last for r in records) - min(r.first for r in records)) / 60 if records else 0,
            "browsers": sorted(b for b in bundles if b in BROWSERS)}
