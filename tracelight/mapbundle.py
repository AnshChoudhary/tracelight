"""Versioned map bundle: the unit the app downloads to update its map.

A bundle is one JSON file: apps, map rows, SDK domains, cross-app usage counts, a version and a SHA-256 of the
canonical content. The app keeps working from the bundle it shipped with; an update is only ever a newer bundle
that passes verification. Rules a client must enforce (see docs/SELF_LEARNING.md):
  * refuse a version that is not newer than the installed one (no downgrade)
  * refuse a bundle whose hash does not match, or whose licence column holds anything outside the allowlist
  * (not built yet) verify a detached signature with a key pinned in the app, using the platform's own crypto
On-device learned data is never part of a bundle and is never overwritten by one.
"""
from __future__ import annotations

import csv
import hashlib
import json
from pathlib import Path

ALLOWED_LICENSES = {"MIT", "own"}
BANNED = ("duckduckgo", "ddg", "cc by-nc", "cc-by-nc", "by-nc-sa")
FORMAT = 1


def _rows(path: Path, cols: list[str]) -> list[list[str]]:
    if not path.exists():
        return []
    with open(path, newline="", encoding="utf-8") as f:
        return sorted({tuple(r[c] for c in cols) for r in csv.DictReader(f)})


def _canonical(payload: dict) -> bytes:
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def build(data_dir: str | Path, version: str) -> dict:
    d = Path(data_dir)
    m = ["app", "domain", "source", "license"]
    rows = sorted(set(_rows(d / "v0_map.csv", m)) | set(_rows(d / "seed_extra.csv", m)) | set(_rows(d / "device_capture_ios.csv", m)))
    payload = {
        "format": FORMAT, "version": version,
        "apps": json.loads((d / "apps.json").read_text()),
        "rows": [list(r) for r in rows],
        "sdk": [list(r) for r in _rows(d / "shared_sdk_domains.csv", ["domain", "category", "label", "source", "license"])],
        "usage": [list(r) for r in _rows(d / "usage_stats.csv", ["domain", "n_apps", "n_contexts"])],
    }
    payload["sha256"] = hashlib.sha256(_canonical({k: v for k, v in payload.items() if k != "sha256"})).hexdigest()
    return payload


def write(bundle: dict, path: str | Path) -> None:
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(bundle, sort_keys=True, separators=(",", ":"), ensure_ascii=False))


def verify(bundle: dict, installed_version: str | None = None) -> list[str]:
    """Returns a list of problems; empty means the bundle is acceptable."""
    problems = []
    if bundle.get("format") != FORMAT:
        problems.append(f"unsupported format {bundle.get('format')!r}")
    want = hashlib.sha256(_canonical({k: v for k, v in bundle.items() if k != "sha256"})).hexdigest()
    if bundle.get("sha256") != want:
        problems.append("hash mismatch: the bundle was altered or corrupted")
    for kind, idx_src, idx_lic in (("rows", 2, 3), ("sdk", 3, 4)):
        for r in bundle.get(kind, []):
            if r[idx_lic] not in ALLOWED_LICENSES:
                problems.append(f"{kind}: licence {r[idx_lic]!r} not allowed ({r[0]} {r[1]})")
            if any(b in f"{r[idx_src]} {r[idx_lic]}".lower() for b in BANNED):
                problems.append(f"{kind}: banned source {r[idx_src]!r}")
            if len(problems) > 10:
                return problems
    if installed_version is not None and _vkey(bundle.get("version", "")) <= _vkey(installed_version):
        problems.append(f"version {bundle.get('version')} is not newer than installed {installed_version}")
    return problems


def _vkey(v: str):
    return tuple(int(x) if x.isdigit() else 0 for x in v.replace("-", ".").split("."))


def diff(old: dict, new: dict) -> dict:
    o, n = {tuple(r) for r in old["rows"]}, {tuple(r) for r in new["rows"]}
    apps_o, apps_n = set(old["apps"]["apps"]), set(new["apps"]["apps"])
    return {"rows_added": len(n - o), "rows_removed": len(o - n), "apps_added": sorted(apps_n - apps_o),
            "apps_removed": sorted(apps_o - apps_n),
            "sdk_added": len({tuple(r) for r in new["sdk"]} - {tuple(r) for r in old["sdk"]})}
