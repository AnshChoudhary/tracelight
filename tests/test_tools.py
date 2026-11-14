import json
import plistlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tracelight import adguard, evaluate, mobileconfig, report, synth
from tracelight.cli import ROOT, load_db
from tracelight.matcher import Matcher
from tracelight.querylog import load_queries, parse_line


class QueryLog(unittest.TestCase):
    def test_adguard_line(self):
        raw = {"T": "2026-11-03T10:00:00.123456789+04:00", "QH": "Graph.Facebook.com.", "QT": "A",
               "IP": "192.168.1.5", "Result": {"IsFiltered": True}}
        q = parse_line(raw)
        self.assertEqual((q.domain, q.client, q.blocked), ("graph.facebook.com", "192.168.1.5", True))
        self.assertGreater(q.ts, 1.7e9)

    def test_export_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            src, dst = Path(d) / "ql.json", Path(d) / "out.jsonl"
            src.write_text(json.dumps({"T": "2026-11-03T10:00:00Z", "QH": "a.com", "IP": "1.1.1.1", "Result": {}}) + "\n\n")
            self.assertEqual(adguard.export(src, dst), 1)
            qs = load_queries(dst)
        self.assertEqual(qs[0].domain, "a.com")
        self.assertFalse(qs[0].blocked)


class Profile(unittest.TestCase):
    def test_mobileconfig(self):
        data = mobileconfig.build("https://dns.example.com/dns-query")
        p = plistlib.loads(data)
        dns = p["PayloadContent"][0]
        self.assertEqual(dns["PayloadType"], "com.apple.dnsSettings.managed")
        self.assertEqual(dns["DNSSettings"], {"DNSProtocol": "HTTPS", "ServerURL": "https://dns.example.com/dns-query"})
        self.assertEqual(data, mobileconfig.build("https://dns.example.com/dns-query"))   # reproducible
        with self.assertRaises(ValueError):
            mobileconfig.build("http://insecure.example.com")


class EvalAndReport(unittest.TestCase):
    def test_eval_meets_target_and_is_deterministic(self):
        db = load_db(use_learned=False)
        m = Matcher(db)
        qs, ss, info = synth.generate(db, 200, 1)
        r = evaluate.score_sessions(m, qs, ss)
        self.assertGreaterEqual(r["precision"], 0.9)
        qs2, ss2, _ = synth.generate(db, 200, 1)
        self.assertEqual([(q.domain, q.ts) for q in qs], [(q.domain, q.ts) for q in qs2])
        # decoy sessions must never yield an app
        for kind, (tp, fp, fn, n) in r["by_kind"].items():
            if kind.startswith("decoy"):
                self.assertEqual(fp, 0, kind)

    def test_report_page_builds_without_network(self):
        db = load_db(use_learned=False)
        det = Matcher(db).match(load_queries(ROOT / "data" / "sample_queries.jsonl"))
        fixtures = json.loads((ROOT / "data" / "fixtures.json").read_text())
        data = report.build_data(det, fixtures)
        keys = {a["key"]: a for a in data["apps"]}
        self.assertEqual(keys["tiktok"]["card"]["grade"], "D")
        self.assertIsNone(keys["spotify"]["card"])               # detected, not reviewed: no invented grade
        self.assertNotIn("google", keys)                         # decoys absent
        self.assertNotIn("whatsapp-plus.info", json.dumps(data["apps"]))
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / "r.html"
            report.render(data, out)
            html = out.read_text()
        self.assertNotIn("/*__DATA__*/", html)
        self.assertNotIn("http://", html.replace("http://localhost", ""))   # nothing fetched from outside
        self.assertNotIn("src=\"http", html)

    def test_cli_demo_end_to_end(self):
        with tempfile.TemporaryDirectory() as d:
            r = subprocess.run([sys.executable, "-m", "tracelight.cli", "match", str(ROOT / "data" / "sample_queries.jsonl"),
                                "--report", str(Path(d) / "r.html")], cwd=ROOT, capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("TikTok", r.stdout)
            self.assertNotIn("Google", r.stdout)


class Licences(unittest.TestCase):
    def test_check_script_passes_on_repo(self):
        r = subprocess.run([sys.executable, str(ROOT / "scripts" / "check_licenses.py")], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_check_script_catches_ddg(self):
        import shutil
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "scripts").mkdir(); (root / "data").mkdir()
            shutil.copy(ROOT / "scripts" / "check_licenses.py", root / "scripts")
            (root / "data" / "bad.csv").write_text("app,domain,source,license\nx,x.com,duckduckgo ddg_android.json,CC BY-NC-SA\n")
            r = subprocess.run([sys.executable, str(root / "scripts" / "check_licenses.py")], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn("banned", r.stdout)


if __name__ == "__main__":
    unittest.main()
