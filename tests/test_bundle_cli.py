import json
import tempfile
import unittest
from pathlib import Path

from tracelight import cli, mapbundle
from tests.test_holdout import data_dir


class Bundle(unittest.TestCase):
    def build(self, version="1.0.0"):
        with tempfile.TemporaryDirectory() as d:
            return mapbundle.build(data_dir(d), version)

    def test_build_is_deterministic_and_verifies(self):
        a, b = self.build(), self.build()
        self.assertEqual(a["sha256"], b["sha256"])
        self.assertEqual(mapbundle.verify(a), [])
        self.assertNotEqual(self.build("1.0.1")["sha256"], a["sha256"])

    def test_tampering_is_detected(self):
        b = self.build()
        b["rows"].append(["alpha", "evil.com", "x", "own"])
        self.assertTrue(any("hash mismatch" in p for p in mapbundle.verify(b)))

    def test_licence_and_banned_sources_are_refused_even_with_a_valid_hash(self):
        b = self.build()
        b["rows"].append(["alpha", "x.com", "duckduckgo ddg_android.json", "CC BY-NC-SA"])
        b.pop("sha256")
        import hashlib
        b["sha256"] = hashlib.sha256(mapbundle._canonical(b)).hexdigest()
        problems = mapbundle.verify(b)
        self.assertTrue(any("licence" in p for p in problems) and any("banned" in p for p in problems), problems)

    def test_no_downgrade(self):
        b = self.build("2026.11.05")
        self.assertEqual(mapbundle.verify(b, installed_version="2026.11.04"), [])
        self.assertTrue(mapbundle.verify(b, installed_version="2026.11.05"))
        self.assertTrue(mapbundle.verify(b, installed_version="2026.12.01"))

    def test_diff(self):
        old = self.build()
        new = json.loads(json.dumps(old))
        new["rows"].append(["beta", "new.com", "s", "own"])
        new["apps"]["apps"]["gamma"] = {}
        self.assertEqual(mapbundle.diff(old, new)["rows_added"], 1)
        self.assertEqual(mapbundle.diff(old, new)["apps_added"], ["gamma"])

    def test_real_data_builds_and_verifies(self):
        b = mapbundle.build(Path(__file__).resolve().parent.parent / "data", "9.9.9")
        self.assertEqual(mapbundle.verify(b), [])
        self.assertGreater(len(b["rows"]), 9000)


class SelfTrainCli(unittest.TestCase):
    def test_selftrain_end_to_end_then_reject(self):
        T0 = 1_790_000_000.0
        lines = []
        for i in range(8):
            t = T0 + (i % 2) * 86400 + i * 300
            for k, h in enumerate(["media.whatsapp.net", "wa.me", "api.freshwhatsapp-edge.io"]):
                lines.append(json.dumps({"ts": t + k, "client": "p", "domain": h}))
        with tempfile.TemporaryDirectory() as d:
            log, state = Path(d) / "q.jsonl", Path(d) / "st.json"
            log.write_text("\n".join(lines))
            self.assertEqual(cli.main(["selftrain", str(log), "--state", str(state)]), 0)
            self.assertEqual(json.loads(state.read_text())["learned"], {"freshwhatsapp-edge.io": "whatsapp"})
            self.assertEqual(cli.main(["selftrain-reject", "x.freshwhatsapp-edge.io", "--state", str(state)]), 0)
            st = json.loads(state.read_text())
            self.assertEqual((st["learned"], st["rejected"]), ({}, ["freshwhatsapp-edge.io"]))


if __name__ == "__main__":
    unittest.main()
