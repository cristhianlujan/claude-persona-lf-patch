"""Paired stress grid and independent invariants for the synthetic experiment."""
from pathlib import Path
from itertools import product
import sys
import json
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from experiment import REG, best, cost, eligible, evaluate, experiment, plan


def grid():
    rows = []
    for budget, research, parallel, reverse in product((3, 4, 7), ("", "e"), ("", "e"), (False, True)):
        public = dict(signals="DP", budget=budget, needs="e", critical="e", forecast={"D": "e", "P": "e"})
        observed = dict(D=research, P=parallel)
        order = REG["methods"][::-1] if reverse else REG["methods"]
        pool = eligible(public, order, None)
        row = dict(budget=budget, research=bool(research), parallel=bool(parallel), reverse=reverse)
        for variant in "ABCD":
            group = (eligible(public, order, budget) if variant == "A" else
                     plan(public, pool, variant, observed.__getitem__)[0])
            row[variant] = dict(selected=sorted(group), points=cost(group),
                                solved=any(observed[k] for k in group))
        rows.append(row)
    return rows


class Checks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = {x["id"]: x for x in experiment()}

    def test_baseline_order(self):
        self.assertEqual(self.rows["autoridad"]["A"]["distinct_sets"], ["C", "H"])

    def test_optional_empty(self):
        for variant in "BCD":
            self.assertEqual(self.rows["sin-brecha"][variant]["methods"], [])

    def test_complement(self):
        for variant in "BCD":
            self.assertEqual(set(self.rows["complemento"][variant]["methods"]), {"C", "H"})

    def test_missing_verifier(self):
        for variant in "ABCD":
            self.assertNotIn("V", self.rows["verificador-ausente"][variant]["methods"])

    def test_no_hidden_feedback(self):
        for left, right in (("fuente-incompleta", "contraste"), ("cambio-de-ruta", "redundancia")):
            self.assertEqual(self.rows[left]["D"]["trace"][0]["action"],
                             self.rows[right]["D"]["trace"][0]["action"])

    def test_no_retry_budget_reset(self):
        for x in self.rows.values():
            actions = [t["action"] for t in x["D"]["trace"]]
            self.assertEqual(len(actions), len(set(actions)))
            self.assertEqual(cost(actions), x["D"]["points"])

    def test_counterexample(self):
        rows = grid()
        self.assertEqual(len(rows), 24)
        for x in rows:
            self.assertEqual(x["D"]["solved"], x["parallel"] or (x["budget"] == 7 and x["research"]))
            for v in "ABCD":
                self.assertLessEqual(x[v]["points"], x["budget"])


if __name__ == "__main__":
    unittest.main()
