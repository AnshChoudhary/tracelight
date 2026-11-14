import csv
import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("ingest_blocklist", ROOT / "scripts" / "ingest_blocklist.py")
ing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ing)

META = {"sources": {
    "good": {"license": "MIT", "include": True, "url": "u", "holder": "h"},
    "attrib": {"license": "CC BY 4.0", "include": True, "url": "u", "holder": "h", "attribution_required": True},
    "sharealike": {"license": "CC BY-SA 4.0", "include": False, "reason": "share-alike", "url": "u"},
    "noncommercial": {"license": "CC BY-NC-SA 4.0", "include": False, "reason": "nc", "url": "u"},
}}

HOSTS = """# Title: x
# Date: 01 January 2030 00:00:00 (UTC)
127.0.0.1 localhost
# Start good
0.0.0.0 ads.one.example
0.0.0.0 tracker.two.example # trailing comment
0.0.0.0 google.com
# End good
# Start attrib
0.0.0.0 pixel.three.example
0.0.0.0 ads.one.example
# End attrib
# Start sharealike
0.0.0.0 sa.example
# End sharealike
# Start noncommercial
0.0.0.0 nc.example
# End noncommercial
# Start mystery
0.0.0.0 who.knows.example
# End mystery
"""


class Ingest(unittest.TestCase):
    def setUp(self):
        self.rows, self.stats, self.unknown, self.date = ing.compute(HOSTS, META, {"google.com"})

    def test_only_permitted_sources_are_copied(self):
        self.assertEqual(set(self.rows), {"ads.one.example", "tracker.two.example", "pixel.three.example"})
        self.assertEqual(self.rows["pixel.three.example"], ("attrib", "CC BY 4.0"))

    def test_excluded_and_unknown_sources_never_leak(self):
        for banned in ("sa.example", "nc.example", "who.knows.example"):
            self.assertNotIn(banned, self.rows)
        self.assertEqual(self.unknown, ["mystery"])          # reported, not silently included

    def test_first_source_wins_and_never_block_is_applied(self):
        self.assertEqual(self.rows["ads.one.example"][0], "good")
        self.assertNotIn("google.com", self.rows)
        self.assertEqual(self.stats["good"], (3, 2, 1, True))
        self.assertEqual(self.date, "01 January 2030 00:00:00 (UTC)")


class Shipped(unittest.TestCase):
    def test_every_included_source_has_an_allowed_licence(self):
        meta = json.loads((ROOT / "data" / "blocklist_sources.json").read_text())["sources"]
        for name, info in meta.items():
            if info["include"]:
                self.assertIn(info["license"], {"MIT", "CC0-1.0", "CC BY 3.0", "CC BY 4.0"}, name)
            else:
                self.assertTrue(info.get("reason"), f"{name} is excluded without a recorded reason")
        for must_exclude in ("KADhosts", "mvps.org", "someonewhocares.org", "yoyo.org"):
            self.assertFalse(meta[must_exclude]["include"], must_exclude)

    def test_shipped_blocklist_is_licensed_credited_and_sane(self):
        rows = list(csv.DictReader(open(ROOT / "data" / "blocklist.csv", newline="")))
        self.assertGreater(len(rows), 10000)
        domains = {r["domain"] for r in rows}
        self.assertEqual(len(domains), len(rows))                                     # no duplicates
        for must in ("doubleclick.net", "google-analytics.com"):                      # the big trackers must be in
            self.assertIn(must, domains)
        for core in ("apple.com", "icloud.com", "google.com", "whatsapp.net", "amazonaws.com"):
            self.assertNotIn(core, domains)
        notices = (ROOT / "docs" / "NOTICES.md").read_text()
        for src in {r["source"].split(":", 1)[1] for r in rows}:
            self.assertIn(f"[{src}]", notices)

    def test_licence_guard_rejects_a_share_alike_blocklist_row(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "scripts").mkdir(); (root / "data").mkdir(); (root / "docs").mkdir()
            import shutil
            shutil.copy(ROOT / "scripts" / "check_licenses.py", root / "scripts")
            shutil.copy(ROOT / "data" / "blocklist_sources.json", root / "data")
            (root / "docs" / "NOTICES.md").write_text("[adaway.org]")
            (root / "data" / "blocklist.csv").write_text("domain,source,license\nx.example,StevenBlack/hosts:KADhosts,CC BY-SA 4.0\n")
            r = subprocess.run([sys.executable, str(root / "scripts" / "check_licenses.py")], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn("KADhosts", r.stdout)                  # rejected: a source that is not an included one
        self.assertIn("CC BY-SA 4.0", r.stdout)              # and rejected by licence


if __name__ == "__main__":
    unittest.main()
