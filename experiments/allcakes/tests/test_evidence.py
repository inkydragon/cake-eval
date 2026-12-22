import unittest
from pathlib import Path

from analysis.evidence import raw, stages


class Evidence(unittest.TestCase):
    def test_missing(self):
        base = dict(
            path="a/b@1",
            name="a/b",
            version="1",
            outcome="no_tests",
            stages=[dict(name="test", record={}, status="not_run", steps=[])],
        )
        self.assertIsNone(stages(base)["tests"])
        self.assertIsNone(stages(base)["test_ms"])
        self.assertEqual(stages(dict(base, tests=dict(total=0)))["tests"], 0)

    def test_recovery(self):
        self.assertEqual(
            str(raw(Path("."), "batches/043/recovered", 2)),
            "batches/043/report/raw/targets/2",
        )
