from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from adaptive import Confidence, request, scenarios, outcomes


class Adaptive(unittest.TestCase):
    def setUp(self):
        self.case, self.counts = next((c, n) for c, n in scenarios() if c["id"] == "PD-4-7")
        self.state = Confidence("PD-4-7", {"P": (7, 18), "D": (17, 18)})
        self.pool = set("PD")

    def test_hidden_failure_then_recovery(self):
        self.state.record("D", False)
        self.assertEqual(self.state.route("PD-4-7", self.pool), "D")
        for _ in range(12):
            self.state.record("P", False)
        self.assertEqual(self.state.route("PD-4-7", self.pool), "E")

    def test_new_revision_forgets(self):
        self.state.record("D", True)
        self.assertEqual(self.state.route("new", self.pool), "D")
        self.assertFalse(self.state.history or self.state.ratios)

    def test_partial_history(self):
        self.assertEqual(self.state.route("PD-4-7", set("PDC")), "D")

    def test_selected_only(self):
        route, log = request("E+", self.case, self.pool, "PD-4-7", self.state, {"D": ""}.__getitem__)
        self.assertEqual((route, log), ("E", {"D": ""}))
        self.assertEqual(len(self.state.ratios), 1)

    def test_regime_edges(self):
        values = [outcomes(self.case, self.counts, "return", t, {"P": .6, "D": .6})["P"]
                  for t in (19, 20, 39, 40)]
        self.assertEqual(values, ["", "x", "x", ""])

    def test_zero_budget(self):
        _, log = request("E+", dict(self.case, budget=0), self.pool, "PD-4-7", self.state, self.fail)
        self.assertFalse(log)


if __name__ == "__main__":
    unittest.main()
