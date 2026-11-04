"""Observed-usage weighting: how a domain is really used on phones.

The map says which app *lists* a domain. Real captures say who actually contacts it:
  * n_apps:     distinct apps (families) that contacted the domain from inside the app
  * n_contexts: distinct websites whose pages caused the domain to be contacted (browser / web view)
A domain contacted by several apps is an SDK endpoint in practice; one that recurs across websites is
web-facing (an embed or pixel). Neither identifies an app on its own, so the matcher demotes such
"unique" domains to corroboration only. Counts are per registrable domain (ep2.facebook.com and
ep7.facebook.com are one thing). Only counts are stored, never the sites or apps themselves.
"""
from __future__ import annotations

import csv
from dataclasses import dataclass, field
from pathlib import Path

from .privacy_report import Record, registrable


@dataclass
class UsageStats:
    apps: dict[str, set] = field(default_factory=dict)
    contexts: dict[str, set] = field(default_factory=dict)
    min_apps: int = 2
    min_contexts: int = 2

    @classmethod
    def from_records(cls, records: list[Record], identity=lambda bundle: bundle, **kw) -> "UsageStats":
        u = cls(**kw)
        for r in records:
            if r.raw_ip:
                continue
            reg = registrable(r.domain)
            if r.web:
                u.contexts.setdefault(reg, set()).add(r.context or r.bundle)
            elif r.app_initiated:
                u.apps.setdefault(reg, set()).add(identity(r.bundle))
        return u

    def n_apps(self, reg: str) -> int:
        return len(self.apps.get(reg, ()))

    def n_contexts(self, reg: str) -> int:
        return len(self.contexts.get(reg, ()))

    def demoted(self, host: str) -> bool:
        reg = registrable(host)
        return self.n_apps(reg) >= self.min_apps or self.n_contexts(reg) >= self.min_contexts

    def reason(self, host: str) -> str | None:
        reg = registrable(host)
        if self.n_apps(reg) >= self.min_apps:
            return "used by several apps"
        if self.n_contexts(reg) >= self.min_contexts:
            return "web-facing"
        return None

    # --- shipped form: counts only
    def save(self, path: str | Path, source: str, license: str = "own") -> int:
        """Only domains contacted by 2+ apps are stored. A domain used by one app cannot be demoted, and listing it
        would reveal which (possibly personal) apps are on the phone. Domains seen only on websites are never
        stored: they would expose browsing history, and web-facing weighting is not validated yet."""
        regs = sorted(r for r in self.apps if self.n_apps(r) >= 2)
        with open(path, "w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["domain", "n_apps", "n_contexts", "source", "license"])
            for r in regs:
                w.writerow([r, self.n_apps(r), self.n_contexts(r), source, license])
        return len(regs)

    @classmethod
    def load(cls, path: str | Path, **kw) -> "UsageStats":
        u = cls(**kw)
        with open(path, newline="", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                u.apps[row["domain"]] = set(range(int(row["n_apps"])))
                u.contexts[row["domain"]] = set(range(int(row["n_contexts"])))
        return u
