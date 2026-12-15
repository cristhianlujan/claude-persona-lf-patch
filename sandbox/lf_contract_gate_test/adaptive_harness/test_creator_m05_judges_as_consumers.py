"""M05: judges, mini-judges and validators recomposed as specialized consumers."""
from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "construction_contracts"))
import judge_consumer as jc  # noqa: E402

REPO = HERE.parents[2]
PROGRAM = HERE.parent / "profile_creator_development"
SNAPSHOT = json.loads((PROGRAM / "creator_judge_snapshot.v1.json").read_text(encoding="utf-8"))
CANDIDATE = json.loads((PROGRAM / "creator_judge_recomposition.candidate.v1.json").read_text(encoding="utf-8"))
STEPS = json.loads((PROGRAM / "creator_step_contracts_snapshot.v0_2.json").read_text(encoding="utf-8"))

SCOPE = "OPERATION/CREACION_PERFIL_LF"
MANIFEST = "a" * 64
CONTRACT = "c" * 64
STEP = next(s for s in STEPS["steps"] if s["step_id"] == "canonical_design")
CRITERIA = [{"criterion_id": "C1", "text": "Design binds every required output",
             "required_evidence": ["design_complete"], "applies_to": ["canonical_design"]},
            {"criterion_id": "C2", "text": "Rules trace to sources",
             "required_evidence": ["rule_sources"], "applies_to": ["canonical_design", "rule_trace"]},
            {"criterion_id": "C9", "text": "Other step only", "required_evidence": ["x"], "applies_to": ["rubric"]}]


def record(code="CRITERIA_AUTHORITY", manifest=MANIFEST, contract=CONTRACT, execution="EXEC-1"):
    return {"capability_code": code, "version": "1.0.0", "manifest_sha256": manifest,
            "release_state": "RELEASED", "mode": "CURRENT", "execution_id": execution,
            "manifest": {"capability_code": code, "version": "1.0.0", "compatibility": {
                "provided_interfaces": [{"interface_code": jc.CRITERIA_INTERFACE,
                                         "contract_sha256": contract, "consumer_scopes": [SCOPE]}]}},
            "readback": {"key": {"type": "CAPABILITY", "code": code}, "identity": {"state": "PRESENT"},
                         "revision": {"state": "KNOWN", "kind": "CAPABILITY_VERSION",
                                      "version": "1.0.0", "manifest_sha256": manifest},
                         "activation": {"state": "ACTIVE", "source": "lf_capability_current"}}}


def reader(criteria=CRITERIA, code="CRITERIA_AUTHORITY", manifest=MANIFEST, scope=SCOPE):
    body = json.dumps({"capability_code": code, "manifest_sha256": manifest, "consumer_scope": scope,
                       "criteria": criteria}).encode()
    return lambda ref: body


def context(mode="CURRENT_CONTEXT_ALLOWED", **over):
    base = {"consumer_scope": SCOPE, "criteria_contract_sha256": CONTRACT, "execution_id": "EXEC-1",
            "step_id": "canonical_design", "operation_revision_sha256": "r" * 64, "review_mode": mode,
            "step_contract_code": STEP["contract_code"], "step_contract_sha256": jc.digest(STEP)}
    base.update(over)
    return base


PAYLOAD = {"design_complete": {"outputs": 40}, "rule_sources": ["SOURCE_AUTHORITY_RESOLUTION v3"],
           **{k: {"ok": True} for k in STEP["evidence_keys"]}}
FINDINGS = ([{"criterion_id": "C1", "verdict": "PASS", "anchor": "design_complete"},
             {"criterion_id": "C2", "verdict": "PASS", "anchor": "rule_sources"}]
            + [{"criterion_id": f"STEP:{k}", "verdict": "PASS", "anchor": k} for k in STEP["evidence_keys"]])


def evidence(**over):
    payload = copy.deepcopy(PAYLOAD)
    base = {"execution_id": "EXEC-1", "step_id": "canonical_design", "operation_revision_sha256": "r" * 64,
            "payload": payload,
            "review": {"producer_identity": "claude-native", "reviewer_identity": "claude-native",
                       "reviewer_is_producer": True, "producer_independence_proven": False,
                       "model_call_count": 0, "evidence_sha256": jc.digest(payload),
                       "findings": copy.deepcopy(FINDINGS)}}
    base.update(over)
    return base


