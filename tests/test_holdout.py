import json
import tempfile
import unittest
from pathlib import Path

from tracelight import evaluate, privacy_report as pr
from tests.test_privacy_report import rec, write

APPS = {"platform": [], "apps": {
    "alpha": {"name": "Alpha", "android_package": None, "ios_bundle": "com.alpha.ios", "first_party_hints": ["alpha"]},
    "beta": {"name": "Beta", "android_package": None, "ios_bundle": "com.beta.ios", "first_party_hints": ["beta"]}}}


def data_dir(d):
    d = Path(d)
    (d / "apps.json").write_text(json.dumps(APPS))
    (d / "v0_map.csv").write_text("app,domain,source,license\nbeta,beta.com,s,MIT\n")        # alpha not in the map at all
    (d / "seed_extra.csv").write_text("app,domain,source,license\n")
    (d / "shared_sdk_domains.csv").write_text("domain,category,label,source,license\n")
    return d


class Holdout(unittest.TestCase):
    def test_training_on_one_capture_makes_an_app_detectable_in_another(self):
        with tempfile.TemporaryDirectory() as d:
            dd = data_dir(d)
            train = pr.load(write([rec("com.alpha.ios", "api.alpha-svc.alpha.com", "2026-11-04T10:00:00+04:00")]))
            test = pr.load(write([rec("com.alpha.ios", "img.alpha.com", "2026-11-05T10:00:00+04:00"),
                                  rec("com.beta.ios", "api.beta.com", "2026-11-05T11:00:00+04:00")]))
            res = evaluate.holdout(dd, train, test)
        self.assertEqual(res["baseline"]["missed"], ["alpha"])          # map has never heard of alpha
        self.assertEqual(res["trained"]["missed"], [])                  # learned alpha.com from the train capture
        self.assertEqual(res["mapped_apps_only_in_test"], ["beta"])
        self.assertIn("trained on the train capture", evaluate.render_holdout(res))

    def test_train_and_test_are_not_the_same_data(self):
        # an app only in the test capture must not be helped by training
        with tempfile.TemporaryDirectory() as d:
            dd = data_dir(d)
            train = pr.load(write([rec("com.beta.ios", "x.beta.com")]))
            test = pr.load(write([rec("com.alpha.ios", "img.alpha.com")]))
            res = evaluate.holdout(dd, train, test)
        self.assertEqual(res["trained"]["missed"], ["alpha"])


class Summary(unittest.TestCase):
    def test_summarize(self):
        rs = pr.load(write([rec("com.alpha.ios", "a.alpha.com"), rec("com.google.chrome.ios", "x.com", context="s.com"),
                            rec("com.private.thing", "1.2.3.4", domainClassification=2),
                            rec("com.alpha.ios", "t.ads.com", domainType=1, domainOwner="Ad")]))
        r = pr.summarize(rs, APPS)
        self.assertEqual(r["mapped_apps"], ["alpha"])
        self.assertEqual(r["unmapped_apps"], 2)
        self.assertEqual(r["hostnames_per_mapped_app"], {"alpha": 2})
        self.assertAlmostEqual(r["raw_ip_share"], 0.25)
        self.assertEqual(r["browsers"], ["com.google.chrome.ios"])
        self.assertNotIn("com.private.thing", json.dumps(r))             # unmapped apps are counted, never named


if __name__ == "__main__":
    unittest.main()
