import csv
import json
import tempfile
import unittest
from pathlib import Path

from tracelight import evaluate, privacy_report as pr
from tracelight.mapdb import MapDB
from tests.helpers import META

META2 = {"platform": ["google"], "apps": {
    "alpha": {"name": "Alpha", "android_package": None, "ios_bundle": "com.alpha.ios", "first_party_hints": ["alpha"]},
    "beta": {"name": "Beta", "android_package": None, "ios_bundle": "com.beta.ios"}}}


def rec(bundle, domain, t="2026-11-04T10:00:00.000+04:00", **kw):
    r = {"type": "networkActivity", "bundleID": bundle, "domain": domain, "timeStamp": t, "firstTimeStamp": t,
         "initiatedType": "AppInitiated", "context": "", "domainType": 2, "domainClassification": 1,
         "domainOwner": "", "hits": 1}
    r.update(kw)
    return r


def write(rows):
    f = tempfile.NamedTemporaryFile("w", suffix=".ndjson", delete=False)
    for r in rows:
        f.write(json.dumps(r) + "\n")
    f.write(json.dumps({"type": "access", "accessor": {"identifier": "x"}}) + "\n")   # ignored record type
    f.close()
    return f.name


class PrivacyReport(unittest.TestCase):
    def test_load_skips_non_network_and_flags(self):
        p = write([rec("com.alpha.ios", "API.Alpha.com."), rec("com.google.chrome.ios", "x.com", context="news.com"),
                   rec("com.alpha.ios", "1.2.3.4", domainClassification=2)])
        rs = pr.load(p)
        self.assertEqual(len(rs), 3)
        self.assertEqual(rs[0].domain, "api.alpha.com")
        self.assertTrue(rs[1].web)
        self.assertTrue(rs[2].raw_ip)
        qs, src = pr.to_queries(rs)
        self.assertEqual(len(qs), 2)       # raw-IP record invisible to DNS

    def test_browser_is_web_even_without_context(self):
        self.assertTrue(pr.load(write([rec("com.google.chrome.ios", "a.com")]))[0].web)

    def test_propose_splits_first_party_review_trackers_and_skips_web(self):
        rows = [rec("com.alpha.ios", "api.alpha.com"), rec("com.alpha.ios", "d111.cloudfront.net"),
                rec("com.alpha.ios", "ads.net", domainType=1, domainOwner="AdCo"),
                rec("com.alpha.ios", "alpha-web.com", context="somesite.com"),
                rec("com.alpha.ios", "nonapp.alpha.com", initiatedType="NonAppInitiated"),
                rec("com.unknown.app", "unknown.com"),
                rec("com.google.chrome.ios", "fb.com", domainType=1, domainOwner="Facebook", context="news.com")]
        res = pr.propose(pr.load(write(rows)), META2)
        self.assertEqual([(r["app"], r["domain"]) for r in res["first_party"]], [("alpha", "alpha.com")])
        self.assertEqual([r["domain"] for r in res["review"]], ["d111.cloudfront.net"])
        self.assertEqual(res["trackers"], {"ads.net": "AdCo"})          # web-context tracker hit is not imported
        self.assertTrue(all(r["license"] == "own" for r in res["first_party"]))

    def test_tracker_that_is_an_app_domain_is_not_imported(self):
        rows = [rec("com.alpha.ios", "www.facebook.com", domainType=1, domainOwner="Facebook, Inc.")]
        res = pr.propose(pr.load(write(rows)), META2, is_app_domain=lambda h: h.endswith("facebook.com"))
        self.assertEqual(res["trackers"], {})

    def test_apply_is_idempotent_and_never_applies_review_rows(self):
        proposal = {"first_party": [{"app": "alpha", "domain": "alpha.com", "source": pr.SOURCE, "license": "own"}],
                    "review": [{"app": "alpha", "domain": "cdn.net", "source": pr.SOURCE, "license": "own"}],
                    "trackers": {"ads.net": "AdCo"}}
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "shared_sdk_domains.csv").write_text("domain,category,label,source,license\nold.io,ads,Old,x,own\n")
            self.assertEqual(pr.apply(proposal, d), (1, 1))
            self.assertEqual(pr.apply(proposal, d), (1, 0))
            fp = list(csv.DictReader(open(Path(d) / "device_capture_ios.csv")))
            sdk = list(csv.DictReader(open(Path(d) / "shared_sdk_domains.csv")))
        self.assertEqual([r["domain"] for r in fp], ["alpha.com"])
        self.assertEqual(sorted(r["domain"] for r in sdk), ["ads.net", "old.io"])

    def test_real_eval_scores_recall_and_web_false_positive(self):
        db = MapDB(META2)
        for a, d in [("alpha", "alpha.com"), ("beta", "beta.com")]:
            db.add(a, d, "t", "MIT")
        rows = [rec("com.alpha.ios", "api.alpha.com", "2026-11-04T10:00:00+04:00"),
                rec("com.google.chrome.ios", "beta.com", "2026-11-04T11:00:00+04:00", context="news.com")]
        res = evaluate.score_privacy_report(db, pr.load(write(rows)))
        self.assertTrue(res["recall"][1]["alpha"]["detected"])
        self.assertNotIn("beta", res["recall"][1])                      # beta never ran as an app
        self.assertEqual(res["causes"][1], {"web page / browser": 1})   # beta detected only via the browser
        self.assertEqual((res["tp"][1], res["fp"][1]), (1, 1))
        self.assertIn("browser / web view", [f["from"][0] for f in res["false"]])


