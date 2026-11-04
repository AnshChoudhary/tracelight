import unittest

from tracelight.matcher import Matcher
from tests.helpers import q, tiny_db


class MatcherTests(unittest.TestCase):
    def setUp(self):
        self.m = Matcher(tiny_db())

    def keys(self, qs):
        return [d.key for d in self.m.match(qs)]

    def test_unique_domain_hit(self):
        det = self.m.match([q("api.alpha.com")])
        self.assertEqual([d.key for d in det], ["alpha"])
        self.assertAlmostEqual(det[0].confidence, 0.8)
        self.assertEqual(det[0].android_package, "com.alpha")
        self.assertEqual(det[0].evidence[0]["kind"], "unique")

    def test_two_unique_domains_raise_confidence(self):
        det = self.m.match([q("alpha.com", 0), q("alpha-cdn.net", 1)])
        self.assertGreater(det[0].confidence, 0.95)

    def test_shared_only_no_hit(self):
        self.assertEqual(self.keys([q("pair.com", 0), q("pair2.com", 1), q("pair.com", 2)]), [])

    def test_platform_only_no_hit(self):
        self.assertEqual(self.keys([q("www.google.com"), q("gstatic.com", 1)]), [])

    def test_lookalike_only_no_hit(self):
        self.assertEqual(self.keys([q("alpha-plus.info"), q("x.alpha-plus.info", 1)]), [])

    def test_sdk_only_no_hit_but_recorded_as_evidence(self):
        self.assertEqual(self.keys([q("api.tracker.io")]), [])
        det = self.m.match([q("alpha.com", 0), q("api.tracker.io", 1)])
        self.assertEqual(det[0].trackers_seen[0]["label"], "Tracker")

    def test_co_occurrence_raises_confidence_of_identified_app_only(self):
        alone = self.m.match([q("alpha.com", 0)])[0].confidence
        both = self.m.match([q("alpha.com", 0), q("pair.com", 1), q("pair2.com", 2)])
        self.assertEqual([d.key for d in both], ["alpha"])      # beta not reported from shared domains
        self.assertGreater(both[0].confidence, alone)
        self.assertEqual({e["kind"] for e in both[0].evidence}, {"unique", "shared"})

    def test_shared_domain_outside_window_does_not_corroborate(self):
        det = self.m.match([q("alpha.com", 0), q("pair.com", 500)])
        self.assertEqual(len(det[0].evidence), 1)
        self.assertEqual(self.keys([q("pair.com", 500)]), [])

    def test_windows_counted(self):
        det = self.m.match([q("alpha.com", 0), q("alpha.com", 200), q("alpha.com", 400)])
        self.assertEqual(det[0].windows, 3)
        self.assertEqual(det[0].evidence[0]["count"], 3)

    def test_clients_are_separate(self):
        det = self.m.match([q("alpha.com", 0, "a"), q("beta.com", 1, "b")])
        self.assertEqual(sorted(d.key for d in det), ["alpha", "beta"])

    def test_min_confidence_threshold(self):
        strict = Matcher(tiny_db(), min_confidence=0.9)
        self.assertEqual([d.key for d in strict.match([q("alpha.com")])], [])

    def test_never_reports_from_shared_or_platform_even_with_many_queries(self):
        qs = [q(d, i) for i, d in enumerate(["pair.com", "pair2.com", "google.com", "gstatic.com"] * 10)]
        self.assertEqual(self.keys(qs), [])


if __name__ == "__main__":
    unittest.main()
