"""M06: Harness continuity, recovery, context and learning integrated without duplicate engines."""
from __future__ import annotations

import copy
import json
import runpy
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "construction_contracts"))
import continuity_integration as ci  # noqa: E402

REPO = HERE.parents[2]
PROGRAM = HERE.parent / "profile_creator_development"
MANIFEST = json.loads((PROGRAM / "creator_harness_integration.candidate.v1.json").read_text(encoding="utf-8"))
READBACK = json.loads((PROGRAM / "creator_resume_readback.v1.json").read_text(encoding="utf-8"))
EKB = json.loads((PROGRAM / "creator_ekb_candidates.v1.json").read_text(encoding="utf-8"))
RUNNER = runpy.run_path(str(HERE / "native_operational_pg17" / "runner.py"))
sys.path.insert(0, str(HERE.parent / "transversal_assets" / "capability_selector"))
sys.path.insert(0, str(HERE.parent / "transversal_assets" / "sandbox_construction"))
from native_evaluation_consumer import bounded_recovery_settings  # noqa: E402

PROGRAM_NEW_PATHS = {
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/contract_method.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/contract_adaptation.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/preservation_inventory.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/judge_consumer.py",
    "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/continuity_integration.py",
}


def exists(ref):
    return bool(ref.get("path")) and ci.symbol_exists(REPO, ref["path"], ref.get("symbol", ""))


def pinned(rev):
    return READBACK["pinned_steps"] if rev == READBACK["pin"]["revision_sha256"] else None


class IntegrationManifest(unittest.TestCase):
    def test_every_concern_has_one_existing_engine(self):
        self.assertEqual(ci.validate_manifest(MANIFEST, exists, PROGRAM_NEW_PATHS), [])
        for b in MANIFEST["bindings"]:
            if "budget" in b:
                self.assertTrue(exists(b["budget"]))

    def test_duplicate_missing_and_new_engine_rejected(self):
        m = copy.deepcopy(MANIFEST)
        m["bindings"].append(dict(m["bindings"][2]))
        self.assertIn("DUPLICATE_ENGINE:BOUNDED_RECOVERY_D07", ci.validate_manifest(m, exists, PROGRAM_NEW_PATHS))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][2]["engine"] = {"kind": "REPO_SYMBOL", "symbol": "repair_state",
                                      "path": "sandbox/lf_contract_gate_test/adaptive_harness/construction_contracts/continuity_integration.py"}
        self.assertIn("NEW_ENGINE_FOR_EXISTING_CONCERN:BOUNDED_RECOVERY_D07", ci.validate_manifest(m, exists, PROGRAM_NEW_PATHS))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][1]["engine"]["symbol"] = "invented_engine"
        self.assertIn("ENGINE_MISSING:STAGE_CONTINUITY", ci.validate_manifest(m, exists, PROGRAM_NEW_PATHS))
        m = copy.deepcopy(MANIFEST)
        m["bindings"] = m["bindings"][:-1]
        self.assertIn("CONCERN_UNBOUND:LEARNING_EKB", ci.validate_manifest(m, exists, PROGRAM_NEW_PATHS))
        m = copy.deepcopy(MANIFEST)
        m["bindings"][0]["consumers"] = []
        self.assertIn("CONSUMER_UNWIRED:RESUME_PINNED_OPERATION", ci.validate_manifest(m, exists, PROGRAM_NEW_PATHS))


