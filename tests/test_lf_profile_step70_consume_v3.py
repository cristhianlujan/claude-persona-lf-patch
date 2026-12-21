"""Unit tests for governed step 70 consumer: never execute a real Supabase write."""
import importlib.util
import pathlib
import unittest
import tempfile
import json
import sys
from unittest.mock import patch
from unittest.mock import patch

SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "scripts" / "lf_profile_step70_consume_v3.py"
spec = importlib.util.spec_from_file_location("step70", SCRIPT)
step70 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(step70)


def verdict():
    return {
        "verdict": "PASS_REVIEWED_CURRENT_CONTEXT", "review_mode": "CURRENT_CONTEXT_REVIEW", "reviewer_is_producer": True,
        "decision_checks": {
            k: ({"result": "not_applicable", "applicability": "ROUTER_ONLY",
                 "reason": "ACT-0001 is the only authorized runtime route; no direct counterpart exists.",
                 "source_refs": ["supabase://router/execution"]} if k == "router_direct_consistency"
                else {"result": True, "reason": "Verified against source",
                      "source_refs": ["supabase://test"]})
            for k in step70.CHECKS
        },
        "producer_independence_proven": False,
        "model_call_count": 0,
        "unsupported_claims": [],
        "blocking_codes": [],
        "source_refs": ["supabase://test"],
        "resolved_context_refs": ["supabase://context"],
        "semantic_review_receipt_ref": "github://current-review",
        "router_direct_consistency": "NOT_TESTED",
        "counterfactual_result": "PASS",
    }


