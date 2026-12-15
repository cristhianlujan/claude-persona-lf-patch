"""M05: judges, mini-judges and validators recomposed as specialized consumers."""
from __future__ import annotations

import copy
import hashlib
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
CONTRACT = "c" * 64
STEP = next(s for s in STEPS["steps"] if s["step_id"] == "canonical_design")
JUDGE = next(j for j in CANDIDATE["judges"] if j["step_id"] == "canonical_design")
CRITERIA = [{"criterion_id": "C1", "text": "Design binds every required output",
             "required_evidence": ["design_complete"], "applies_to": ["canonical_design"]},
            {"criterion_id": "C2", "text": "Rules trace to sources",
             "required_evidence": ["rule_sources"], "applies_to": ["canonical_design", "rule_trace"]},
            {"criterion_id": "C9", "text": "Other step only", "required_evidence": ["x"], "applies_to": ["rubric"]}]


def material_bytes(criteria=CRITERIA, code="CRITERIA_AUTHORITY", scope=SCOPE):
    return json.dumps({"capability_code": code, "consumer_scope": scope, "criteria": criteria}, sort_keys=True).encode()


def authority(code="CRITERIA_AUTHORITY", contract=CONTRACT, execution="EXEC-1", body=None, declared=None):
    """A discovered record whose manifest declares the digest of the exact criteria material."""
    body = material_bytes(code=code) if body is None else body
    manifest = {"capability_code": code, "version": "1.0.0", "compatibility": {
        "provided_interfaces": [{"interface_code": jc.CRITERIA_INTERFACE,
                                 "contract_sha256": contract, "consumer_scopes": [SCOPE]}]},
        "materials": {jc.CRITERIA_INTERFACE: declared or hashlib.sha256(body).hexdigest()}}
    digest = jc.digest(manifest)
    return {"capability_code": code, "version": "1.0.0", "manifest_sha256": digest,
            "release_state": "RELEASED", "mode": "CURRENT", "execution_id": execution, "manifest": manifest,
            "readback": {"key": {"type": "CAPABILITY", "code": code}, "identity": {"state": "PRESENT"},
                         "revision": {"state": "KNOWN", "kind": "CAPABILITY_VERSION",
                                      "version": "1.0.0", "manifest_sha256": digest},
                         "activation": {"state": "ACTIVE", "source": "lf_capability_current"}}}, body