class ResumePinnedOperation(unittest.TestCase):
    def test_live_execution_resumes_at_its_pinned_cursor(self):
        r = ci.resume_point(READBACK, pinned)
        self.assertEqual(r["state"], "RESUME")
        self.assertEqual(r["resume_step"], "compatibility")
        self.assertEqual(r["resume_kind"], "FIRST_RUN")
        self.assertEqual(len(r["skip"]), 26)  # 26 clean steps are kept, not rerun
        self.assertEqual(r["revision_sha256"], READBACK["pin"]["revision_sha256"])
        self.assertTrue(r["current_revision_differs"])  # the current revision moved; the pin governs

    def test_retry_point_is_the_non_clean_step(self):
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append({"step_id": "compatibility", "step_order": 18, "status": "STEP_RETURN"})
        r = ci.resume_point(rb, pinned)
        self.assertEqual((r["resume_step"], r["resume_kind"]), ("compatibility", "RETRY"))
        self.assertNotIn("compatibility", r["skip"])

    def test_cursor_must_match_the_pinned_revision(self):
        self.assertEqual(ci.resume_point(dict(READBACK, pin={}), pinned)["errors"], ["PIN_MISSING"])
        other = dict(READBACK, pin={"revision_sha256": READBACK["current_revision_sha256"]})
        self.assertEqual(ci.resume_point(other, pinned)["errors"], ["PINNED_REVISION_UNREADABLE"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append({"step_id": "invented", "step_order": 99, "status": "STEP_CLEAN_PASS"})
        self.assertEqual(ci.resume_point(rb, pinned)["errors"], ["CURSOR_FOREIGN_STEP:invented"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"][3]["step_order"] = 40
        self.assertEqual(ci.resume_point(rb, pinned)["errors"], ["CURSOR_ORDER_MISMATCH:repo_matrix_read"])
        rb = copy.deepcopy(READBACK)
        rb["recorded"].append(dict(rb["recorded"][0]))
        self.assertEqual(ci.resume_point(rb, pinned)["errors"], ["CURSOR_DUPLICATE_STEP:init_execution"])

    def test_complete_when_every_pinned_step_is_clean(self):
        rb = copy.deepcopy(READBACK)
        rb["recorded"] = [{"step_id": s["step_id"], "step_order": s["step_order"], "status": "STEP_CLEAN_PASS"}
                          for s in READBACK["pinned_steps"]]
        self.assertEqual(ci.resume_point(rb, pinned)["state"], "COMPLETE")


def archive(n, used, prior=None, mandate="M"):
    proof = {"prior_archive_digest": prior["archive_digest"] if prior else None, "mandate": mandate,
             "attempts_used": used,
             "ledger_readback": {"inherited_attempts_used": prior["proof"]["attempts_used"] if prior else 0,
                                 "attempts_used": used - (prior["proof"]["attempts_used"] if prior else 0)}}
    return {"archive_digest": f"a{n}", "proof": proof}


class BoundedRepairThroughD07(unittest.TestCase):
    def state(self, archives, policy=None):
        return ci.repair_state(archives, policy, RUNNER["consolidate_recovery_archives"], bounded_recovery_settings)

    def test_budget_is_cumulative_and_bounded(self):
        a1 = archive(1, 1)
        a2 = archive(2, 2, a1)
        self.assertEqual(self.state([a1, a2]), {"state": "REPAIR_ALLOWED", "errors": [], "attempts_used": 2, "remaining": 1})
        a3 = archive(3, 3, a2)
        self.assertEqual(self.state([a1, a2, a3])["state"], "BUDGET_EXHAUSTED")
        self.assertEqual(self.state([])["remaining"], 3)

    def test_budget_cannot_be_reset_or_exceeded(self):
        a1 = archive(1, 1)
        reset = archive(2, 0, None)  # a new chain that forgets the prior archive
        self.assertEqual(self.state([a1, reset])["state"], "BLOCKED")
        self.assertEqual(self.state([a1, archive(2, 2, a1, mandate="OTHER")])["state"], "BLOCKED")
        a2 = archive(2, 2, a1)
        a3 = archive(3, 3, a2)
        self.assertEqual(self.state([a1, a2, a3, archive(4, 4, a3)])["state"], "BLOCKED")

    def test_owner_policy_can_only_lower_the_budget(self):
        policy = {"modules": {"recorder": {"recovery": {"enabled": True, "max_attempts": 1}}}}
        self.assertEqual(self.state([archive(1, 1)], policy)["state"], "BUDGET_EXHAUSTED")


class LearningDisposition(unittest.TestCase):
    FAILURES = [{"code": c} for c in ("STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE", "ARTIFACT_CARRIER_SCOPE_UNATTESTED",
                                      "NATIVE_ISSUE_EVENT_BINDING_INVALID", "NATIVE_PASS_MISSED_REAL_BLOCKERS")]

    def test_every_material_failure_has_a_disposition(self):
        out = ci.ekb_disposition(self.FAILURES, [], EKB["candidates"])
        self.assertEqual(out["errors"], [])
        self.assertEqual({d["disposition"] for d in out["dispositions"]}, {"PENDING_TRAIN"})

    def test_existing_row_wins_and_missing_is_reported(self):
        rows = [{"codigo": "X-1", "patron": "... STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE ..."}]
        out = ci.ekb_disposition(self.FAILURES[:1], rows, [])
        self.assertEqual(out["dispositions"][0]["disposition"], "PRESENT")
        out = ci.ekb_disposition([{"code": "UNSEEN_CODE"}], [], EKB["candidates"])
        self.assertEqual(out["errors"], ["EKB_DISPOSITION_MISSING:UNSEEN_CODE"])
        written = copy.deepcopy(EKB["candidates"])
        written[0]["written"] = True  # claims a write that readback does not show
        self.assertIn("EKB_DISPOSITION_MISSING:STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE",
                      ci.ekb_disposition(self.FAILURES[:1], [], written)["errors"])


class StageDocument(unittest.TestCase):
    def test_document_carries_plan_acceptance(self):
        plan = json.loads((PROGRAM / "plan.v1.json").read_text(encoding="utf-8"))
        stage = next(s for s in plan["stages"] if s["id"] == "M06")
        doc = (REPO / "docs/lf_creator_m06_continuity_integration.md").read_text(encoding="utf-8")
        for item in stage["acceptance"]:
            self.assertIn(item, doc)


if __name__ == "__main__":
    unittest.main()
