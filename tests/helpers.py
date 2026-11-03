import struct
import zipfile
from pathlib import Path

from tracelight.mapdb import MapDB
from tracelight.querylog import Query

META = {"platform": ["google"], "apps": {"alpha": {"name": "Alpha", "android_package": "com.alpha", "ios_bundle": "com.alpha.ios"}}}


def tiny_db() -> MapDB:
    """alpha: unique alpha.com, shared pair.com (alpha+beta), shared pair2.com (alpha+beta)
    beta: unique beta.com. google (platform): google.com, plus.google.com shared with alpha-less.
    sdk: tracker.io. lookalike: alpha-plus.info listed under alpha."""
    db = MapDB(META)
    for app, dom in [("alpha", "alpha.com"), ("alpha", "pair.com"), ("beta", "pair.com"),
                     ("alpha", "pair2.com"), ("beta", "pair2.com"), ("beta", "beta.com"),
                     ("google", "google.com"), ("google", "gstatic.com"), ("alpha", "alpha-plus.info"),
                     ("alpha", "alpha-cdn.net"), ("google", "alpha-cdn.net")]:
        db.add(app, dom, "test", "MIT")
    db.sdk["tracker.io"] = ("ads", "Tracker")
    return db


def q(domain: str, t: float = 0.0, client: str = "c1", blocked: bool = False) -> Query:
    return Query(t, client, domain, blocked)


def make_dex(strings: list[str]) -> bytes:
    """Minimal DEX: header + string_ids + string_data. Enough for dex_strings()."""
    header_size = 0x70
    n = len(strings)
    ids_off = header_size
    data_off = ids_off + 4 * n
    body = bytearray()
    offs = []
    for s in strings:
        offs.append(data_off + len(body))
        b = s.encode()
        body += bytes([len(s)]) + b + b"\x00"   # uleb128 length (<128), mutf8, NUL
    head = bytearray(header_size)
    head[0:8] = b"dex\n035\x00"
    struct.pack_into("<II", head, 0x38, n, ids_off)
    return bytes(head) + b"".join(struct.pack("<I", o) for o in offs) + bytes(body)


def make_apk(path: Path, dex_strings: list[str], manifest: bytes = b"") -> Path:
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("classes.dex", make_dex(dex_strings))
        if manifest:
            z.writestr("AndroidManifest.xml", manifest)
    return path
