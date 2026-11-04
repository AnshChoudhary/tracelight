import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class Golden(unittest.TestCase):
    def test_swift_golden_files_are_up_to_date(self):
        """The Swift tests check the Swift port against these files; they must come from the current Python."""
        r = subprocess.run([sys.executable, str(ROOT / "scripts" / "make_golden.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + "\nrun: python3 scripts/make_golden.py")


if __name__ == "__main__":
    unittest.main()
