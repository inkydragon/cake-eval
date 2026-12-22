import unittest

from analysis.dependencies import depth


class Graph(unittest.TestCase):
    def test_longest(self):
        edges = [{"from": 0, "to": 1}, {"from": 1, "to": 2}, {"from": 0, "to": 2}]
        self.assertEqual(depth([], edges, 0), 2)
        self.assertIsNone(depth([], edges + [{"from": 2, "to": 0}], 0))
