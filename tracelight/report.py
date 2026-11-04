"""Build the static report-card page: detected apps + rubric-scored fixture cards. No network."""
from __future__ import annotations

import json
from pathlib import Path

from . import rubric
from .matcher import DetectedApp

TEMPLATE = Path(__file__).resolve().parent.parent / "report" / "template.html"


def build_data(detected: list[DetectedApp], fixtures: dict) -> dict:
    cards = {}
    for key, f in fixtures["apps"].items():
        s = rubric.score(f["signals"])
        cards[key] = {**{k: f[k] for k in ("name", "pkg", "verdict", "findings", "knows", "trackers",
                                            "breaches", "says", "fixes", "sources")}, **s}
    apps = []
    for d in detected:
        row = d.to_dict()
        row["card"] = cards.get(d.key)       # None -> "review not ready yet", never a made-up grade
        apps.append(row)
    return {"apps": apps, "rubric": {k: list(v) for k, v in rubric.SIGNALS.items()},
            "fixtures": cards}


def render(data: dict, out: str | Path) -> None:
    html = TEMPLATE.read_text(encoding="utf-8")
    blob = json.dumps(data, ensure_ascii=False).replace("</", "<\\/")
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    Path(out).write_text(html.replace("/*__DATA__*/null", blob), encoding="utf-8")
