import tempfile
import unittest
from pathlib import Path

from tracelight import evaluate, privacy_report as pr
from tracelight.mapdb import MapDB
from tracelight.matcher import Matcher
from tracelight.usage import UsageStats
from tests.helpers import q, tiny_db
from tests.test_privacy_report import META2, rec, write


def stats(records, **kw):
    return UsageStats.from_records(pr.load(write(records)), **kw)


class UsageStatsTests(unittest.TestCase):
    def test_counts_apps_and_contexts_by_registrable(self):
        u = stats([rec("a", "ep2.sdk.com"), rec("b", "ep7.sdk.com"), rec("a", "ep7.sdk.com"),
                   rec("chrome", "pix.sdk.com", context="site1.com"), rec("chrome", "pix.sdk.com", context="site2.com"),
                   rec("x", "solo.example.org", initiatedType="NonAppInitiated"), rec("x", "1.2.3.4", domainClassification=2)])
        self.assertEqual((u.n_apps("sdk.com"), u.n_contexts("sdk.com")), (2, 2))
        self.assertEqual(u.n_apps("example.org"), 0)           # non-app-initiated does not count
        self.assertNotIn("1.2.3.4", u.apps)
        self.assertEqual(u.reason("x.sdk.com"), "used by several apps")

    def test_identity_merges_family_members(self):
        u = stats([rec("wa", "x.com"), rec("wa.biz", "x.com")], identity=lambda b: "whatsapp")
        self.assertEqual(u.n_apps("x.com"), 1)

    def test_save_keeps_only_cross_app_domains_and_no_sites(self):
        u = stats([rec("a", "sdk.com"), rec("b", "sdk.com"), rec("a", "mine.com"),
                   rec("chrome", "visited.com", context="s1.com"), rec("chrome", "visited.com", context="s2.com")])
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "u.csv"
            self.assertEqual(u.save(p, "test"), 1)
            text = p.read_text()
            self.assertIn("sdk.com,2,0", text)
            for private in ("mine.com", "visited.com", "s1.com"):
                self.assertNotIn(private, text)
            self.assertTrue(UsageStats.load(p).demoted("api.sdk.com"))
            self.assertFalse(UsageStats.load(p).demoted("api.other.com"))


class MatcherWithUsage(unittest.TestCase):
    def test_demoted_domain_corroborates_but_never_identifies(self):
        u = UsageStats(apps={"alpha.com": {"a", "b"}})
        m = Matcher(tiny_db(), usage=u)
        self.assertEqual(m.match([q("alpha.com", 0)]), [])                     # demoted: no longer identifies alone
        det = m.match([q("alpha-cdn.net", 0), q("api.alpha.com", 1)])          # a real unique hit + soft corroboration
        self.assertEqual([d.key for d in det], ["alpha"])
        soft = [e for e in det[0].evidence if e["kind"] == "soft"]
        self.assertEqual(soft[0]["why"], "used by several apps")
        self.assertGreater(det[0].confidence, 0.8)

    def test_no_usage_means_unchanged(self):
        self.assertEqual([d.key for d in Matcher(tiny_db()).match([q("alpha.com", 0)])], ["alpha"])

    def test_crowd_filter_drops_single_hit_apps_in_busy_windows(self):
        db = tiny_db()
        for a, d in [("gamma", "gamma.com"), ("delta", "delta.com")]:
            db.add(a, d, "t", "MIT")
        busy = [q("alpha.com", 0), q("beta.com", 1), q("gamma.com", 2), q("delta.com", 3)]
        self.assertEqual(len(Matcher(db).match(busy)), 4)
        self.assertEqual(Matcher(db, crowd_k=3).match(busy), [])
        # an app with several own domains survives
        busy2 = busy + [q("alpha-cdn.net", 4)]
        self.assertEqual([d.key for d in Matcher(db, crowd_k=3).match(busy2)], ["alpha"])


class CrossValidation(unittest.TestCase):
    def test_cv_runs_and_cross_app_weighting_removes_shared_sdk_false_positive(self):
        db = MapDB(META2)
        db.add("alpha", "alpha.com", "t", "MIT"); db.add("beta", "beta.com", "t", "MIT")
        db.add("alpha", "sdk-host.com", "t", "MIT")    # map thinks the SDK is alpha's own domain
        rows = []
        t = 0
        for bundle in ("com.alpha.ios", "com.beta.ios", "com.other1", "com.other2", "com.other3", "com.other4"):
            t += 600
            ts = f"2026-11-04T10:{t // 60 % 60:02d}:00+04:00"
            rows.append(rec(bundle, "api.alpha.com" if bundle == "com.alpha.ios" else "api.beta.com" if bundle == "com.beta.ios" else "x.com", ts))
            rows.append(rec(bundle, "t.sdk-host.com", ts))
        res = evaluate.cv_privacy_report(db, pr.load(write(rows)), {"base": None, "xapp": dict(min_apps=2, min_contexts=99)}, folds=3)
        self.assertGreater(res["base"]["fp"], res["xapp"]["fp"])
        self.assertEqual(res["xapp"]["recall_hits"], res["base"]["recall_hits"])


if __name__ == "__main__":
    unittest.main()
