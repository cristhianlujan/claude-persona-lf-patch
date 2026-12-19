import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parents[1]))
from transversal_assets.professional_quality.comparison import calculate, evidence


class Comparison(unittest.TestCase):
    def setUp(self):
        self.batch = json.loads((ROOT / "experiment/evidence.json").read_text())

    def test_reconstruct(self):
        cases = json.loads((ROOT / "experiment/cases.json").read_text())
        for i, version in enumerate("AB", 1):
            rows = [r for r in self.batch if r["row_id"] == i]
            raw = (ROOT / f"experiment/{version}.json").read_bytes()
            first = rows[0]
            self.assertEqual(rows, evidence(raw, cases, first["actual"]["module"],
                                           first["actual"]["revision"], i, first["executed_at"]))
            self.assertEqual(sum(r["comparison_passed"] for r in rows), 2)

    def test_all_errors_before_resolution(self):
        called = []
        result = calculate(self.batch, lambda *_: [{"ok": False}], called.append)
        self.assertEqual(called, [])
        self.assertEqual(len(result["validation"]["failures"]), 16)
        self.assertIsNone(result["calculation"])

    def simulate(self, pinned):
        def read(sql, args):
            if len(args) == 1:
                return [{"ok": True}]
            return [{"d": {"package_digest": "p", "occurrence": {"execution_id": "E"},
                           "status": "VIOLATION"}, "replay": "REPLAYABLE_REFERENCES"}]
        return calculate(self.batch, read, lambda _: ("node", "time", {},
                         {"execution_id": "E"}, [{"fixture": True}], pinned))

    def test_drift(self):
        self.assertEqual(self.simulate("other")["validation"]["verdict"], "FAIL")

    def test_violation_preserved(self):
        result = self.simulate("p")
        self.assertEqual(result["validation"]["verdict"], "PASS")
        self.assertEqual(result["calculation"]["status"], "VIOLATION")
        self.assertFalse(result["effect_authority"])


if __name__ == "__main__":
    unittest.main()
