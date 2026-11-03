"""Export AdGuard Home's querylog.json to normalised JSONL (ts, client, domain, qtype, blocked)."""
from __future__ import annotations

import json
from pathlib import Path

from .querylog import parse_line


def export(src: str | Path, dst: str | Path) -> int:
    n = 0
    with open(src, encoding="utf-8") as f, open(dst, "w", encoding="utf-8") as out:
        for line in f:
            line = line.strip()
            if not line:
                continue
            raw = json.loads(line)
            q = parse_line(raw)
            if q is None:
                continue
            out.write(json.dumps({"ts": q.ts, "client": q.client, "domain": q.domain,
                                  "qtype": raw.get("QT", "A"), "blocked": bool(q.blocked)}) + "\n")
            n += 1
    return n
