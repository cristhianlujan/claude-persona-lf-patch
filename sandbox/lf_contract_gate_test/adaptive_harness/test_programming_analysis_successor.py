"""Cross-component source-only regression: existing skill successor + common report.
No business data, no production effects, no synthetic judgment.
"""
import importlib.util
import sys
import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[3]
SKILL=ROOT/"skills/programming_analysis"
sys.path[:0]=[str(SKILL/"evals"),str(SKILL/"runtime")]
from test_evolution_candidate import Evolution

class CrossComponent(unittest.TestCase):
    def test_common_report_and_no_authority_on_failure(self):
        case=Evolution("test_no_checkout_and_no_false_judgment")
        case.setUp()
        try:
            out=case.run_candidate()
            self.assertEqual(out["validation_report"]["verdict"],"FAIL")
            self.assertEqual(out["validation_report"]["domains_not_run"],[])
            self.assertEqual(out["judge_step_70"],"NOT_INVOKED")
            self.assertFalse(out["effect_authority"])
        finally:
            case.doCleanups()
    def test_source_regressions(self):
        suite=unittest.defaultTestLoader.loadTestsFromTestCase(Evolution)
        result=unittest.TestResult()
        suite.run(result)
        self.assertEqual(result.testsRun,12)
        self.assertTrue(result.wasSuccessful(),str(result.failures)+str(result.errors))

if __name__=="__main__":
    unittest.main()
