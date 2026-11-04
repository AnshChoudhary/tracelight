"""On-device self-training: learn new domains for known apps from unlabelled DNS, safely.

Idea (semi-supervised, anchor co-occurrence). A window is an *anchor window* when the SHIPPED map identifies exactly
one app in it with strong evidence (two or more distinct unique domains). Unknown domains seen in that window are
evidence for that app. A domain is promoted to the local overlay only when it keeps showing up with one app and
rarely without it: enough windows, on enough different days, with a high share of all windows it appears in.

Safeguards (each is tested):
  * anchors come only from the shipped map, so learned domains can never create evidence for themselves
  * a learned domain only corroborates an app that is already identified; it never identifies one alone, so a
    wrong lesson cannot turn into a false app detection by itself
  * a domain must appear in a good share of the app's windows AND almost never in windows without the app
    (this also protects against a heavily used app, next to which any noise domain looks "associated"); domains
    shared by several apps, seen mostly with no anchor, or tied equally to two apps are not promoted
  * promotions are re-checked every run and demoted when the share drops; stale candidates expire
  * the user can reject a domain (blocked for good) or confirm one (becomes a normal map row)
  * nothing learned here feeds report-card grades, and nothing leaves the device
"""
from __future__ import annotations

import ipaddress
import json
from pathlib import Path

from .learn import is_infra
from .mapdb import MapDB
from .matcher import Matcher
from .privacy_report import registrable
from .querylog import Query

DAY = 86400.0


def _is_ip(host: str) -> bool:
    try:
        ipaddress.ip_address(host)
        return True
    except ValueError:
        return False


def new_state() -> dict:
    return {"version": 1, "stats": {}, "learned": {}, "rejected": [], "confirmed": {},
            "totals": {"windows": 0, "anchor": {}}}


