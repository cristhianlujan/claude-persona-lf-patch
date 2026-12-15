"""Source-only checks for the Creator development plan, not runtime attestation."""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
PLAN = ROOT / "sandbox/lf_contract_gate_test/profile_creator_development/plan.v1.json"

class CreatorDevelopmentPlanTests(unittest.TestCase):
    def test_stage_chain_and_scope(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        self.assertEqual(plan["scope"], "PUBLIC_SOURCE_SANDBOX_NON_EFFECT")
        self.assertEqual(plan["cost_mode"], "ZERO_COST_ONLY")
        self.assertEqual(plan["status"], "CANDIDATE_NOT_ADMITTED")
        seen = set()
        for stage in plan["stages"]:
            self.assertNotIn(stage["id"], seen)
            self.assertTrue(set(stage["depends_on"]) <= seen)
            self.assertTrue(stage["acceptance"] and stage["evidence"])
            seen.add(stage["id"])
        self.assertEqual(len(seen), 8)
        self.assertNotIn("M08", seen)

    def test_existing_native_configuration_shape(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        config = plan["initial_carrier_config"]
        self.assertEqual(config["scope"], plan["scope"])
        steps = config["steps"]
        self.assertTrue(1 <= len(steps) <= 8)
        self.assertEqual(len({step["step_id"] for step in steps}), len(steps))
        for step in steps:
            self.assertRegex(step["step_id"], r"^[a-z][a-z0-9_]{1,80}$")
            self.assertEqual(step["kind"], "EVALUATE")
            self.assertFalse(step.get("allowed_paths"))
            self.assertTrue(1 <= len(step["criteria"]) <= 4)
            self.assertTrue(all(1 <= len(c) <= 100 for c in step["criteria"]))
            for source in step["source_paths"]:
                self.assertTrue((ROOT / source).is_file(), source)

    def test_transport_checkpoint_does_not_claim_durable_resume(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        checkpoint = plan["native_carrier"]["transport_preflight"]
        self.assertEqual(checkpoint["state"], "ADMISSION_OBSERVED_CONSUMPTION_PENDING")
        self.assertEqual(checkpoint["learning_state"], "CANDIDATE_NOT_REGISTERED_IN_CANONICAL_EKB")
        self.assertIn("expired offer", checkpoint["prevention"])
        self.assertIn("fresh eligible admission", checkpoint["recovery"])

if __name__ == "__main__":
    unittest.main()
