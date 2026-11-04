"""Android APK domain extractor (static analysis, like Exodus Privacy).

Reads every classes*.dex string table plus raw resource/manifest bytes, pulls out hostnames and
URLs, and spots known SDK package prefixes. Emits rows in v0_map.csv format with source=apk-static.
Static analysis does not prove a domain is contacted or a tracker is active.
"""
from __future__ import annotations

import csv
import json
import re
import struct
import zipfile
from pathlib import Path

from .mapdb import clean_domain

URL_RE = re.compile(rb"https?://([A-Za-z0-9._-]+)", re.I)
HOST_RE = re.compile(rb"(?<![A-Za-z0-9._/-])((?:[a-z0-9-]+\.)+(?:com|net|org|io|co|app|ai|ae|in|me|tv|cc|us|uk|de|fr|eu|info|biz|xyz|dev|cloud|link|ly))(?![A-Za-z0-9-])", re.I)
RDNS_PREFIX = ("com.", "org.", "net.", "io.", "android.", "androidx.", "kotlin.", "java.", "javax.", "dalvik.", "sun.")
SOURCE = "apk-static"
LICENSE = "own"


def dex_strings(data: bytes) -> list[str]:
    """Parse the string table of a DEX file."""
    if data[:4] != b"dex\n":
        raise ValueError("not a dex file")
    size, off = struct.unpack_from("<II", data, 0x38)
    out = []
    for i in range(size):
        (p,) = struct.unpack_from("<I", data, off + 4 * i)
        # skip the uleb128 utf16 length
        while data[p] & 0x80:
            p += 1
        p += 1
        end = data.index(b"\x00", p)
        out.append(data[p:end].decode("utf-8", errors="replace"))
    return out


def _from_strings(strings: list[str]) -> tuple[set[str], set[str]]:
    hosts, descriptors = set(), set()
    for s in strings:
        if s.startswith("L") and s.endswith(";") and "/" in s:
            descriptors.add(s[1:-1])
            continue
        blob = s.encode()
        for m in URL_RE.finditer(blob):
            hosts.add(m.group(1).decode().lower())
        if not s.lower().startswith(RDNS_PREFIX):
            for m in HOST_RE.finditer(blob):
                hosts.add(m.group(1).decode().lower())
    return hosts, descriptors


def _from_raw(data: bytes) -> set[str]:
    hosts = {m.group(1).decode().lower() for m in URL_RE.finditer(data)}
    # UTF-16LE strings (binary XML / resources.arsc)
    text = data.replace(b"\x00", b"")
    hosts |= {m.group(1).decode().lower() for m in URL_RE.finditer(text)}
    return hosts


def load_sdk_prefixes(path: str | Path) -> dict[str, tuple[str, str]]:
    raw = json.loads(Path(path).read_text())
    return {k: tuple(v) for k, v in raw.items() if not k.startswith("_")}


def extract(apk_path: str | Path, sdk_prefixes: dict[str, tuple[str, str]] | None = None) -> dict:
    hosts: set[str] = set()
    descriptors: set[str] = set()
    with zipfile.ZipFile(apk_path) as z:
        for name in z.namelist():
            data = z.read(name)
            if name.endswith(".dex"):
                h, d = _from_strings(dex_strings(data))
                hosts |= h
                descriptors |= d
            elif name == "AndroidManifest.xml" or name.startswith("res/") or name == "resources.arsc":
                hosts |= _from_raw(data)
    domains = sorted(d for d in (clean_domain(h) for h in hosts) if d)
    sdks: dict[str, dict] = {}
    for prefix, (cat, label) in (sdk_prefixes or {}).items():
        if any(d == prefix or d.startswith(prefix + "/") for d in descriptors):
            sdks[prefix] = {"category": cat, "label": label}
    return {"domains": domains, "sdks": sdks}


def to_rows(app: str, domains: list[str]) -> list[dict]:
    return [{"app": app, "domain": d, "source": SOURCE, "license": LICENSE} for d in domains]


def write_rows(path: str | Path, rows: list[dict]) -> None:
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["app", "domain", "source", "license"])
        w.writeheader()
        w.writerows(rows)
