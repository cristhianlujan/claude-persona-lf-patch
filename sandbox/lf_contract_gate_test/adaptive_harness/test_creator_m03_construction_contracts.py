"""M03: Creator construction contracts with discovery by interface and contract adaptation."""
from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "construction_contracts"))
import contract_adaptation as ca  # noqa: E402
import contract_method as cm  # noqa: E402

PROGRAM = HERE.parent / "profile_creator_development"
REPO = HERE.parents[2]
JUDGE_REGISTRY = ("public.lf_operation_step_judge_bindings",)


def load(name):
    return json.loads((PROGRAM / name).read_text(encoding="utf-8"))


SNAPSHOT = load("creator_step_contracts_snapshot.v0_2.json")
CANDIDATE = load("creator_construction_contracts.candidate.v1.json")


class CandidateContracts(unittest.TestCase):
    def test_snapshot_matches_readback_counts(self):
        self.assertEqual(len(SNAPSHOT["steps"]), 40)
        self.assertEqual(sum(s["required"] for s in SNAPSHOT["steps"]), 38)

    def test_candidate_is_complete(self):
        self.assertEqual(cm.validate_candidate(SNAPSHOT, CANDIDATE), [])

    def mutate(self, fn):
        c = copy.deepcopy(CANDIDATE)
        fn(c)
        return cm.validate_candidate(SNAPSHOT, c)

    def step(self, c, sid):
        return next(s for s in c["steps"] if s["step_id"] == sid)

    def test_rejects_preselected_provider(self):
        errs = self.mutate(lambda c: c["interface_needs"][0].update(provider="GPT_RUNTIME"))
        self.assertTrue(any(e.startswith("PROVIDER_PRESELECTED") for e in errs))

    def test_rejects_owner_literal(self):
        errs = self.mutate(lambda c: self.step(c, "classification").update(owner_interface="GPT_RUNTIME_WITH_SUPABASE_CONTEXT"))
        self.assertIn("OWNER_NOT_DISCOVERABLE:classification", errs)

    def test_rejects_input_from_later_step(self):
        errs = self.mutate(lambda c: self.step(c, "intake")["from_steps"].append("github_write"))
        self.assertIn("INPUT_NOT_FROM_EARLIER_STEP:intake:github_write", errs)

    def test_rejects_unbound_or_circular_io(self):
        errs = self.mutate(lambda c: self.step(c, "manifest")["inputs"].append("manifest_present"))
        self.assertIn("INPUT_UNBOUND:manifest", errs)
        self.assertIn("OUTPUT_INVALID:manifest", errs)

    def test_rejects_missing_owner_evidence_and_policy(self):
        def f(c):
            s = self.step(c, "github_write")
            s["evidence_keys"].remove("owner_binding")
            s.pop("adaptation_policy")
        errs = self.mutate(f)
        self.assertIn("EVIDENCE_INCOMPLETE:github_write", errs)
        self.assertIn("ADAPTATION_POLICY_MISSING:github_write", errs)

    def test_rejects_coverage_gap_and_unused_need(self):
        def f(c):
            c["steps"] = [s for s in c["steps"] if s["step_id"] != "evidence_log"]
        errs = self.mutate(f)
        self.assertTrue(any(e.startswith("STEP_COVERAGE_MISMATCH") for e in errs))
        self.assertIn("INTERFACE_NEED_UNUSED:LF_EVENT_LOG_V1", errs)

    def test_incumbent_findings_are_explicit(self):
        found = cm.assess_incumbent(SNAPSHOT, JUDGE_REGISTRY)
        named = {x["step_id"] for x in found if "OWNER_NAMED_PROVIDER" in x["findings"]}
        judge = [x for x in found if "OWNER_IS_JUDGE_REGISTRY" in x["findings"]]
        self.assertIn("classification", named)
        self.assertIn("github_write", named)
        self.assertEqual(len(named), 13)
        self.assertEqual(len(judge), 18)
        self.assertEqual(sum("INPUT_IS_OWN_EVIDENCE" in x["findings"] for x in found), 31)

    def test_document_carries_plan_acceptance(self):
        plan = json.loads((PROGRAM / "plan.v1.json").read_text(encoding="utf-8"))
        stage = next(s for s in plan["stages"] if s["id"] == "M03")
        doc = (REPO / "docs/lf_creator_m03_construction_contracts.md").read_text(encoding="utf-8")
        for item in stage["acceptance"]:
            self.assertIn(item, doc)


DOC = {"ref": "github://provider/docs/contract-v2.md", "sha256": "a" * 64,
       "field_mappings": {"text": "output_text"}, "type_conversions": {"tokens": [["string", "integer"]]}}


def consumer():
    return {"interface_code": "LF_NATIVE_REASONING_PRODUCER_V1",
            "required_fields": {"text": "string", "tokens": "integer"}}


def offer(fields, doc=DOC, code="LF_NATIVE_REASONING_PRODUCER_V1"):
    return {"interface_code": code, "contract": {"version": "2", "fields": fields}, "documentation": doc}


class ContractAdaptation(unittest.TestCase):
    def test_compatible_needs_no_change(self):
        r = ca.adapt(consumer(), offer({"text": "string", "tokens": "integer"}))
        self.assertEqual(r["state"], ca.COMPATIBLE)

    def test_renamed_and_retyped_fields_are_adapted_with_lineage(self):
        o = offer({"output_text": "string", "tokens": "string"})
        self.assertEqual(ca.assess(consumer(), o)["state"], ca.ADAPTATION_REQUIRED)
        r = ca.adapt(consumer(), o)
        self.assertEqual(r["state"], ca.ADAPTED)
        self.assertEqual(ca.assess(r["contract"], o)["state"], ca.COMPATIBLE)
        lin = r["contract"]["lineage"]
        self.assertEqual(lin["documentation_sha256"], "a" * 64)
        self.assertEqual(lin["previous_contract_sha256"], ca.digest(consumer()))
        self.assertEqual(len(lin["changes"]), 2)

    def test_removed_field_without_documented_replacement_is_unsupported(self):
        r = ca.adapt(consumer(), offer({"tokens": "integer"}, doc=dict(DOC, field_mappings={})))
        self.assertEqual(r["state"], ca.ADAPTATION_UNSUPPORTED)
        self.assertIn("FIELD_REMOVED_WITHOUT_DOCUMENTED_REPLACEMENT:text", r["reasons"])

    def test_undocumented_type_change_is_unsupported(self):
        r = ca.adapt(consumer(), offer({"text": "string", "tokens": "number"}))
        self.assertIn("TYPE_CHANGE_WITHOUT_DOCUMENTED_CONVERSION:tokens", r["reasons"])

    def test_documentation_must_be_source_bound(self):
        r = ca.adapt(consumer(), offer({"output_text": "string", "tokens": "integer"}, doc={"ref": "x"}))
        self.assertEqual(r["reasons"], ["DOCUMENTATION_NOT_SOURCE_BOUND"])

    def test_interface_mismatch_is_not_adapted(self):
        r = ca.adapt(consumer(), offer({"text": "string"}, code="LF_EVENT_LOG_V1"))
        self.assertEqual(r["state"], ca.INTERFACE_MISMATCH)


if __name__ == "__main__":
    unittest.main()
