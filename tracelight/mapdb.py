"""Domain-to-app map: loading, cleaning, ownership and uniqueness weighting.

Ownership rules (BRIEF section 5):
  * a domain is *unique* if exactly one non-platform app owns it -> can identify that app alone
  * platform keys (google/apple/microsoft/...) never own a domain for identification, unless a
    specific app also lists it (then the specific app wins: youtube.com is YouTube's, not Google's)
  * lookalike / unofficial domains (whatsapp-plus.info) are flagged non-first-party and own nothing
  * shared SDK domains (firebase, ad networks) never identify an app; kept as tracker evidence
  * weight = 1 / number of owners (0 for SDK, platform-only, flagged or unowned domains)
"""
from __future__ import annotations

import csv
import json
import re
from dataclasses import dataclass
from pathlib import Path

_LABEL = r"[a-z0-9_](?:[a-z0-9_-]*[a-z0-9_])?"
HOST_RE = re.compile(rf"^{_LABEL}(?:\.{_LABEL})+$")
LOOKALIKE_TOKENS = {"plus", "mod", "gb", "hack", "hacks", "free", "download", "apk", "unofficial", "clone"}
_SLD = {"co", "com", "net", "org", "gov", "ac", "edu"}


def clean_domain(raw: str) -> str | None:
    """Normalise a map domain. Returns None for junk (single labels, service records, bad chars)."""
    d = raw.split("#", 1)[0].strip().lower().rstrip(".")
    for p in ("*.", "."):
        if d.startswith(p):
            d = d[len(p):]
    return d if HOST_RE.match(d) and not d.endswith(".local") else None


def registrable_label(domain: str) -> str:
    parts = domain.split(".")
    if len(parts) >= 3 and parts[-2] in _SLD:
        return parts[-3]
    return parts[-2] if len(parts) >= 2 else parts[0]


def is_lookalike(app: str, domain: str) -> bool:
    """Heuristic: label contains the app key plus a 'plus/mod/gb/...' token, e.g. whatsapp-plus.info."""
    label = registrable_label(domain)
    if app not in label or label == app:
        return False
    return bool(LOOKALIKE_TOKENS & set(re.split(r"[-_0-9]+", label)))


@dataclass(frozen=True)
class Hit:
    matched: str            # the map entry that matched (longest suffix)
    kind: str               # unique | shared | sdk | platform | lookalike
    owners: tuple[str, ...]
    weight: float
    label: str | None = None  # SDK label, if kind == sdk
    category: str | None = None


class MapDB:
    def __init__(self, apps_meta: dict | None = None):
        meta = apps_meta or {}
        self.platform: set[str] = set(meta.get("platform", []))
        self.apps_meta: dict[str, dict] = meta.get("apps", {})
        self.rows: list[dict] = []
        self._listed: dict[str, set[str]] = {}       # domain -> every app key that lists it
        self._flagged: dict[str, set[str]] = {}      # domain -> apps for which it is a lookalike
        self.sdk: dict[str, tuple[str, str]] = {}    # domain -> (category, label)
        self.skipped = 0
        self.learned: dict[str, str] = {}   # on-device overlay: domain -> app. Corroborates only, never identifies an app.
        self._owners: dict[str, tuple[str, ...]] | None = None

    # ---- loading
    @classmethod
    def load(cls, csv_paths: list[str | Path], apps_json: str | Path | None = None,
             sdk_csv: str | Path | None = None) -> "MapDB":
        meta = json.loads(Path(apps_json).read_text()) if apps_json else {}
        db = cls(meta)
        for p in csv_paths:
            with open(p, newline="", encoding="utf-8") as f:
                for row in csv.DictReader(f):
                    db.add(row["app"], row["domain"], row.get("source", ""), row.get("license", ""))
        if sdk_csv:
            with open(sdk_csv, newline="", encoding="utf-8") as f:
                for row in csv.DictReader(f):
                    d = clean_domain(row["domain"])
                    if d:
                        db.sdk[d] = (row["category"], row["label"])
        return db

    def add(self, app: str, domain: str, source: str = "", license: str = "") -> bool:
        d = clean_domain(domain)
        app = app.strip()
        if not d or not app:
            self.skipped += 1
            return False
        self.rows.append({"app": app, "domain": d, "source": source, "license": license})
        self._listed.setdefault(d, set()).add(app)
        if is_lookalike(app, d):
            self._flagged.setdefault(d, set()).add(app)
        self._owners = None
        return True

    # ---- ownership
    def owners(self, domain: str) -> tuple[str, ...]:
        if self._owners is None:
            self._owners = {}
            for d, apps in self._listed.items():
                good = {a for a in apps if a not in self._flagged.get(d, ())}
                specific = {a for a in good if a not in self.platform}
                self._owners[d] = tuple(sorted(specific))
        return self._owners.get(domain, ())

    def is_flagged(self, domain: str) -> bool:
        return domain in self._flagged

    def weight(self, domain: str) -> float:
        if domain in self.sdk:
            return 0.0
        o = self.owners(domain)
        return 1.0 / len(o) if o else 0.0

    def apps(self) -> set[str]:
        return {r["app"] for r in self.rows if r["app"] not in self.platform}

    def unique_domains(self, app: str) -> list[str]:
        return sorted(d for d, a in self._listed.items()
                      if d not in self.sdk and self.owners(d) == (app,))

    def shared_domains(self, app: str) -> list[str]:
        return sorted(d for d in self._listed if d not in self.sdk
                      and app in self.owners(d) and len(self.owners(d)) > 1)

    def platform_only_domains(self) -> list[str]:
        return sorted(d for d in self._listed if d not in self.sdk and not self.owners(d)
                      and d not in self._flagged)

    def lookalike_domains(self) -> list[str]:
        return sorted(d for d in self._flagged if not self.owners(d))

    # ---- lookup (longest-suffix; at equal length SDK entries win)
    def lookup(self, host: str) -> Hit | None:
        labels = host.lower().rstrip(".").split(".")
        for i in range(len(labels) - 1):
            cand = ".".join(labels[i:])
            if cand in self.sdk:
                cat, label = self.sdk[cand]
                return Hit(cand, "sdk", (), 0.0, label, cat)
            if cand in self.learned and cand not in self._listed:
                return Hit(cand, "learned", (self.learned[cand],), 0.0)
            if cand in self._listed:
                o = self.owners(cand)
                if o:
                    return Hit(cand, "unique" if len(o) == 1 else "shared", o, 1.0 / len(o))
                kind = "lookalike" if cand in self._flagged else "platform"
                return Hit(cand, kind, (), 0.0)
        return None

    def display_name(self, app: str) -> str:
        return self.apps_meta.get(app, {}).get("name", app)
