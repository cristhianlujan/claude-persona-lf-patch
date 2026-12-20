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
    report.raise_if_failed()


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
