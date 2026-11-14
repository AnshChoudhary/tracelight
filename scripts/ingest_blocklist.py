#!/usr/bin/env python3
"""Build data/blocklist.csv and docs/NOTICES.md from a snapshot of the StevenBlack/hosts unified list.

    curl -o /tmp/hosts https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts
    python3 scripts/ingest_blocklist.py /tmp/hosts

The unified list is a merge of third-party sources with different licences. Only the sources marked include=true in
data/blocklist_sources.json are copied (the file records the licence and the reason for each decision). The snapshot is
copied in; the app never fetches it live. Entries equal to a domain in data/never_block.txt (core platform services) are dropped.
"""
import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tracelight.mapdb import clean_domain                # noqa: E402

LINE = re.compile(r"^(?:0\.0\.0\.0|127\.0\.0\.1)\s+(\S+)")


def sections(text: str) -> dict[str, list[str]]:
    out: dict[str, list[str]] = {}
    cur = None
    for raw in text.splitlines():
        if raw.startswith("# Start "):
            cur = raw[len("# Start "):].strip(); out[cur] = []; continue
        if raw.startswith("# End "):
            cur = None; continue
        if cur is None or raw.startswith("#"):
            continue
        m = LINE.match(raw)
        if m:
            out[cur].append(m.group(1))
    return out


def compute(text: str, meta: dict, never: set[str]):
    """Returns (rows {domain: (source, licence)}, stats {source: (entries, kept, dropped, included)}, unknown sources, date)."""
    date = next((l.split(":", 1)[1].strip() for l in text.splitlines()[:12] if l.startswith("# Date:")), "unknown")
    secs = sections(text)
    unknown = sorted(set(secs) - set(meta["sources"]))
    rows: dict[str, tuple[str, str]] = {}
    stats = {}
    for name, hosts in secs.items():
        info = meta["sources"].get(name)
        included = bool(info and info["include"])
        kept = dropped = 0
        if included:
            for h in hosts:
                d = clean_domain(h)
                if not d or d in ("localhost.localdomain", "local", "broadcasthost"):
                    continue
                if d in never:                       # never block a core platform domain as a whole
                    dropped += 1
                    continue
                if d not in rows:                    # first source wins
                    rows[d] = (name, info["license"])
                    kept += 1
        stats[name] = (len(hosts), kept, dropped, included)
    return rows, stats, unknown, date


def load_never() -> set[str]:
    return {l.strip().lower() for l in (ROOT / "data" / "never_block.txt").read_text().splitlines() if l.strip() and not l.startswith("#")}


def main(path: str) -> int:
    meta = json.loads((ROOT / "data" / "blocklist_sources.json").read_text())
    text = Path(path).read_text(encoding="utf-8", errors="replace")
    rows, stats, unknown, date = compute(text, meta, load_never())
    if unknown:
        print("NEW SOURCES not in data/blocklist_sources.json (excluded until a human records their licence):", ", ".join(unknown))

    out = ROOT / "data" / "blocklist.csv"
    with open(out, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["domain", "source", "license"])
        for d in sorted(rows):
            w.writerow([d, f"StevenBlack/hosts:{rows[d][0]}", rows[d][1]])

    lines = ["# Third-party notices", "",
             "Tracelight's ad and tracker blocklist is a copy of selected sources from the "
             f"[StevenBlack/hosts](https://github.com/StevenBlack/hosts) unified list, snapshot of {date}. "
             "It is bundled with the app and never fetched at runtime. Only the sources below were copied; "
             "others in that list were left out because of their licences (see `data/blocklist_sources.json`).", "",
             "| Source | Licence | Holder | Domains used |", "|---|---|---|---|"]
    for name, (total, kept, dropped, inc) in stats.items():
        info = meta["sources"].get(name)
        if inc:
            lines.append(f"| [{name}]({info['url']}) | {info['license']} | {info['holder']} | {kept} |")
    lines += ["", "MIT-licensed sources: the copyright notices of the respective authors apply and the MIT permission notice is "
              "reproduced here by reference to each project's LICENSE file. CC BY sources are credited above as required.", ""]
    (ROOT / "docs" / "NOTICES.md").write_text("\n".join(lines))

    print(f"snapshot {date}: {sum(s[0] for s in stats.values())} entries in {len(stats)} sources; {len(rows)} unique domains kept")
    for name, (total, kept, dropped, inc) in stats.items():
        print(f"  {name:22} {'USED    ' if inc else 'EXCLUDED'} {total:6} entries, {kept:6} kept, {dropped:3} dropped (never-block list)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
