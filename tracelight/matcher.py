"""Match DNS queries to apps.

Per client, queries are cut into time windows. Inside a window:
  * a *unique* domain (one owner) identifies that app
  * *shared* domains (several owners) never identify an app on their own; they only raise the
    confidence of an app that is already identified in the same window (co-occurrence)
  * platform, lookalike, SDK and unknown domains never identify anything. SDK domains are kept
    as tracker evidence next to the apps seen in the window.
So an app is never reported from shared/platform domains alone.
"""
from __future__ import annotations

from collections import Counter, defaultdict
from dataclasses import dataclass, field, asdict

from .mapdb import MapDB
from .querylog import Query

UNIQUE_MISS = 0.2     # residual doubt after one unique-domain hit -> 0.8 confidence
SHARED_FACTOR = 0.5   # how much a shared domain corroborates, divided by its owner count
LEARNED_FACTOR = 0.3  # corroboration from a domain learned on this device (never identifies an app alone)
SOFT_FACTOR = 0.25    # corroboration from a domain demoted by observed usage (several apps / web-facing)


@dataclass
class DetectedApp:
    key: str
    name: str
    android_package: str | None
    ios_bundle: str | None
    confidence: float
    windows: int
    first_seen: float
    last_seen: float
    evidence: list[dict] = field(default_factory=list)       # unique + shared domains
    trackers_seen: list[dict] = field(default_factory=list)  # SDK domains in same windows
    clients: int = 1

    def to_dict(self) -> dict:
        return asdict(self)


def _windows(queries: list[Query], width: float):
    qs = sorted(queries, key=lambda q: q.ts)
    i = 0
    while i < len(qs):
        t0 = qs[i].ts
        j = i
        while j < len(qs) and qs[j].ts < t0 + width:
            j += 1
        yield qs[i:j]
        i = j


class Matcher:
    def __init__(self, db: MapDB, window: float = 60.0, min_confidence: float = 0.5, min_unique: int = 1, usage=None, crowd_k: int = 0):
        # min_unique: distinct unique domains needed in one window. 1 = any unique hit identifies an app.
        self.db, self.window, self.min_confidence, self.min_unique = db, window, min_confidence, min_unique
        # crowd_k > 0: browsing signature. If at least crowd_k different apps are identified in one window and an
        # app has only one single-hit unique domain, that app is dropped (a web page embedding many sites' widgets
        # looks like this; a real app session has several of its own domains). 0 = off.
        self.crowd_k = crowd_k
        self.usage = usage   # optional UsageStats: demotes domains that real phones show are not app-specific

    def match_window(self, qs: list[Query]) -> dict[str, dict]:
        """Returns {app: {confidence, evidence, trackers}} for one window."""
        unique: dict[str, Counter] = defaultdict(Counter)
        shared: list[tuple[str, tuple[str, ...], str]] = []
        soft: list[tuple[str, str, str, str]] = []
        learned: list[tuple[str, str, str]] = []
        trackers: Counter = Counter()
        tracker_meta: dict[str, tuple[str, str]] = {}
        blocked: Counter = Counter()
        for q in qs:
            hit = self.db.lookup(q.domain)
            if hit is None:
                continue
            if q.blocked:
                blocked[q.domain] += 1
            if hit.kind == "unique" and self.usage is not None and self.usage.demoted(q.domain):
                soft.append((q.domain, hit.owners[0], hit.matched, self.usage.reason(q.domain)))
            elif hit.kind == "learned":
                learned.append((q.domain, hit.owners[0], hit.matched))
            elif hit.kind == "unique":
                unique[hit.owners[0]][(q.domain, hit.matched)] += 1
            elif hit.kind == "shared":
                shared.append((q.domain, hit.owners, hit.matched))
            elif hit.kind == "sdk":
                trackers[hit.matched] += 1
                tracker_meta[hit.matched] = (hit.label or "", hit.category or "")
        out: dict[str, dict] = {}
        for app, doms in unique.items():
            n_unique = len({d for d, _ in doms})
            if n_unique < self.min_unique:
                continue
            doubt = UNIQUE_MISS ** n_unique
            ev = [{"domain": d, "matched": m, "kind": "unique", "count": c, "blocked": blocked[d]}
                  for (d, m), c in sorted(doms.items())]
            seen_shared = set()
            for d, owners, m in shared:
                if app in owners and d not in seen_shared:
                    seen_shared.add(d)
                    doubt *= 1 - SHARED_FACTOR / len(owners)
                    ev.append({"domain": d, "matched": m, "kind": "shared", "count": 1, "blocked": blocked[d]})
            for d, owner, m, why in soft:
                if owner == app and d not in seen_shared:
                    seen_shared.add(d)
                    doubt *= 1 - SOFT_FACTOR
                    ev.append({"domain": d, "matched": m, "kind": "soft", "why": why, "count": 1, "blocked": blocked[d]})
            for d, owner, m in learned:
                if owner == app and d not in seen_shared:
                    seen_shared.add(d)
                    doubt *= 1 - LEARNED_FACTOR
                    ev.append({"domain": d, "matched": m, "kind": "learned", "count": 1, "blocked": blocked[d]})
            out[app] = {
                "confidence": 1 - doubt,
                "evidence": ev,
                "trackers": [{"domain": d, "label": tracker_meta[d][0], "category": tracker_meta[d][1], "count": c}
                             for d, c in sorted(trackers.items())],
            }
        if self.crowd_k and len(out) >= self.crowd_k:
            out = {a: r for a, r in out.items()
                   if sum(1 for e in r["evidence"] if e["kind"] == "unique") >= 2
                   or sum(e["count"] for e in r["evidence"] if e["kind"] == "unique") >= 2}
        return out

    def windows(self, queries: list[Query]):
        """Yield (client, window_queries, {app: result}) for every window, results above the threshold."""
        by_client: dict[str, list[Query]] = defaultdict(list)
        for q in queries:
            by_client[q.client].append(q)
        for client, qs in by_client.items():
            for w in _windows(qs, self.window):
                res = {a: r for a, r in self.match_window(w).items() if r["confidence"] >= self.min_confidence}
                yield client, w, res

    def match(self, queries: list[Query]) -> list[DetectedApp]:
        agg: dict[str, DetectedApp] = {}
        clients_of: dict[str, set[str]] = defaultdict(set)
        for client, w, results in self.windows(queries):
            for app, r in results.items():
                meta = self.db.apps_meta.get(app, {})
                d = agg.get(app)
                if d is None:
                    d = agg[app] = DetectedApp(app, self.db.display_name(app), meta.get("android_package"),
                                               meta.get("ios_bundle"), 0.0, 0, w[0].ts, w[-1].ts)
                d.windows += 1
                d.confidence = max(d.confidence, r["confidence"])
                d.first_seen, d.last_seen = min(d.first_seen, w[0].ts), max(d.last_seen, w[-1].ts)
                _merge(d.evidence, r["evidence"], "domain")
                _merge(d.trackers_seen, r["trackers"], "domain")
                clients_of[app].add(client)
        for app, d in agg.items():
            d.clients = len(clients_of[app])
        return sorted(agg.values(), key=lambda d: (-d.confidence, d.key))


def _merge(into: list[dict], new: list[dict], key: str) -> None:
    idx = {e[key]: e for e in into}
    for e in new:
        if e[key] in idx:
            idx[e[key]]["count"] += e["count"]
            if "blocked" in e:
                idx[e[key]]["blocked"] += e["blocked"]
        else:
            into.append(dict(e))
            idx[e[key]] = into[-1]
