"""Offline replay of the PostgreSQL projection for this ASCII-keyed JSONB fixture."""
import hashlib
import json
import unittest
from pathlib import Path

from sandbox.lf_contract_gate_test.transversal_assets.validation_report.validation_report import (
    ValidationFailed, ValidationReport,
)


def digest(value):
    def ordered(x):
        if isinstance(x, dict):
            return {k: ordered(x[k]) for k in sorted(x, key=lambda k: (len(k), k))}
        if isinstance(x, list):
            return [ordered(i) for i in x]
        return x
    return hashlib.sha256(json.dumps(ordered(value), ensure_ascii=False).encode()).hexdigest()


def verify(data):
    old, scope, candidate = data["predecessor"], data["scope"], data["candidate"]
    report = ValidationReport(["base", "scope", "candidate", "projection"])
    report.check("base", data["base_revision"] == "4577a20eeeae100da236d5a3ed16e1153065fbcf60bd96ecd45ce46747d619a8"
                 and digest(old) == "42ae9bc51877c37186270e2a861fd5097f58cc2a31364eb1d1fe9a3208a06351",
                 "BASE_DRIFT", "Read the active operation and regenerate the projection.")
    report.check("scope", digest(scope) == "44e63066dc897cf641d0e7ab2bfdb2300c20d6129c9bea303290f6ab92c73c22",
                 "SCOPE_DRIFT", "Restore the approved Processes-only scope.")
    expected = dict(old, status="CANDIDATO_READ_ONLY",
                    allowed=dict(old["allowed"], harness_reuse_scope_sha256=digest(scope)))
    for key in ("contract_code", "contract_path"):
        expected[key] = old[key].replace("v0.1", "v0.3")
    del expected["contract_sha"]
    report.check("candidate", candidate == dict(expected, contract_sha=digest(expected)),
                 "CONTRACT_DIFF", "Rebuild from v0.1 with only the scope binding and new identity.")
    expected["status"] = old["status"]
    report.check("projection", data["projected_contract_sha"] == digest(expected)
                 and data["projected_revision"] == "14786ba3333df699d909bd16a95758559547f09bbeb137c43bff973a0309e6a2",
                 "PROJECTION_DRIFT", "Recompute the active projection against the same base.")
    plan = data.get("step_plan", [])
    report.check("projection", digest(plan) == "18e8ac99f234e48f236058f4cbc33dd057dcfebb163ec0f7a7543e94c5f2bbb8",
                 "STEP_PLAN_DRIFT", "Reconcile classes and inputs against the 17 ordered steps.")
    seen = set()
    for row in plan:
        name = row["step_id"]
        report.check("scope", name not in seen and bool(row["inputs"]) and
                     set(row["inputs"]) <= seen | {"REQUEST", "SOURCE_REVISION", "CANDIDATE_TREE", "ALL_PRIOR"},
                     "STEP_INPUT_INVALID", f"Restore ordered upstream inputs for {name}.")
        seen.add(name)
    report.raise_if_failed()


def eligible(data, changed, verified):
    """Offline only. Verified means matched by the existing identity resolver."""
    verify(data)
    dirty = set(changed)
    result = set()
    for row in data["step_plan"]:
        name, inputs = row["step_id"], set(row["inputs"])
        if inputs & dirty or ("ALL_PRIOR" in inputs and dirty):
            dirty.add(name)
        if not row["never_reuse"]:
            if name in verified and name not in dirty:
                result.add(name)
            else:
                dirty.add(name)
    return result


class ContractTest(unittest.TestCase):
    def setUp(self):
        self.data = json.loads(Path(__file__).with_name("contract_v03.json").read_text())

    def test_successor(self):
        verify(self.data)

    def test_no_promotion_or_scope_expansion(self):
        self.data["candidate"]["allowed"]["automatic_promotion"] = True
        self.data["scope"]["reuse_targets"].append("OTHER")
        with self.assertRaises(ValidationFailed) as result:
            verify(self.data)
        self.assertGreaterEqual(len(result.exception.failures), 2)

    def test_candidate_digest_cannot_stand_for_projected_digest(self):
        self.data["projected_contract_sha"] = self.data["candidate"]["contract_sha"]
        with self.assertRaises(ValidationFailed):
            verify(self.data)


    def test_differential(self):
        all_steps = {r["step_id"] for r in self.data["step_plan"]}
        self.assertEqual(eligible(self.data, {"CANDIDATE_TREE"}, all_steps),
                         {"change_scope", "regression_plan"})
        self.assertEqual(eligible(self.data, {"regression_plan"}, all_steps), {"change_scope"})
        for changed in ("REQUEST", "SOURCE_REVISION", "change_scope"):
            self.assertFalse(eligible(self.data, {changed}, all_steps))
        self.assertFalse(eligible(self.data, set(), set()))
        self.assertFalse(eligible(self.data, set(), {"regression_plan"}))

    def test_forward_edge_and_judge_reuse_rejected(self):
        self.data["step_plan"][0]["inputs"] = ["close"]
        self.data["step_plan"][12]["never_reuse"] = False
        with self.assertRaises(ValidationFailed) as result:
            verify(self.data)
        self.assertGreaterEqual(len(result.exception.failures), 2)