def run(ev=None, ctx=None, records=None, read=None, step=STEP, verify=None):
    return jc.evaluate(ev or evidence(), ctx or context(), [record()] if records is None else records,
                       read or reader(), step, verify)


class JudgeCoverage(unittest.TestCase):
    def test_every_step_has_one_judge_and_a_review_mode(self):
        steps = [s["step_id"] for s in STEPS["steps"]]
        self.assertEqual(sorted(j["step_id"] for j in CANDIDATE["judges"]), sorted(steps))
        self.assertEqual(len(SNAPSHOT["judges"]), 40)
        for j in CANDIDATE["judges"]:
            self.assertIn(j["review_mode"], jc.REVIEW_MODES)
            self.assertEqual(j["criteria_from"], "DISCOVERED_MATERIAL_PLUS_STEP_CONTRACT")
            self.assertTrue(j["content_binding_required"])

    def test_incumbent_findings(self):
        found = [jc.judge_findings(j) for j in SNAPSHOT["judges"]]
        self.assertEqual(sum("JUDGE_GENERIC_TEMPLATE" in f for f in found), 21)
        self.assertEqual(sum("JUDGE_NOT_CONTENT_BOUND" in f for f in found), 31)

    def test_independent_review_where_certification_is_final(self):
        modes = {j["step_id"]: j["review_mode"] for j in CANDIDATE["judges"]}
        self.assertEqual(modes["contract_judge"], "INDEPENDENT_REQUIRED")
        self.assertEqual(modes["close"], "INDEPENDENT_REQUIRED")
        self.assertEqual(modes["github_write"], "DETERMINISTIC")

    def test_document_carries_plan_acceptance(self):
        plan = json.loads((PROGRAM / "plan.v1.json").read_text(encoding="utf-8"))
        stage = next(s for s in plan["stages"] if s["id"] == "M05")
        doc = (REPO / "docs/lf_creator_m05_judges_as_consumers.md").read_text(encoding="utf-8")
        for item in stage["acceptance"]:
            self.assertIn(item, doc)


