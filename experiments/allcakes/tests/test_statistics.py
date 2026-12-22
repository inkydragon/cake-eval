import tempfile
import unittest
from collections import Counter
from pathlib import Path

from analysis.statistics import daily, flat


class Statistics(unittest.TestCase):
    def test_export(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "a"
            flat(f, [dict(foo="=2"), dict(foo=-1)], ["foo"])
            self.assertEqual(
                f.read_text(encoding="utf-8-sig").splitlines(), ["foo", "'=2", "-1"]
            )

    def test_limits(self):
        rows = [
            dict(
                module=str(i),
                owner=str(i // 10),
                downloads=301,
                ms=3,
                peak=2,
                tests=2,
                outcome="passed",
            )
            for i in range(80)
        ]
        picked = daily(rows)
        self.assertEqual(len(picked), 30)
        self.assertLessEqual(
            max(Counter(rows[int(i)]["owner"] for i in picked).values()), 7
        )
