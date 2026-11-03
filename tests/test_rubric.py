import json
import unittest
from pathlib import Path

from tracelight import rubric

FIX = json.loads((Path(__file__).resolve().parent.parent / "data" / "fixtures.json").read_text())["apps"]


class GradeBoundaries(unittest.TestCase):
    def test_boundaries(self):
        cases = {100: "A", 85: "A", 84: "B", 70: "B", 69: "C", 55: "C", 54: "D", 40: "D", 39: "F", 0: "F"}
        for s, g in cases.items():
            self.assertEqual(rubric.grade(s), g, s)


class Scoring(unittest.TestCase):
    def test_no_signals_is_100(self):
        self.assertEqual(rubric.score([])["score"], 100)

    def test_floor_at_zero(self):
        sigs = [{"code": "says_vs_does", "points": 20, "label": ""}] * 6
        self.assertEqual(rubric.score(sigs)["score"], 0)

    def test_rejects_unknown_or_out_of_range(self):
        with self.assertRaises(ValueError):
            rubric.score([{"code": "nope", "points": 5, "label": ""}])
        with self.assertRaises(ValueError):
            rubric.score([{"code": "sensitive_data", "points": 16, "label": ""}])

    def test_ad_sdk_tiers_exclusive(self):
        with self.assertRaises(ValueError):
            rubric.score([{"code": "ad_sdk", "points": 10, "label": ""}, {"code": "ad_sdk_many", "points": 25, "label": ""}])


class Fixtures(unittest.TestCase):
    """BRIEF section 7: grades and scores must match exactly."""
    EXPECTED = {"careem": ("B", 75), "talabat": ("C", 65), "whatsapp": ("C", 60),
                "truecaller": ("D", 50), "tiktok": ("D", 45)}

    def test_five_fixtures_match_brief(self):
        self.assertEqual(set(FIX), set(self.EXPECTED))
        for key, (g, s) in self.EXPECTED.items():
            r = rubric.score(FIX[key]["signals"])
            self.assertEqual((r["grade"], r["score"]), (g, s), key)
            self.assertEqual((FIX[key]["expected"]["grade"], FIX[key]["expected"]["score"]), (g, s), key)


if __name__ == "__main__":
    unittest.main()