class JudgeConsumer(unittest.TestCase):
    def test_honest_current_context_review_passes(self):
        r = run()
        self.assertEqual(r["verdict"], "PASS")
        ids = [f["criterion_id"] for f in r["findings"]]
        self.assertNotIn("C9", ids)  # criteria for another step are not applied
        self.assertIn(f"STEP:{STEP['evidence_keys'][0]}", ids)  # pinned step contract adds its keys

    def test_failed_criterion_fails(self):
        ev = evidence()
        ev["review"]["findings"][1]["verdict"] = "FAIL"
        self.assertEqual(run(ev)["verdict"], "FAIL")

    def test_criteria_are_discovered_not_handed_in(self):
        self.assertEqual(run(records=[])["errors"], ["CRITERIA_NOT_FROM_AUTHORITY"])
        self.assertEqual(run(records=[record(contract="e" * 64)])["errors"], ["CRITERIA_NOT_FROM_AUTHORITY"])
        self.assertEqual(run(records=[record(execution="EXEC-OTHER")])["errors"], ["CRITERIA_NOT_FROM_AUTHORITY"])
        self.assertEqual(run(records=[record(), record("SECOND")])["errors"], ["CRITERIA_AUTHORITY_AMBIGUOUS"])
        self.assertIn("CRITERIA_NOT_FROM_AUTHORITY", run(read=reader(code="SELF_DECLARED"))["errors"])
        self.assertIn("CRITERIA_NOT_FROM_AUTHORITY", run(read=reader(scope="OPERATION/OTHER"))["errors"])
        self.assertIn("CRITERIA_MATERIAL_UNREADABLE", run(read=lambda ref: b"not json")["errors"])

    def test_stale_criteria_and_step_contract_rejected(self):
        self.assertIn("STALE_CRITERIA", run(read=reader(manifest="b" * 64))["errors"])
        changed = dict(STEP, evidence_keys=STEP["evidence_keys"][:1])
        self.assertIn("STALE_STEP_CONTRACT", run(step=changed)["errors"])
        self.assertIn("STALE_STEP_CONTRACT", run(ctx=context(step_contract_code="OTHER_V2"))["errors"])

    def test_missing_foreign_and_stale_evidence_rejected(self):
        ev = evidence()
        ev["payload"].pop("rule_sources")
        self.assertIn("MISSING_EVIDENCE:rule_sources", run(ev)["errors"])
        ev = evidence()
        ev["payload"].pop(STEP["evidence_keys"][0])
        self.assertIn(f"MISSING_EVIDENCE:{STEP['evidence_keys'][0]}", run(ev)["errors"])
        self.assertIn("FOREIGN_EVIDENCE", run(evidence(execution_id="EXEC-OTHER"))["errors"])
        self.assertIn("FOREIGN_EVIDENCE", run(evidence(step_id="rubric"))["errors"])
        self.assertIn("STALE_EVIDENCE", run(evidence(operation_revision_sha256="o" * 64))["errors"])

    def test_review_is_bound_to_the_exact_evidence(self):
        ev = evidence()
        ev["payload"]["design_complete"] = {"outputs": 39}
        self.assertEqual(run(ev)["errors"], ["REVIEW_NOT_BOUND_TO_EVIDENCE"])
        ev = evidence()
        ev["review"]["findings"][0]["anchor"] = "rule_sources"  # anchor outside the criterion's evidence
        self.assertEqual(run(ev)["errors"], ["CRITERION_UNREVIEWED:C1"])

    def test_self_assessment_is_not_independent_evaluation(self):
        ctx = context("INDEPENDENT_REQUIRED")
        self.assertEqual(run(ctx=ctx)["verdict"], "NOT_QUALIFIED")
        ev = evidence()
        ev["review"].update(reviewer_identity="gpt-native", reviewer_is_producer=False,
                            producer_independence_proven=True, model_call_count=1, receipt={"id": "R1"})
        self.assertEqual(run(ev, ctx)["verdict"], "NOT_QUALIFIED")  # self-declared, no verifier
        def attest(**over):
            body = {"reviewer_identity": "gpt-native", "producer_identity": "claude-native", "execution_id": "EXEC-1",
                    "step_id": "canonical_design", "evidence_sha256": ev["review"]["evidence_sha256"],
                    "model_call_count": 1, "findings_sha256": jc.digest(ev["review"]["findings"])}
            body.update(over)
            return lambda receipt: body if receipt == {"id": "R1"} else None
        self.assertEqual(run(ev, ctx, verify=attest())["verdict"], "PASS")
        for bad in ({"reviewer_identity": "claude-native"}, {"model_call_count": 0},
                    {"evidence_sha256": "f" * 64}, {"execution_id": "EXEC-OTHER"}, {"findings_sha256": "f" * 64}):
            with self.subTest(bad=bad):
                self.assertEqual(run(ev, ctx, verify=attest(**bad))["verdict"], "NOT_QUALIFIED")

    def test_misrepresented_provenance_blocked(self):
        ev = evidence()
        ev["review"]["producer_independence_proven"] = True
        self.assertEqual(run(ev)["errors"], ["MISREPRESENTED_PROVENANCE"])
        ev = evidence()
        ev["review"]["reviewer_identity"] = "gpt-native"  # claimed other reviewer without an attested receipt
        self.assertEqual(run(ev)["errors"], ["MISREPRESENTED_PROVENANCE"])

    def test_unreviewed_criterion_and_unresolved_mode_blocked(self):
        ev = evidence()
        ev["review"]["findings"].pop(1)
        self.assertEqual(run(ev)["errors"], ["CRITERION_UNREVIEWED:C2"])
        self.assertEqual(run(ctx=context("ANY"))["errors"], ["REVIEW_MODE_UNRESOLVED"])

    def test_model_judgment_not_accepted_on_deterministic_gate(self):
        ev = evidence()
        ev["review"]["model_call_count"] = 1
        self.assertEqual(run(ev, context("DETERMINISTIC"))["errors"], ["MODEL_JUDGMENT_ON_DETERMINISTIC_GATE"])


if __name__ == "__main__":
    unittest.main()
