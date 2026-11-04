"""Grading rubric, exactly as BRIEF section 6. Start at 100 and subtract.

A >= 85, B 70-84, C 55-69, D 40-54, F < 40. We rate risk; we never call an app safe.
"""
from __future__ import annotations

# signal code -> allowed point deductions
SIGNALS: dict[str, tuple[int, ...]] = {
    "ad_sdk": (10,),
    "ad_sdk_many": (25,),            # more than 10 ad SDKs; replaces ad_sdk
    "label_tracking": (10,),
    "sensitive_data": (10, 11, 12, 13, 14, 15),
    "fine_or_breach_recent": (15,),
    "fine_or_breach_old": (5,),      # older than 5 years, or at the parent group
    "inadequate_transfer": (15,),
    "says_vs_does": (20,),
}


def grade(score: int) -> str:
    if score >= 85:
        return "A"
    if score >= 70:
        return "B"
    if score >= 55:
        return "C"
    if score >= 40:
        return "D"
    return "F"


def score(signals: list[dict]) -> dict:
    """signals: [{"code": ..., "points": int, "label": str}]. Returns score, grade, deductions."""
    seen: set[str] = set()
    total = 0
    for s in signals:
        code, pts = s["code"], s["points"]
        if code not in SIGNALS:
            raise ValueError(f"unknown signal {code!r}")
        if pts not in SIGNALS[code]:
            raise ValueError(f"{code}: {pts} points not allowed by rubric {SIGNALS[code]}")
        seen.add(code)
        total += pts
    if {"ad_sdk", "ad_sdk_many"} <= seen:
        raise ValueError("ad_sdk and ad_sdk_many are mutually exclusive")
    value = max(0, 100 - total)
    return {"score": value, "grade": grade(value), "deductions": signals}