class CoOwner(unittest.TestCase):
    """A known app seen contacting a domain the map gives to a different app: the domain becomes shared."""
    def lookup(self):
        db = MapDB({"platform": [], "apps": {"facebook": {"ios_bundle": "com.fb"}, "instagram": {"ios_bundle": "com.ig"},
                                              "whatsapp": {"ios_bundle": "com.wa", "family": "wa"}, "whatsapp_business": {"ios_bundle": "com.wab", "family": "wa"}}})
        db.add("facebook", "fbcdn.net", "t", "MIT"); db.add("whatsapp", "whatsapp.net", "t", "MIT")
        db.sdk["tracker.example"] = ("ads", "T")
        return db

    def rows(self, recs):
        db = self.lookup()
        return pr.co_owner_rows(pr.load(write(recs)), {"apps": db.apps_meta}, db.lookup)

    def test_other_app_contacting_a_unique_domain_becomes_a_co_owner(self):
        self.assertEqual(self.rows([rec("com.ig", "scontent.fbcdn.net")]),
                         [{"app": "instagram", "domain": "fbcdn.net", "source": pr.SOURCE, "license": "own"}])

    def test_not_for_the_owner_the_same_family_web_traffic_trackers_or_unknown_apps(self):
        self.assertEqual(self.rows([rec("com.fb", "x.fbcdn.net")]), [])                                    # the owner itself
        self.assertEqual(self.rows([rec("com.wab", "g.whatsapp.net")]), [])                                # same family (WhatsApp Business)
        self.assertEqual(self.rows([rec("com.ig", "x.fbcdn.net", context="site.com")]), [])                # a web page, not the app
        self.assertEqual(self.rows([rec("com.ig", "x.fbcdn.net", initiatedType="NonAppInitiated")]), [])   # not initiated by the app
        self.assertEqual(self.rows([rec("com.ig", "a.tracker.example")]), [])                              # SDK hosts are skipped already
        self.assertEqual(self.rows([rec("com.unknown", "x.fbcdn.net")]), [])                               # app we cannot name

    def test_applied_rows_make_the_domain_shared_so_it_no_longer_identifies_the_owner(self):
        from tracelight.matcher import Matcher
        from tests.helpers import q
        db = self.lookup()
        self.assertEqual([d.key for d in Matcher(db).match([q("x.fbcdn.net", 0)])], ["facebook"])          # before: Instagram traffic looks like Facebook
        for r in self.rows([rec("com.ig", "x.fbcdn.net")]):
            db.add(r["app"], r["domain"], "t", "own")
        self.assertEqual(Matcher(db).match([q("x.fbcdn.net", 0)]), [])                                      # after: shared, identifies nobody alone


class MinUnique(unittest.TestCase):
    def test_min_unique_requires_two_distinct_domains(self):
        from tracelight.matcher import Matcher
        from tests.helpers import q, tiny_db
        one = [q("alpha.com", 0)]
        two = [q("alpha.com", 0), q("alpha-cdn.net", 1)]
        strict = Matcher(tiny_db(), min_unique=2)
        self.assertEqual(strict.match(one), [])
        self.assertEqual([d.key for d in strict.match(two)], ["alpha"])


if __name__ == "__main__":
    unittest.main()
