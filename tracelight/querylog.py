"""Read DNS query logs. Accepts AdGuard Home querylog.json lines and our normalised JSONL."""
from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path


@dataclass(frozen=True)
class Query:
    ts: float
    client: str
    domain: str
    blocked: bool | None = None


def _ts(v) -> float:
    if isinstance(v, (int, float)):
        return float(v)
    s = str(v).replace("Z", "+00:00")
    # AdGuard emits nanosecond fractions; datetime accepts at most 6 digits
    if "." in s:
        head, rest = s.split(".", 1)
        frac = ""
        i = 0
        while i < len(rest) and rest[i].isdigit():
            i += 1
        frac, tz = rest[:i][:6], rest[i:]
        s = f"{head}.{frac}{tz}"
    return datetime.fromisoformat(s).timestamp()


def parse_line(obj: dict) -> Query | None:
    domain = obj.get("domain") or obj.get("QH")
    ts = obj.get("ts", obj.get("T"))
    if not domain or ts is None:
        return None
    client = obj.get("client") or obj.get("IP") or "unknown"
    blocked = obj.get("blocked")
    if blocked is None and isinstance(obj.get("Result"), dict):
        blocked = bool(obj["Result"].get("IsFiltered"))
    return Query(_ts(ts), str(client), str(domain).lower().rstrip("."), blocked)


def load_queries(path: str | Path) -> list[Query]:
    out = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            q = parse_line(json.loads(line))
            if q:
                out.append(q)
    return out
