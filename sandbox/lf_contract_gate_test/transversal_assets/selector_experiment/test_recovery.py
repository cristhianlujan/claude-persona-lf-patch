from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from recovery import recovery, run, scenarios


class RecoveryTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.result = run()
        cls.cases = {c["id"]: c for c, _ in scenarios()}

    def test_exact_probability(self):
        # Research can cover both. If it fails, three points cannot buy C + H.
        # C first: on success choose H, on failure choose D. Cannot buy all three.
        row = self.result["grid"]["stable"]["CHD-7-7"]
        self.assertAlmostEqual(row["E"][0], (1 - .4) * .65 + .4 * .9)
        self.assertAlmostEqual(row["D"][0], .65)

    def test_recovery_available(self):
        seen = []
        def observe(k):
            seen.append(k)
            return "" if len(seen) == 1 else "x"
        path = recovery(self.cases["PD-7-7"], set("PD"), {}, observe)
        self.assertEqual(path, ["P", "D"])
        self.assertEqual(seen, path)

    def test_no_unselected_outcomes(self):
        self.assertEqual(recovery(self.cases["PD-4-7"], set("PD"),
                                  {"P": (7, 18), "D": (17, 18)}, {"D": ""}.__getitem__), ["D"])

    def test_invalid_history(self):
        with self.assertRaises(ValueError):
            recovery(self.cases["SV-3-7"], set("SV"), {"S": (2, 1)}, lambda _: "x")

    def test_drift_counterexample(self):
        for regime, expected in (("stable", .9), ("drift", .4)):
            self.assertEqual(self.result["grid"][regime]["PD-4-7"]["E"][0], expected)

    def test_no_method_mandate(self):
        self.assertEqual(self.result["known"]["sin-brecha"]["actions"], [])
        self.assertEqual(self.result["known"]["sin-presupuesto"]["actions"], [])

    def test_context_count(self):
        for grid in self.result["grid"].values():
            self.assertEqual(len(grid), 20)


if __name__ == "__main__":
    unittest.main()