class Step70Tests(unittest.TestCase):
    def test_complete_v3_verdict(self):
        step70.check_verdict(verdict())

    def test_missing_one_of_twelve_checks_blocks(self):
        v = verdict()
        del v["decision_checks"]["counterfactual_trajectory"]
        with self.assertRaisesRegex(ValueError, "Exactly 12"):
            step70.check_verdict(v)

    def test_conflicting_provenance_rejected(self):
        v = verdict()
        v["producer_independence_proven"] = True
        with self.assertRaisesRegex(ValueError, "Current-context"):
            step70.check_verdict(v)

    def test_additional_model_call_blocks(self):
        v = verdict()
        v["model_call_count"] = 1
        with self.assertRaisesRegex(ValueError, "Current-context"):
            step70.check_verdict(v)

    def test_unsupported_claim_blocks(self):
        v = verdict()
        v["unsupported_claims"] = ["invented endpoint"]
        with self.assertRaisesRegex(ValueError, "Unsupported"):
            step70.check_verdict(v)

    def test_route_divergence_blocks(self):
        v = verdict()
        v["router_direct_consistency"] = "FAIL"
        with self.assertRaisesRegex(ValueError, "divergence"):
            step70.check_verdict(v)

    def test_router_only_is_explicit_na_not_pass(self):
        v = verdict()
        step70.check_verdict(v)
        v["decision_checks"]["router_direct_consistency"]["result"] = True
        with self.assertRaisesRegex(ValueError, "not_applicable"):
            step70.check_verdict(v)

    def test_no_direct_evidence_cannot_be_forged_as_pass(self):
        v = verdict()
        v["router_direct_consistency"] = "PASS"
        v["decision_checks"]["router_direct_consistency"].update({
            "result": True, "applicability": "AUTHORIZED_COMPARISON",
        })
        with self.assertRaisesRegex(ValueError, "distinct"):
            step70.check_verdict(v)

    def test_authorized_comparison_requires_both_source_refs(self):
        v = verdict()
        c = v["decision_checks"]["router_direct_consistency"]
        c.update({"result": True, "applicability": "AUTHORIZED_COMPARISON",
                  "router_execution_ref": "actions://router/100",
                  "direct_execution_ref": "actions://direct/101",
                  "source_refs": ["actions://router/100", "actions://direct/101"]})
        v["router_direct_consistency"] = "PASS"
        step70.check_verdict(v)
        c["source_refs"] = ["actions://router/100"]
        with self.assertRaisesRegex(ValueError, "distinct"):
            step70.check_verdict(v)

    def test_router_only_missing_provenance_fails(self):
        v = verdict()
        v["decision_checks"]["router_direct_consistency"]["source_refs"] = []
        with self.assertRaisesRegex(ValueError, "rationale/refs"):
            step70.check_verdict(v)

    def test_dry_run_with_existing_nine_steps_does_not_write(self):
        from types import SimpleNamespace
        from contextlib import redirect_stdout
        import io
        v = verdict()
        v.update({
            "execution_id": "EXEC-TEST-70",
            "candidate_sha256": "a" * 64,
            "scope_packet_sha256": "b" * 64,
        })
        steps = ["init_execution","router","profile_resolve","profile_source_read",
                 "input_validate","context_admission","research_baseline_freeze",
                 "execute_profile","output_validate"]
        rows = [{"step_id": s, "status": "STEP_PASS_WITH_EVIDENCE",
                 "evidence_payload": {}} for s in steps]
        rows[4]["evidence_payload"]["scope_authority_packet_sha256"] = "sha256:" + "b" * 64
        rows[7]["evidence_payload"]["candidate_digest"] = "sha256:" + "a" * 64
        with tempfile.NamedTemporaryFile(mode="w", suffix=".json", encoding="utf-8") as f:
            json.dump(v, f)
            f.flush()
            with patch.object(sys, "argv", ["consumer", "--execution-id", "EXEC-TEST-70", "--verdict", f.name, "--dry-run"]), \
                 patch.object(step70, "api", return_value=rows) as api, \
                 redirect_stdout(io.StringIO()) as captured:
                step70.main()
            result = json.loads(captured.getvalue())
            self.assertEqual(result["status"], "DRY_RUN_VALID")
            self.assertEqual(result["validated_payload"]["semantic_judge_result"]["verdict"], "PASS_REVIEWED_CURRENT_CONTEXT")
            self.assertEqual(api.call_count, 1)
            self.assertEqual(api.call_args.args[0], "GET")

    def test_missing_predecessor_blocks_before_write(self):
        import io
        from contextlib import redirect_stdout
        v = verdict()
        v.update({"execution_id": "EXEC-TEST-70", "candidate_sha256": "a"*64, "scope_packet_sha256": "b"*64})
        with tempfile.NamedTemporaryFile(mode="w", suffix=".json", encoding="utf-8") as f:
            json.dump(v, f)
            f.flush()
            with patch.object(sys, "argv", ["consumer", "--execution-id", "EXEC-TEST-70", "--verdict", f.name]), \
                 patch.object(step70, "api", return_value=[]) as api:
                with self.assertRaisesRegex(ValueError, "9 predecessor"):
                    step70.main()
            self.assertEqual(api.call_count, 1)

    def test_semantic_bridge_migration_contract(self):
        from pathlib import Path
        root = Path(__file__).resolve().parents[1]
        sql = (root / "supabase/migrations/20261031032500_lf_profile_native_semantic_bridge_v1.sql").read_text(encoding="utf-8")
        self.assertIn("lf_profile_native_bridge_record_semantic_v1", sql)
        self.assertIn("SECURITY DEFINER", sql)
        self.assertIn("SET search_path TO 'pg_catalog','public','extensions'", sql)
        self.assertIn("lf_record_profile_execution_step_v1", sql)
        self.assertIn("'semantic_judge'", sql)
        self.assertIn("STEP_PASS_WITH_EVIDENCE", sql)
        self.assertIn("expected_clean_step_count',10", sql)
        self.assertIn("TO service_role", sql)
        self.assertIn("supabase_read_only_user", sql)

    def test_semantic_receipt_v3_contract(self):
        from pathlib import Path
        root = Path(__file__).resolve().parents[1]
        p = root / "docs/profile-execution/EXEC-PROFILE-GATE2-103C8E016D6F6B6ACABEA975_semantic_judge_v3.json"
        data = json.loads(p.read_text(encoding="utf-8"))
        self.assertEqual(data["verdict"], "PASS_INDEPENDENT_SEMANTIC")
        self.assertTrue(data["producer_independence_proven"])
        self.assertEqual(data["model_call_count"], 1)
        self.assertEqual(set(data["decision_checks"]), set(step70.CHECKS))
        self.assertTrue(all(v["result"] is True for v in data["decision_checks"].values()))
        self.assertEqual(data["unsupported_claims"], [])
        self.assertEqual(data["blocking_codes"], [])
        self.assertEqual(data["candidate_sha256"], "09e647fe47e111620bbfe7da95a2ac885f1e59f3f3f29f5782150371a17b2d8f")
        self.assertEqual(data["scope_packet_sha256"], "d5f6ba9a2b51b90d0dc0e96def4b31ac8592a609cee80b032d2d8565f8bc6ee8")


if __name__ == "__main__":
    unittest.main()
