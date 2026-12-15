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

    def test_rejects_input_not_from_declared_producer(self):
        errs = self.mutate(lambda c: self.step(c, "intake").update(from_steps=["router", "operational_source"]))
        self.assertIn("INPUT_UNBOUND:intake", errs)

    def test_rejects_duplicate_output_and_unbound_interface_contract(self):
        def f(c):
            self.step(c, "rubric")["output"] = "sandbox_result"
            c["interface_needs"][0]["contract_sha256"] = "0" * 64
        errs = self.mutate(f)
        self.assertIn("OUTPUT_DUPLICATE:sandbox_result", errs)
        self.assertTrue(any(e.startswith("INTERFACE_CONTRACT_UNBOUND") for e in errs))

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


SELECTOR = HERE.parent / "transversal_assets" / "capability_selector"
sys.path.insert(0, str(SELECTOR))
from interface_catalog_v1 import discover_interface  # noqa: E402

DOC_BODY = {"interface_code": "LF_NATIVE_REASONING_PRODUCER_V1",
            "field_mappings": {"text": "output_text"},
            "type_conversions": {"tokens": [["string", "integer"]]},
            "examples": {"tokens": [["12", 12], ["0", 0]]}}


def doc_bytes(body=DOC_BODY):
    return json.dumps(body, sort_keys=True).encode()


def library(*bodies):
    docs = {f"github://provider/docs/v{i}.json": doc_bytes(b) for i, b in enumerate(bodies)}
    return docs, (lambda ref: docs[ref])


def consumer():
    return {"interface_code": "LF_NATIVE_REASONING_PRODUCER_V1",
            "required_fields": {"text": "string", "tokens": "integer"}}


def offer(fields, ref="github://provider/docs/v0.json", content=None, code="LF_NATIVE_REASONING_PRODUCER_V1"):
    sha = ca.hashlib.sha256(content if content is not None else doc_bytes()).hexdigest()
    return {"interface_code": code, "contract": {"version": "2", "fields": fields},
            "documentation": {"ref": ref, "sha256": sha}}


CHANGED = {"output_text": "string", "tokens": "string"}


class ContractAdaptation(unittest.TestCase):
    def setUp(self):
        self.docs, self.read = library(DOC_BODY)

    def test_compatible_needs_no_change(self):
        r = ca.adapt(consumer(), offer({"text": "string", "tokens": "integer"}), self.read)
        self.assertEqual(r["state"], ca.COMPATIBLE)

    def test_changed_provider_is_adapted_from_verified_documentation(self):
        o = offer(CHANGED)
        self.assertEqual(ca.assess(consumer(), o)["state"], ca.ADAPTATION_REQUIRED)
        r = ca.adapt(consumer(), o, self.read)
        self.assertEqual(r["state"], ca.ADAPTED)
        self.assertEqual(ca.assess(r["contract"], o, self.read)["state"], ca.COMPATIBLE)
        self.assertEqual(ca.assess(r["contract"], o)["state"], ca.ADAPTATION_REQUIRED)
        lin = r["contract"]["lineage"]
        self.assertEqual(lin["documentation_sha256"], o["documentation"]["sha256"])
        self.assertEqual(lin["previous_contract_sha256"], ca.digest(consumer()))
        self.assertEqual(len(lin["changes"]), 2)

    def test_tampered_documentation_is_rejected(self):
        o = offer(CHANGED)
        self.docs["github://provider/docs/v0.json"] = doc_bytes(dict(DOC_BODY, field_mappings={"text": "other"}))
        self.assertEqual(ca.adapt(consumer(), o, self.read)["reasons"], ["DOCUMENTATION_DIGEST_MISMATCH"])

    def test_unreadable_or_unbound_documentation_is_rejected(self):
        self.assertEqual(ca.adapt(consumer(), offer(CHANGED, ref="github://missing"), self.read)["reasons"],
                         ["DOCUMENTATION_UNREADABLE"])
        o = offer(CHANGED)
        o["documentation"]["sha256"] = "short"
        self.assertEqual(ca.adapt(consumer(), o, self.read)["reasons"], ["DOCUMENTATION_NOT_SOURCE_BOUND"])

    def test_documentation_for_other_interface_is_rejected(self):
        body = dict(DOC_BODY, interface_code="LF_EVENT_LOG_V1")
        _, read = library(body)
        r = ca.adapt(consumer(), offer(CHANGED, content=doc_bytes(body)), read)
        self.assertEqual(r["reasons"], ["DOCUMENTATION_INTERFACE_MISMATCH"])

    def test_removed_field_without_documented_replacement_is_unsupported(self):
        body = dict(DOC_BODY, field_mappings={})
        _, read = library(body)
        r = ca.adapt(consumer(), offer({"tokens": "integer"}, content=doc_bytes(body)), read)
        self.assertIn("FIELD_REMOVED_WITHOUT_DOCUMENTED_REPLACEMENT:text", r["reasons"])

    def test_undocumented_or_unproven_conversion_is_unsupported(self):
        r = ca.adapt(consumer(), offer({"text": "string", "tokens": "number"}), self.read)
        self.assertIn("TYPE_CHANGE_WITHOUT_DOCUMENTED_CONVERSION:tokens", r["reasons"])
        body = dict(DOC_BODY, examples={"tokens": [["12", 13]]})
        _, read = library(body)
        r = ca.adapt(consumer(), offer(CHANGED, content=doc_bytes(body)), read)
        self.assertIn("CONVERSION_FAILS_DOCUMENTED_EXAMPLES:tokens", r["reasons"])

    def test_self_declared_conversion_is_not_compatibility(self):
        c = dict(consumer(), field_map={"text": "output_text"},
                 conversions={"tokens": {"pair": ["string", "integer"], "documentation_sha256": "f" * 64}})
        self.assertEqual(ca.assess(c, offer(CHANGED))["state"], ca.ADAPTATION_REQUIRED)
        c["conversions"]["tokens"] = ["string", "integer"]
        self.assertEqual(ca.assess(c, offer(CHANGED))["state"], ca.ADAPTATION_REQUIRED)

    def test_self_declared_with_correct_sha_is_not_compatibility(self):
        body = dict(DOC_BODY, type_conversions={}, field_mappings={})
        _, read = library(body)
        o = offer(CHANGED, content=doc_bytes(body))
        c = dict(consumer(), field_map={"text": "output_text"},
                 conversions={"tokens": {"pair": ["string", "integer"], "documentation_sha256": o["documentation"]["sha256"]}})
        self.assertEqual(ca.assess(c, o, read)["state"], ca.ADAPTATION_REQUIRED)
        self.assertEqual(ca.assess(c, o)["state"], ca.ADAPTATION_REQUIRED)
        r = ca.adapt(c, o, read)
        self.assertEqual(r["state"], ca.ADAPTATION_UNSUPPORTED)
        self.assertIn("FIELD_REMOVED_WITHOUT_DOCUMENTED_REPLACEMENT:text", r["reasons"])

    def test_interface_mismatch_is_not_adapted(self):
        r = ca.adapt(consumer(), offer({"text": "string"}, code="LF_EVENT_LOG_V1"), self.read)
        self.assertEqual(r["state"], ca.INTERFACE_MISMATCH)


