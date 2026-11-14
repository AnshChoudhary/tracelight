"""Synthetic DNS logs built from the map, with ground truth.

This is an *optimistic* test: the log comes from the same map the matcher reads, so recall and
precision here are an upper bound. Noise is added (shared domains, SDK chatter, OS lookups,
lookalikes, unknown hosts, two apps at once) so the matcher can fail, but real captured logs are
the number that matters.
"""
from __future__ import annotations

import random
from dataclasses import dataclass

from .mapdb import MapDB
from .querylog import Query

PREFIXES = ["", "www.", "api.", "cdn.", "static.", "m.", "graph.", "media.", "edge.", "t."]
UNKNOWN = ["example-tracker.test", "news.example.org", "weather.example.net", "cdn.randomhost.io", "mail.example.com"]
SESSION_GAP = 300.0   # seconds between sessions, far above the 60s match window


@dataclass
class Session:
    kind: str
    truth: frozenset[str]
    start: float
    end: float


def _host(rng: random.Random, domain: str) -> str:
    return rng.choice(PREFIXES) + domain


def generate(db: MapDB, n_sessions: int = 600, seed: int = 7, client: str = "192.168.1.50",
             t0: float = 1_790_000_000.0) -> tuple[list[Query], list[Session], dict]:
    rng = random.Random(seed)
    detectable = sorted(a for a in db.apps() if db.unique_domains(a))
    undetectable = sorted(db.apps() - set(detectable))
    sdk = sorted(db.sdk)
    platform = db.platform_only_domains()
    lookalikes = db.lookalike_domains()
    shared_pool = sorted({d for a in detectable for d in db.shared_domains(a)})
    queries: list[Query] = []
    sessions: list[Session] = []

    def noise(k: int) -> list[str]:
        pool = [sdk, platform, UNKNOWN]
        return [_host(rng, rng.choice(rng.choice(pool))) for _ in range(k) if pool]

    def app_domains(app: str) -> list[str]:
        uniq = db.unique_domains(app)
        out = [_host(rng, d) for d in rng.sample(uniq, min(len(uniq), rng.randint(1, 3)))]
        sh = db.shared_domains(app)
        if sh and rng.random() < 0.5:
            out.append(_host(rng, rng.choice(sh)))
        return out

    kinds = (["single"] * 5 + ["overlap"] * 2 + ["decoy_shared", "decoy_platform", "decoy_lookalike", "decoy_unknown"])
    t = t0
    for _ in range(n_sessions):
        kind = rng.choice(kinds)
        truth: set[str] = set()
        hosts: list[str] = []
        if kind == "single":
            a = rng.choice(detectable)
            truth = {a}
            hosts = app_domains(a) + noise(rng.randint(1, 4))
        elif kind == "overlap":
            a, b = rng.sample(detectable, 2)
            truth = {a, b}
            hosts = app_domains(a) + app_domains(b) + noise(rng.randint(1, 3))
        elif kind == "decoy_shared" and shared_pool:
            def shared_host() -> str | None:
                # a prefixed host can match a more specific, uniquely owned map entry (www.facebook.com): only emit hosts
                # that really resolve as shared
                d = rng.choice(shared_pool)
                for cand in [_host(rng, d) for _ in range(4)] + [d]:
                    h = db.lookup(cand)
                    if h is not None and h.kind == "shared":
                        return cand
                return None
            hosts = [h for h in (shared_host() for _ in range(rng.randint(2, 4))) if h] + noise(2)
        elif kind == "decoy_lookalike" and lookalikes:
            hosts = [_host(rng, rng.choice(lookalikes)) for _ in range(rng.randint(1, 3))] + noise(1)
        elif kind == "decoy_platform" and platform:
            hosts = noise(rng.randint(3, 8))
        else:
            kind = "decoy_unknown"
            hosts = [_host(rng, rng.choice(UNKNOWN)) for _ in range(rng.randint(2, 5))]
        rng.shuffle(hosts)
        start = t
        for h in hosts:
            queries.append(Query(t, client, h, rng.random() < 0.3))
            t += rng.uniform(0.5, 6.0)
        sessions.append(Session(kind, frozenset(truth), start, t))
        t += SESSION_GAP
    info = {"detectable_apps": len(detectable), "undetectable_apps": undetectable, "seed": seed,
            "sessions": n_sessions}
    return queries, sessions, info
