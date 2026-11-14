import json
import tempfile
import unittest
from pathlib import Path

from tracelight import reviews as rv

URL = "https://example.com/privacy"
EVIDENCE_URL = "https://regulator.example/decision"
POLICY = "We may share your information with advertising partners for “targeted advertising”.  We collect your precise location when you use the app."
DECISION = "The authority fined Example Inc. 10 million euros for failing to give users a way to refuse tracking."


def make_cache(d, extra=None):
    d = Path(d)
    import hashlib
    pages = {URL: POLICY, EVIDENCE_URL: DECISION, **(extra or {})}
    index = {}
    for u, t in pages.items():
        (d / f"{hashlib.sha1(u.encode()).hexdigest()[:16]}.txt").write_text(t)
        index[u] = {"ok": True, "retrieved": "2026-11-05", "chars": len(t)}
    (d / "index.json").write_text(json.dumps(index))
    return rv.Cache(d)


def review(**over):
    r = {"id": "ex", "name": "Example", "reviewed": "2026-11-05", "policy": {"url": URL, "last_updated": None},
         "checked": {"label_tracking": "read the policy", "sensitive_data": "read the policy", "fine_or_breach": "searched the FTC and EU decisions"},
         "signals": [
             {"code": "label_tracking", "points": 10, "label": "Shares data for targeted advertising",
              "evidence": [{"kind": "policy", "url": URL, "retrieved": "2026-11-05", "quote": "share your information with advertising partners for \"targeted advertising\""}]},
             {"code": "sensitive_data", "points": 10, "label": "Precise location",
              "evidence": [{"kind": "policy", "url": URL, "retrieved": "2026-11-05", "quote": "We collect your precise location when you use the app."}]},
             {"code": "fine_or_breach_recent", "points": 15, "label": "Regulator fine",
              "evidence": [{"kind": "regulator", "url": EVIDENCE_URL, "retrieved": "2026-11-05", "quote": "fined Example Inc. 10 million euros for failing to give users a way to refuse tracking"}]}],
         "verdict": "x", "findings": ["x"], "sources": [{"title": "t", "url": URL}]}
    r.update(over)
    return r


class Reviews(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.cache = make_cache(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_valid_review_passes_and_scores_with_the_rubric(self):
        r = review()
        self.assertEqual(rv.validate(r, self.cache), [])
        s = rv.score(r)
        self.assertEqual((s["score"], s["grade"]), (65, "C"))

    def test_typography_does_not_matter_but_words_do(self):
        self.assertTrue(rv.quote_in('for "targeted advertising".', POLICY))                 # curly quotes in the page
        self.assertFalse(rv.quote_in("We may share your information with advertising partners and sell it", POLICY))
        self.assertFalse(rv.quote_in("short", POLICY))                                       # too short to mean anything
        self.assertFalse(rv.quote_in("We may share ... advertising partners for targeted", POLICY))   # no ellipses

    def test_a_made_up_quote_is_refused(self):
        r = review()
        r["signals"][0]["evidence"][0]["quote"] = "We sell your location to data brokers every single day."
        self.assertTrue(any("not found word for word" in p for p in rv.validate(r, self.cache)))

    def test_evidence_from_a_page_we_never_fetched_is_refused(self):
        r = review()
        r["signals"][2]["evidence"][0]["url"] = "https://news.example/story"
        self.assertTrue(any("not in the cache" in p for p in rv.validate(r, self.cache)))

    def test_rubric_rules_are_enforced(self):
        r = review()
        r["signals"][1]["points"] = 20
        self.assertTrue(any("not allowed by the rubric" in p for p in rv.validate(r, self.cache)))
        r2 = review(signals=[{"code": "nope", "points": 5, "label": "x", "evidence": []}])
        self.assertTrue(any("unknown signal" in p for p in rv.validate(r2, self.cache)))

    def test_every_signal_needs_evidence_a_date_and_a_checked_group(self):
        r = review()
        r["signals"][0]["evidence"] = []
        self.assertTrue(any("no evidence" in p for p in rv.validate(r, self.cache)))
        r = review()
        del r["signals"][0]["evidence"][0]["retrieved"]
        self.assertTrue(any("retrieved date" in p for p in rv.validate(r, self.cache)))
        r = review()
        del r["checked"]["label_tracking"]
        self.assertTrue(any("not listed under 'checked'" in p for p in rv.validate(r, self.cache)))

    def test_checked_groups_need_a_note(self):
        r = review()
        r["checked"]["inadequate_transfer"] = "  "
        self.assertTrue(any("needs a note" in p for p in rv.validate(r, self.cache)))

    def test_coverage_and_provisional(self):
        s = rv.score(review())
        self.assertEqual(s["coverage"]["checked"], ["label_tracking", "sensitive_data", "fine_or_breach"])
        self.assertIn("ad_sdk", s["coverage"]["not_checked"])
        self.assertIn("says_vs_does", s["coverage"]["not_checked"])
        self.assertTrue(s["provisional"])                                                   # never a full grade on partial evidence
        full = review(checked={g: "checked" for g in rv.GROUP_NAMES})
        self.assertFalse(rv.score(full)["provisional"])

    def test_missing_fields_are_reported(self):
        self.assertTrue(any("missing field" in p for p in rv.validate({"id": "x"}, self.cache)))


if __name__ == "__main__":
    unittest.main()