SCOPE = "OPERATION/CREACION_PERFIL_LF"
CTX = {"mode": "CURRENT", "execution_id": "EXEC-SANDBOX-M03", "consumer_scope": SCOPE}


def provider_record(code, interface_code, contract_sha256):
    digest = "d" * 64
    return {"capability_code": code, "version": "1.0.0", "manifest_sha256": digest,
            "release_state": "RELEASED", "mode": "CURRENT", "execution_id": CTX["execution_id"],
            "manifest": {"capability_code": code, "version": "1.0.0", "compatibility": {
                "provided_interfaces": [{"interface_code": interface_code,
                                         "contract_sha256": contract_sha256, "consumer_scopes": [SCOPE]}]}},
            "readback": {"key": {"type": "CAPABILITY", "code": code}, "identity": {"state": "PRESENT"},
                         "revision": {"state": "KNOWN", "kind": "CAPABILITY_VERSION",
                                      "version": "1.0.0", "manifest_sha256": digest},
                         "activation": {"state": "ACTIVE", "source": "lf_capability_current"}}}


class DiscoveryThroughExistingSelector(unittest.TestCase):
    """Sandbox proof with synthetic authoritative records; the live registry has no Creator offers."""

    def test_every_owner_need_is_discoverable_without_naming_a_provider(self):
        for need in CANDIDATE["interface_needs"]:
            req = {"interface_code": need["interface_code"], "contract_sha256": need["contract_sha256"]}
            records = [provider_record(f"PROVIDER_{i}", need["interface_code"], need["contract_sha256"]) for i in "AB"]
            out = discover_interface(req, CTX, records)
            self.assertEqual(out["state"], "MULTI", need["interface_code"])
            self.assertIs(out["effect_authority"], False)

    def test_changed_provider_is_rediscovered_after_adaptation(self):
        need = next(n for n in CANDIDATE["interface_needs"] if n["interface_code"] == "LF_NATIVE_REASONING_PRODUCER_V1")
        old = {"interface_code": need["interface_code"], "required_fields": {"text": "string", "tokens": "integer"}}
        changed_offer = offer(CHANGED)
        new_sha = ca.digest(changed_offer["contract"])
        records = [provider_record("PROVIDER_NEW", need["interface_code"], new_sha)]
        stale = discover_interface({"interface_code": need["interface_code"], "contract_sha256": ca.digest(old)}, CTX, records)
        self.assertEqual(stale["candidates"], [])
        adapted = ca.adapt(old, changed_offer, library(DOC_BODY)[1])
        self.assertEqual(adapted["state"], ca.ADAPTED)
        self.assertEqual(ca.assess(adapted["contract"], changed_offer, library(DOC_BODY)[1])["state"], ca.COMPATIBLE)
        rebound = discover_interface({"interface_code": need["interface_code"],
                                      "contract_sha256": adapted["contract"]["lineage"]["provider_contract_sha256"]},
                                     CTX, records)
        self.assertEqual(rebound["state"], "CLEAR")


if __name__ == "__main__":
    unittest.main()
