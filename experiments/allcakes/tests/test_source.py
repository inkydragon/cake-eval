import tempfile
import unittest
import zipfile
from pathlib import Path

from analysis.archives import valid
from analysis.source import scan


class Reader(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.f = Path(d.name) / "sample.zip"

    def test_invalid(self):
        self.f.write_bytes(b"zip")
        self.assertFalse(valid(self.f, "0" * 64))
        with self.assertRaises(zipfile.BadZipFile):
            scan(self.f)

    def test_parent(self):
        with zipfile.ZipFile(self.f, "w") as z:
            z.writestr("../moon.pkg", "")
        with self.assertRaisesRegex(ValueError, "unsafe_path"):
            scan(self.f)

    def test_counts(self):
        with zipfile.ZipFile(self.f, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("x.mbt", '// fn\nlet s="fn"\nfn a() {}\ntest "a" {}')
            z.writestr("x_test.mbt", 'test "b" {}')
            z.writestr("huge.mbt", "x" * (8 * 1024**2 + 1))
        a = scan(self.f)
        self.assertEqual(
            (
                a["features"]["fn"],
                a["counts"]["inline"],
                a["counts"]["test_lines"],
                a["counts"]["skipped"],
            ),
            (1, 1, 1, 1),
        )
