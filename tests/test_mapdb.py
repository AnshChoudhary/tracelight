import csv
import tempfile
import unittest
from pathlib import Path

from tracelight.mapdb import MapDB, clean_domain, is_lookalike
from tests.helpers import tiny_db


class CleanTests(unittest.TestCase):
    def test_clean_domain(self):
        self.assertEqual(clean_domain("Example.COM."), "example.com")
        self.assertEqual(clean_domain("nicegram.app # https://github.com/x/1"), "nicegram.app")
        self.assertEqual(clean_domain("*.foo.org"), "foo.org")
        self.assertIsNone(clean_domain("youtube"))                      # single label
        self.assertIsNone(clean_domain("_spotify-connect._tcp.local"))  # service record

    def test_lookalike(self):
        self.assertTrue(is_lookalike("whatsapp", "whatsapp-plus.info"))
        self.assertFalse(is_lookalike("whatsapp", "whatsapp.com"))
        self.assertFalse(is_lookalike("whatsapp", "wa.me"))


class OwnershipTests(unittest.TestCase):
    def setUp(self):
        self.db = tiny_db()

    def test_unique_and_weights(self):
        self.assertEqual(self.db.owners("alpha.com"), ("alpha",))
        self.assertEqual(self.db.weight("alpha.com"), 1.0)
        self.assertEqual(self.db.owners("pair.com"), ("alpha", "beta"))
        self.assertEqual(self.db.weight("pair.com"), 0.5)

    def test_platform_never_owns(self):
        self.assertEqual(self.db.owners("google.com"), ())
        self.assertEqual(self.db.weight("google.com"), 0.0)
        self.assertEqual(self.db.lookup("www.google.com").kind, "platform")

    def test_specific_app_beats_platform(self):
        self.assertEqual(self.db.owners("alpha-cdn.net"), ("alpha",))

    def test_lookalike_flagged_and_owns_nothing(self):
        self.assertTrue(self.db.is_flagged("alpha-plus.info"))
        self.assertEqual(self.db.lookup("alpha-plus.info").kind, "lookalike")
        self.assertNotIn("alpha-plus.info", self.db.unique_domains("alpha"))

    def test_sdk_beats_owner_and_has_zero_weight(self):
        self.db.add("alpha", "alpha.com", "t", "MIT")
        self.db.sdk["graph.alpha.com"] = ("ads", "Alpha SDK")
        hit = self.db.lookup("x.graph.alpha.com")
        self.assertEqual((hit.kind, hit.weight), ("sdk", 0.0))
        self.assertEqual(self.db.lookup("api.alpha.com").kind, "unique")

    def test_suffix_match(self):
        self.assertEqual(self.db.lookup("a.b.beta.com").matched, "beta.com")
        self.assertIsNone(self.db.lookup("unrelated.org"))
        self.assertIsNone(self.db.lookup("localhost"))

    def test_load_csv_skips_junk(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "m.csv"
            p.write_text("app,domain,source,license\nx,x.com,s,MIT\nx,bare,s,MIT\n")
            db = MapDB.load([p])
        self.assertEqual(len(db.rows), 1)
        self.assertEqual(db.skipped, 1)

    def test_real_seed_loads(self):
        from tracelight.cli import load_db
        db = load_db(use_learned=False)
        self.assertGreater(len(db.rows), 9000)
        # platform giants never identify an app
        self.assertEqual(db.owners("apple.com"), ())
        self.assertEqual(db.lookup("whatsapp-plus.info").kind, "lookalike")
        self.assertEqual(db.lookup("media.whatsapp.net").owners, ("whatsapp",))
        # youtube.com is listed by google and youtube: the specific app owns it
        self.assertEqual(db.owners("youtube.com"), ("youtube",))
        # Facebook SDK host must not identify Facebook
        self.assertEqual(db.lookup("graph.facebook.com").kind, "sdk")


if __name__ == "__main__":
    unittest.main()
