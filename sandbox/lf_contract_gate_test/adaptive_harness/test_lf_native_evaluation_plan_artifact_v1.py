"""Focal contract test; all catalog/evaluation fixtures are explicitly non-native."""
import copy
import hashlib
import json
import sys
import unittest
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / "transversal_assets"
sys.path.insert(0, str(ASSETS / "sandbox_construction"))
sys.path.insert(0, str(ASSETS / "capability_selector"))
from test_sandbox_native_judge_consumer_v1 import fixture, judgment_fixture, composition_fixture
from native_evaluation_plan_check import check_composition, digest
from native_evaluation_consumer import prepare_judgment
from lf_native_evaluation_plan_artifact_v1 import freeze_plan, restore_plan, PIN_CONTENT_MAX_BYTES


def freeze(x):
    return freeze_plan(**{k: x[k] for k in ("context", "needs", "obligations", "discovery", "material", "decision")})


def restore(a, discovery, execution):
    return restore_plan(content_utf8=a["content_utf8"], content_sha256=a["content_sha256"],
                        execution_id=execution, pinned_discovery=discovery)


class PlanArtifact(unittest.TestCase):
    def test_exact_roundtrip_variable_criteria(self):
        for n in (1, 3, 6, 12):
            x = fixture(n)
            a = freeze(x)
            p = restore(a, fixture(n, "PINNED")["discovery"], x["context"]["execution_id"])
            self.assertEqual(check_composition(**p)["plan"], check_composition(**x)["plan"])
            self.assertEqual(a["plan_sha256"], check_composition(**p)["plan_sha256"])
            self.assertFalse(a["effect_authority"])
            self.assertLessEqual(len(a["content_utf8"].encode()), PIN_CONTENT_MAX_BYTES)
            self.assertNotIn('"records"', a["content_utf8"])
            print("PLAN_ARTIFACT_BYTES", n, len(a["content_utf8"].encode()))

    def test_actual_published_judge_handoff(self):
        x = fixture()
        a = freeze(x)
        j = judgment_fixture()
        p = restore(a, j["pinned_composition_inputs"]["discovery"], x["context"]["execution_id"])
        sources = {}
        for row in p["material"]:
            for c in row["criteria"]:
                sources[c["source_ref"]] = "definition fixture"
                sources.update({k: "method fixture" for k in c["methods"]})
                sources.update({k: "evidence fixture" for k in c["required_evidence"]})
        t = prepare_judgment(p, j["trusted_output"], j["trusted_evidence"], sources)
        self.assertEqual(t["phase"], "JUDGE_PINNED_PLAN")
        self.assertEqual(t["input"]["plan_sha256"], a["plan_sha256"])

    def test_no_current_as_historical(self):
        x = fixture()
        with self.assertRaises(ValueError):
            restore(freeze(x), x["discovery"], x["context"]["execution_id"])

    def test_wrong_execution_and_digest(self):
        x = fixture(); a = freeze(x); d = fixture(mode="PINNED")["discovery"]
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_PLAN_DRIFT"):
            restore(a, d, "WRONG")
        a["content_utf8"] += " "
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_CONTENT_DRIFT"):
            restore(a, d, x["context"]["execution_id"])

    def test_material_drift_and_coverage(self):
        x = fixture()
        a = freeze(x)
        p = fixture(mode="PINNED")
        row = p["discovery"][0]["source"]["records"][0]["evaluation_material"]
        row["criteria"][0]["source_ref"] = "different"
        row["material_sha256"] = digest(row["criteria"])
        with self.assertRaises(ValueError):
            restore(a, p["discovery"], x["context"]["execution_id"])
        x["decision"]["criteria"].pop()
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_COMPOSITION_BLOCKED"):
            freeze(x)

    def test_existing_size_bound_no_truncation(self):
        x = fixture()
        x["decision"]["rationale"] = "a" * (PIN_CONTENT_MAX_BYTES + 1)
        with self.assertRaisesRegex(ValueError, "PLAN_ARTIFACT_REQUIRES_LARGER_AUTHORIZED_CARRIER"):
            freeze(x)


if __name__ == "__main__":
    unittest.main(verbosity=2)