def context(**over):
    base = {"consumer_scope": SCOPE, "criteria_contract_sha256": CONTRACT, "execution_id": "EXEC-1",
            "step_id": "canonical_design", "operation_revision_sha256": "r" * 64,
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


def run(ev=None, ctx=None, records=None, read=None, step=STEP, judge=JUDGE, mode=None, validator=None, verify=None):
    judge = dict(judge, review_mode=mode) if mode else judge
    ctx = ctx or context()
    ctx.setdefault("judge_sha256", jc.digest(judge))
    if records is None:
        rec, body = authority()
        records, read = [rec], read or (lambda ref: body)
    return jc.evaluate(ev or evidence(), ctx, records, read or (lambda ref: b""), step, judge, validator, verify)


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
        rec = lambda **kw: authority(**kw)[0]
        self.assertEqual(run(records=[])["errors"], ["CRITERIA_NOT_FROM_AUTHORITY"])
        self.assertEqual(run(records=[rec(contract="e" * 64)])["errors"], ["CRITERIA_NOT_FROM_AUTHORITY"])
        self.assertEqual(run(records=[rec(execution="EXEC-OTHER")])["errors"], ["CRITERIA_NOT_FROM_AUTHORITY"])
        self.assertEqual(run(records=[rec(), rec(code="SECOND")])["errors"], ["CRITERIA_AUTHORITY_AMBIGUOUS"])
        for kw in ({"code": "CRITERIA_AUTHORITY", "body": material_bytes(code="SELF_DECLARED")},
                   {"body": material_bytes(scope="OPERATION/OTHER")}):
            r, body = authority(**kw)
            self.assertIn("CRITERIA_NOT_FROM_AUTHORITY", run(records=[r], read=lambda ref, b=body: b)["errors"])
        r, _ = authority(body=b"not json")
        self.assertIn("CRITERIA_MATERIAL_UNREADABLE", run(records=[r], read=lambda ref: b"not json")["errors"])

    def test_material_integrity_is_bound_to_the_discovered_manifest(self):
        r, body = authority()
        altered = material_bytes(criteria=CRITERIA[:1])  # same labels, different content
        self.assertEqual(run(records=[r], read=lambda ref: altered)["errors"], ["STALE_OR_ALTERED_CRITERIA"])
        undeclared = copy.deepcopy(r)
        undeclared["manifest"].pop("materials")
        self.assertEqual(run(records=[undeclared], read=lambda ref: body)["errors"], ["CRITERIA_MATERIAL_UNDECLARED"])
        tampered = copy.deepcopy(r)
        tampered["manifest"]["materials"][jc.CRITERIA_INTERFACE] = hashlib.sha256(altered).hexdigest()
        self.assertEqual(run(records=[tampered], read=lambda ref: altered)["errors"], ["CRITERIA_MATERIAL_UNDECLARED"])

    def test_stale_step_contract_and_judge_rejected(self):
        changed = dict(STEP, evidence_keys=STEP["evidence_keys"][:1])
        self.assertIn("STALE_STEP_CONTRACT", run(step=changed)["errors"])
        self.assertIn("STALE_STEP_CONTRACT", run(ctx=context(step_contract_code="OTHER_V2"))["errors"])
        self.assertIn("STALE_JUDGE", run(ctx=context(judge_sha256="f" * 64))["errors"])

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

    def test_review_mode_comes_from_the_pinned_judge(self):
        independent = dict(JUDGE, review_mode="INDEPENDENT_REQUIRED")
        # The caller pins the judge digest; a downgraded judge record no longer matches it.
        ctx = context(judge_sha256=jc.digest(independent), review_mode="CURRENT_CONTEXT_ALLOWED")
        self.assertEqual(run(ctx=ctx, judge=JUDGE)["errors"], ["STALE_JUDGE"])
        self.assertEqual(run(ctx=context(judge_sha256=jc.digest(independent)), judge=independent)["verdict"], "NOT_QUALIFIED")
        self.assertEqual(run(mode="ANY")["errors"], ["REVIEW_MODE_UNRESOLVED"])

    def test_self_assessment_is_not_independent_evaluation(self):
        ev = evidence()
        self.assertEqual(run(ev, mode="INDEPENDENT_REQUIRED")["verdict"], "NOT_QUALIFIED")
        ev["review"].update(reviewer_identity="gpt-native", reviewer_is_producer=False,
                            producer_independence_proven=True, model_call_count=1, receipt={"id": "R1"})
        self.assertEqual(run(ev, mode="INDEPENDENT_REQUIRED")["verdict"], "NOT_QUALIFIED")  # self-declared
        judge = dict(JUDGE, review_mode="INDEPENDENT_REQUIRED")
        rec, body = authority()
        criteria = [c for c in CRITERIA if "canonical_design" in c["applies_to"]] + [
            {"criterion_id": f"STEP:{k}", "required_evidence": [k], "origin": jc.STEP_CONTRACT_ORIGIN}
            for k in STEP["evidence_keys"]]
        def attest(**over):
            att = {"reviewer_identity": "gpt-native", "producer_identity": "claude-native", "execution_id": "EXEC-1",
                   "step_id": "canonical_design", "operation_revision_sha256": "r" * 64,
                   "criteria_sha256": jc.digest(criteria), "judge_sha256": jc.digest(judge),
                   "step_contract_sha256": jc.digest(STEP), "evidence_sha256": ev["review"]["evidence_sha256"],
                   "findings_sha256": jc.digest(ev["review"]["findings"]), "model_call_count": 1}
            att.update(over)
            return lambda receipt: att if receipt == {"id": "R1"} else None
        self.assertEqual(run(ev, judge=judge, verify=attest())["verdict"], "PASS")
        for bad in ({"reviewer_identity": "claude-native"}, {"model_call_count": 0}, {"evidence_sha256": "f" * 64},
                    {"execution_id": "EXEC-OTHER"}, {"findings_sha256": "f" * 64}, {"criteria_sha256": "f" * 64},
                    {"judge_sha256": "f" * 64}, {"step_contract_sha256": "f" * 64},
                    {"operation_revision_sha256": "f" * 64}):
            with self.subTest(bad=bad):
                self.assertEqual(run(ev, judge=judge, verify=attest(**bad))["verdict"], "NOT_QUALIFIED")

    def test_misrepresented_provenance_blocked(self):
        ev = evidence()
        ev["review"]["producer_independence_proven"] = True
        self.assertEqual(run(ev)["errors"], ["MISREPRESENTED_PROVENANCE"])
        ev = evidence()
        ev["review"]["reviewer_identity"] = "gpt-native"  # claimed other reviewer without an attested receipt
        self.assertEqual(run(ev)["errors"], ["MISREPRESENTED_PROVENANCE"])

    def test_unreviewed_criterion_blocked(self):
        ev = evidence()
        ev["review"]["findings"].pop(1)
        self.assertEqual(run(ev)["errors"], ["CRITERION_UNREVIEWED:C2"])

    def test_deterministic_gate_uses_the_validator_not_declared_findings(self):
        self.assertEqual(run(mode="DETERMINISTIC")["errors"], ["DETERMINISTIC_VALIDATOR_REQUIRED"])
        calls = []
        def validator(criterion, payload):
            calls.append(criterion["criterion_id"])
            return "FAIL" if criterion["criterion_id"] == "C1" and payload["design_complete"].get("outputs", 40) != 40 else "PASS"
        self.assertEqual(run(mode="DETERMINISTIC", validator=validator)["verdict"], "PASS")
        self.assertEqual(calls, ["C1", "C2"])
        ev = evidence()
        ev["payload"]["design_complete"] = {"outputs": 3}  # declared findings still say PASS
        self.assertEqual(run(ev, mode="DETERMINISTIC", validator=validator)["verdict"], "FAIL")
        self.assertEqual(run(mode="DETERMINISTIC", validator=lambda c, p: "MAYBE")["errors"], ["CRITERION_UNREVIEWED:C1"])

    def test_authority_cannot_claim_the_reserved_step_namespace(self):
        for forged in ({"criterion_id": "STEP:design_complete", "required_evidence": ["design_complete"],
                        "applies_to": ["canonical_design"]},
                       {"criterion_id": "C7", "required_evidence": ["design_complete"], "applies_to": ["canonical_design"],
                        "origin": jc.STEP_CONTRACT_ORIGIN}):
            with self.subTest(forged=forged["criterion_id"]):
                r, body = authority(body=material_bytes(criteria=CRITERIA + [forged]))
                out = run(records=[r], read=lambda ref, b=body: b, mode="DETERMINISTIC", validator=lambda c, p: "FAIL")
                self.assertEqual(out["verdict"], "BLOCKED")
                self.assertIn("CRITERIA_RESERVED_NAMESPACE", out["errors"])


if __name__ == "__main__":
    unittest.main()
