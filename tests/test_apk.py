import csv
import tempfile
import unittest
from pathlib import Path

from tracelight import apk
from tests.helpers import make_apk, make_dex


class ApkTests(unittest.TestCase):
    STRINGS = ["Lcom/google/firebase/analytics/FirebaseAnalytics;", "Lcom/facebook/ads/AdView;", "Lcom/example/Main;",
               "https://api.example.com/v1/login", "ws://not-http.example.org", "cdn.example.net",
               "com.example.app", "androidx.core.app", "plain text", "https://graph.facebook.com/v12/"]

    def test_dex_strings_roundtrip(self):
        self.assertEqual(apk.dex_strings(make_dex(self.STRINGS)), self.STRINGS)

    def test_extract_hosts_and_sdks(self):
        with tempfile.TemporaryDirectory() as d:
            p = make_apk(Path(d) / "a.apk", self.STRINGS, manifest=b"\x00h\x00t\x00t\x00p\x00s\x00:\x00/\x00/\x00m\x00a\x00n\x00i\x00.\x00t\x00e\x00s\x00t\x00.\x00c\x00o\x00m\x00")
            res = apk.extract(p, apk.load_sdk_prefixes(Path(__file__).resolve().parent.parent / "data" / "sdk_prefixes.json"))
        self.assertIn("api.example.com", res["domains"])
        self.assertIn("graph.facebook.com", res["domains"])
        self.assertIn("cdn.example.net", res["domains"])
        self.assertIn("mani.test.com", res["domains"])                 # UTF-16 manifest string
        self.assertNotIn("com.example.app", res["domains"])            # reverse-DNS package, not a host
        self.assertNotIn("androidx.core.app", res["domains"])
        self.assertEqual(set(res["sdks"]), {"com/google/firebase/analytics", "com/facebook/ads"})

    def test_rows_format(self):
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / "o.csv"
            apk.write_rows(out, apk.to_rows("com.x", ["a.com"]))
            rows = list(csv.DictReader(open(out)))
        self.assertEqual(rows, [{"app": "com.x", "domain": "a.com", "source": "apk-static", "license": "own"}])
        self.assertEqual(list(rows[0]), ["app", "domain", "source", "license"])

    def test_not_a_dex(self):
        with self.assertRaises(ValueError):
            apk.dex_strings(b"nope" * 40)


if __name__ == "__main__":
    unittest.main()