class SelfTrainer:
    def __init__(self, db: MapDB, state: dict | None = None, window: float = 60.0, anchor_min_unique: int = 2,
                 min_windows: int = 5, min_days: int = 2, min_share: float = 0.9, demote_share: float = 0.7,
                 min_rate_in: float = 0.15, max_rate_out: float = 0.02, max_per_app: int = 50,
                 expire_days: float = 30.0):
        self.db, self.state = db, state or new_state()
        self.window, self.anchor_min_unique = window, anchor_min_unique
        self.min_windows, self.min_days, self.min_share = min_windows, min_days, min_share
        self.demote_share, self.max_per_app, self.expire = demote_share, max_per_app, expire_days * DAY
        self.min_rate_in, self.max_rate_out = min_rate_in, max_rate_out
        self.state.setdefault("totals", {"windows": 0, "anchor": {}})
        self.sync()

    # ---- overlay <-> state
    def sync(self) -> None:
        """Push the state into the in-memory map the matcher reads."""
        self.db.learned = dict(self.state["learned"])
        for dom, app in self.state["confirmed"].items():
            if dom not in self.db._listed or app not in self.db.owners(dom):
                self.db.add(app, dom, "user-confirmed", "own")

    def confirm(self, domain: str, app: str) -> None:
        """The user says this domain belongs to the app. It becomes a normal map row and can identify the app."""
        d = registrable(domain)
        self.state["confirmed"][d] = app
        self.state["learned"].pop(d, None)
        self.state["stats"].pop(d, None)
        if d in self.state["rejected"]:
            self.state["rejected"].remove(d)
        self.sync()

    def reject(self, domain: str) -> None:
        """The user says this is wrong. Forget it and never learn it again."""
        d = registrable(domain)
        self.state["learned"].pop(d, None)
        self.state["stats"].pop(d, None)
        self.state["confirmed"].pop(d, None)
        if d not in self.state["rejected"]:
            self.state["rejected"].append(d)
        self.sync()

    # ---- learning
    def observe(self, queries: list[Query]) -> dict:
        """Update statistics from a batch of lookups. Returns what changed."""
        m = Matcher(self.db, self.window, 0.5)      # anchors use unique evidence only (see below)
        touched: set[str] = set()
        stats = self.state["stats"]
        rejected = set(self.state["rejected"])
        for _client, w, res in m.windows(queries):
            anchors = [a for a, r in res.items()
                       if len({e["domain"] for e in r["evidence"] if e["kind"] == "unique"}) >= self.anchor_min_unique]
            unknown = set()
            for q in w:
                if _is_ip(q.domain):
                    continue
                hit = self.db.lookup(q.domain)
                if hit is not None and hit.kind != "learned":
                    continue
                reg = registrable(q.domain)
                if is_infra(reg) or reg in rejected or reg in self.state["confirmed"]:
                    continue
                unknown.add(reg)
            day = int(w[0].ts // DAY)
            totals = self.state["totals"]
            totals["windows"] += 1
            for a in anchors:
                totals["anchor"][a] = totals["anchor"].get(a, 0) + 1
            for d in unknown:
                st = stats.setdefault(d, {"win": 0, "by_app": {}, "days": {}, "last": 0.0})
                st["win"] += 1
                st["last"] = max(st["last"], w[-1].ts)
                for a in anchors:       # every anchor in the window gets credit; the tests below sort out who owns it
                    st["by_app"][a] = st["by_app"].get(a, 0) + 1
                    days = st["days"].setdefault(a, [])
                    if day not in days:
                        days.append(day)
                touched.add(d)
        return self._review(touched, max((q.ts for q in queries), default=0.0))

    def _share(self, st: dict):
        """(best app, its share of this domain's windows, runner-up share)."""
        if not st["by_app"]:
            return None, 0.0, 0.0
        ranked = sorted(st["by_app"].items(), key=lambda kv: -kv[1])
        runner = ranked[1][1] / st["win"] if len(ranked) > 1 else 0.0
        return ranked[0][0], ranked[0][1] / st["win"], runner

    def _rates(self, st: dict, app: str):
        """How often the domain shows up when the app runs, and when it does not."""
        t = self.state["totals"]
        in_windows = max(1, t["anchor"].get(app, 0))
        out_windows = max(1, t["windows"] - t["anchor"].get(app, 0))
        n = st["by_app"].get(app, 0)
        return n / in_windows, (st["win"] - n) / out_windows

    def _review(self, touched: set[str], now: float) -> dict:
        promoted, demoted, expired = [], [], []
        learned, stats = self.state["learned"], self.state["stats"]
        per_app: dict[str, int] = {}
        for d, a in learned.items():
            per_app[a] = per_app.get(a, 0) + 1
        for d in sorted(touched):
            st = stats[d]
            app, share, runner = self._share(st)
            if d in learned:
                own = learned[d]
                rin, rout = self._rates(st, own)
                if share < self.demote_share or rout > self.max_rate_out * 3 or st["by_app"].get(own, 0) / st["win"] < self.demote_share:
                    per_app[own] -= 1
                    del learned[d]
                    demoted.append(d)
                continue
            if not app:
                continue
            rin, rout = self._rates(st, app)
            if (st["by_app"][app] >= self.min_windows and len(st["days"].get(app, ())) >= self.min_days
                    and share >= self.min_share and runner < 0.5 and rin >= self.min_rate_in
                    and rout <= self.max_rate_out and per_app.get(app, 0) < self.max_per_app):
                learned[d] = app
                per_app[app] = per_app.get(app, 0) + 1
                promoted.append((d, app))
        for d in [d for d, st in stats.items() if d not in learned and now - st["last"] > self.expire]:
            del stats[d]
            expired.append(d)
        self.sync()
        return {"promoted": promoted, "demoted": demoted, "expired": len(expired)}

    # ---- persistence (local only)
    def save(self, path: str | Path) -> None:
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        Path(path).write_text(json.dumps(self.state, indent=1, sort_keys=True))

    @classmethod
    def load(cls, db: MapDB, path: str | Path, **kw) -> "SelfTrainer":
        p = Path(path)
        return cls(db, json.loads(p.read_text()) if p.exists() else None, **kw)
