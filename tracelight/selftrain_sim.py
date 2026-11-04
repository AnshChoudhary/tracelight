"""Simulate weeks of unlabelled DNS to test the self-trainer on what could go wrong.

Synthetic, so it checks the learning RULES, not real phones. Ground truth per domain:
  hidden  : a new hostname that really belongs to one app (should be learned)
  sdk     : a new shared SDK used by many apps          (must NOT be learned)
  noise   : random unknown domains in any session        (must NOT be learned)
  web     : websites visited in a browser               (must NOT be learned)
Also sessions where two apps overlap in one window.
"""
from __future__ import annotations

import random
from collections import Counter

from .mapdb import MapDB
from .querylog import Query
from .selftrain import DAY, SelfTrainer

T0 = 1_790_000_000.0 - (1_790_000_000.0 % DAY)


def simulate(db: MapDB, days: int = 14, seed: int = 11, apps_n: int = 30, sessions_per_day: int = 60,
             trainer_kw: dict | None = None, checkpoints=(1, 3, 7, 14), heavy: float = 0.0) -> dict:
    """heavy: share of single-app sessions given to the first app (a dominant app makes any noise look associated with it)."""
    rng = random.Random(seed)
    pool = [a for a in sorted(db.apps()) if len(db.unique_domains(a)) >= 2]
    apps = rng.sample(pool, min(apps_n, len(pool)))
    hidden = {f"api-{a}-h{i}.net": a for a in apps for i in (1, 2)}
    sdk = [f"new-sdk-{i}.io" for i in range(3)]
    sdk_users = {s: set(rng.sample(apps, min(8, len(apps)))) for s in sdk}
    noise = [f"tp-noise{i}.net" for i in range(20)]
    web = [f"site{i}.org" for i in range(300)]
    truth_kind = {**{d: "hidden" for d in hidden}, **{d: "sdk" for d in sdk}, **{d: "noise" for d in noise}, **{d: "web" for d in web}}
    tr = SelfTrainer(db, **(trainer_kw or {}))
    curve = []
    t = T0
    for day in range(1, days + 1):
        qs: list[Query] = []
        start = T0 + (day - 1) * DAY
        t = start
        for _ in range(sessions_per_day):
            kind = rng.choices(["single", "overlap", "browse"], [0.7, 0.1, 0.2])[0]
            hosts: list[str] = []
            if kind == "browse":
                hosts = [rng.choice(web) for _ in range(6)]
            else:
                chosen = rng.sample(apps, 2 if kind == "overlap" else 1)
                if kind == "single" and rng.random() < heavy:
                    chosen = [apps[0]]
                for a in chosen:
                    uniq = db.unique_domains(a)
                    hosts += rng.sample(uniq, 2)
                    hosts += [h for h, ow in hidden.items() if ow == a and rng.random() < 0.7]
                    hosts += [s for s in sdk if a in sdk_users[s] and rng.random() < 0.7]
            hosts += [rng.choice(noise) for _ in range(2) if rng.random() < 0.3]
            rng.shuffle(hosts)
            for h in hosts:
                qs.append(Query(t, "phone", h, None))
                t += rng.uniform(0.5, 3.0)
            t += 200
        tr.observe(qs)
        if day in checkpoints:
            learned = tr.state["learned"]
            ok = sum(1 for d, a in learned.items() if hidden.get(d) == a)
            bad = Counter(truth_kind.get(d, "other") if hidden.get(d) != a else "x" for d, a in learned.items() if hidden.get(d) != a)
            curve.append({"day": day, "hidden_total": len(hidden), "learned_correct": ok,
                          "wrong": sum(bad.values()), "wrong_by_kind": dict(bad)})
    return {"curve": curve, "apps": len(apps), "hidden": len(hidden), "trainer": tr}


def render(res: dict, params: str = "") -> str:
    L = ["| day | hidden domains learned (correct) | wrong promotions | wrong, by kind |", "|---|---|---|---|"]
    for c in res["curve"]:
        L.append(f"| {c['day']} | {c['learned_correct']} / {c['hidden_total']} | {c['wrong']} | "
                 f"{', '.join(f'{k} {v}' for k, v in c['wrong_by_kind'].items()) or '-'} |")
    return "\n".join(L) + "\n"
