import json
import tempfile
import unittest
from pathlib import Path

from tracelight import evaluate, learn, privacy_report as pr
from tracelight.mapdb import MapDB
from tracelight.matcher import Matcher
from tests.helpers import q
from tests.test_holdout import data_dir
from tests.test_privacy_report import META2, rec, write


def base():
    db = MapDB({"platform": ["google"], "apps": {"alpha": {"name": "Alpha", "ios_bundle": "com.alpha.ios"}}})
    db.add("alpha", "alpha.com", "t", "MIT")
    db.sdk["ads.net"] = ("ads", "Ads")
    return db


def cap(*rows):
    return pr.load(write(list(rows)))


NOON = "com.noon.buyerapp"


class Keys(unittest.TestCase):
    def test_derive_key(self):
        self.assertEqual(learn.derive_key("com.noon.buyerapp", set()), "noon")
        self.assertEqual(learn.derive_key("com.google.Gmail", {"google"}), "gmail")        # platform namespace taken
        self.assertEqual(learn.derive_key("co.hinge.mobile.ios", set()), "hinge")
        self.assertEqual(learn.derive_key("com.noon.buyerapp", {"noon", "buyerapp"}), "com_noon_buyerapp")

    def test_hint_matching(self):
        h = learn.hints_for("com.mobilefootie.fotmobpro", "mobilefootie")
        self.assertTrue(learn.matches_hint("api.fotmob.com", h))      # label 'fotmob' is inside hint 'fotmobpro'
        self.assertFalse(learn.matches_hint("cdn.zoho.com", h))


class Learning(unittest.TestCase):
    def run_learn(self, recs, cid="c1", state=None, db=None):
        return learn.learn([(cid, recs)], db or base(), state)

    def test_registers_unknown_app_and_splits_confirmed_from_candidates(self):
        st = self.run_learn(cap(rec(NOON, "api.noon.com"), rec(NOON, "cdn.nooncdn.com"), rec(NOON, "x.freshchat.com")))
        self.assertEqual(list(st["apps"]), ["noon"])
        self.assertTrue(st["apps"]["noon"]["provisional"] and st["apps"]["noon"]["name_needs_review"])
        got = {r["domain"]: learn.status(r) for r in st["rows"].values()}
        self.assertEqual(got, {"noon.com": "confirmed", "nooncdn.com": "confirmed", "freshchat.com": "candidate"})

    def test_ignored_traffic(self):
        st = self.run_learn(cap(
            rec(NOON, "api.noon.com", context="site.com"),                       # web context
            rec(NOON, "ads.noon-track.com", domainType=1, domainOwner="X"),      # Apple-labelled tracker
            rec(NOON, "1.2.3.4", domainClassification=2),                        # raw IP
            rec(NOON, "d1.cloudfront.net"), rec(NOON, "s3.amazonaws.com"),       # generic infrastructure
            rec(NOON, "ads.net"),                                                # already an SDK in the map
            rec(NOON, "api.alpha.com"),                                          # already owned by another app
            rec(NOON, "nonapp.noon.com", initiatedType="NonAppInitiated"),
            rec("com.google.chrome.ios", "x.com"), rec("com.apple.Maps", "gsp.apple.com")))
        self.assertEqual(list(st["apps"]), ["noon"])                             # browsers and Apple system apps skipped
        self.assertEqual(st["rows"], {})

    def test_domain_contacted_by_two_apps_is_not_a_fingerprint(self):
        st = self.run_learn(cap(rec(NOON, "api.shared-sdk.io"), rec("com.other.app", "api.shared-sdk.io"), rec(NOON, "api.noon.com")))
        self.assertEqual({r["domain"] for r in st["rows"].values() if r["app"] == "noon"}, {"noon.com"})

    def test_mapped_bundle_is_left_to_propose(self):
        st = self.run_learn(cap(rec("com.alpha.ios", "new.alpha-new.com")))
        self.assertEqual((st["apps"], st["rows"]), ({}, {}))

    def test_idempotent_per_capture_and_second_capture_confirms_candidate(self):
        recs = cap(rec(NOON, "x.zoho.com"))
        st = self.run_learn(recs, "c1")
        st = self.run_learn(recs, "c1", st)                                      # same capture again: no double count
        self.assertEqual(st["rows"]["noon|zoho.com"]["captures"], ["c1"])
        self.assertEqual(learn.status(st["rows"]["noon|zoho.com"]), "candidate")
        st = self.run_learn(recs, "c2", st)                                      # seen in a second, separate capture
        self.assertEqual(learn.status(st["rows"]["noon|zoho.com"]), "confirmed")

    def test_augment_uses_confirmed_only_and_detects_the_app(self):
        st = self.run_learn(cap(rec(NOON, "api.noon.com"), rec(NOON, "x.freshchat.com")))
        db = learn.augment(base(), st)
        self.assertEqual([d.key for d in Matcher(db).match([q("api.noon.com")])], ["noon"])
        self.assertEqual(Matcher(db).match([q("x.freshchat.com")]), [])           # candidate never matches
        self.assertEqual(db.apps_meta["noon"]["ios_bundle"], NOON)

    def test_state_roundtrip_and_summary(self):
        st = self.run_learn(cap(rec(NOON, "api.noon.com"), rec(NOON, "x.zoho.com"), rec("com.empty.thing", "1.2.3.4", domainClassification=2)))
        with tempfile.TemporaryDirectory() as d:
            learn.save_state(st, Path(d) / "s" / "state.json")
            again = learn.load_state(Path(d) / "s" / "state.json")
        s = learn.summary(again)
        self.assertEqual((s["apps"], s["confirmed"], s["candidate"]), (2, 1, 1))
        self.assertEqual(s["no_domains"], ["empty"])

    def test_publish_is_explicit_and_confirmed_only(self):
        st = self.run_learn(cap(rec(NOON, "api.noon.com"), rec(NOON, "x.zoho.com"), rec("com.hinge.mobile", "api.hinge.co")))
        with tempfile.TemporaryDirectory() as d:
            dd = data_dir(d)
            self.assertEqual(learn.publish(st, ["noon"], dd), (1, 1))
            apps = json.loads((dd / "apps.json").read_text())["apps"]
            rows = (dd / "device_capture_ios.csv").read_text()
            with self.assertRaises(KeyError):
                learn.publish(st, ["nope"], dd)
        self.assertIn("noon", apps); self.assertNotIn("hinge", apps)             # only the named app is published
        self.assertIn("noon,noon.com", rows); self.assertNotIn("zoho", rows); self.assertNotIn("hinge", rows)


class HoldoutWithLearning(unittest.TestCase):
    def test_unknown_app_in_train_is_detected_in_test(self):
        with tempfile.TemporaryDirectory() as d:
            dd = data_dir(d)
            train = cap(rec("com.gamma.ios", "api.gamma.com", "2026-11-04T10:00:00+04:00"))
            test = cap(rec("com.gamma.ios", "img.gamma.com", "2026-11-05T10:00:00+04:00"))
            res = evaluate.holdout(dd, train, test)
        self.assertEqual(res["baseline"]["missed"], ["gamma"])        # base map has never heard of gamma
        self.assertEqual(res["trained"]["missed"], [])
        self.assertEqual((res["learned_apps"], res["learned_apps_also_in_test"]), (1, 1))
        self.assertIn("Learned 1 previously unknown apps", evaluate.render_holdout(res))


if __name__ == "__main__":
    unittest.main()
