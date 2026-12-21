from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from transversal_assets.professional_quality.source import assess_execution


class Source(unittest.TestCase):
    def setUp(self):
        self.row = dict(id="A", profile="P", producer="S", candidate={"status": "RETURN"},
                        action="READ", revision="r", evidence_ref="R", candidate_digest="D",
                        linked=True, rules=["grounding"], registry_sha256="h",
                        schema_version="test", skill_output={"evidence_schema_version": "test"})
        self.case = dict(execution="A", profile="P", nodes=["GLOBAL"], required_rules=["grounding"],
                         dependencies={"S": dict(producer="S", action="READ", revision="r",
                                                  receipt="R", source_digest="D")},
                         case="test", rubric="v1", decision_key="status", expected_decision="RETURN",
                         decision_effect="BLOCK", checks={"decision": dict(dimension="authority",
                             fact="status", source="case", action="Return", dependency="S",
                             effect="BLOCK", expected="RETURN")})

    def read(self, sql, params):
        if "fn_lf_typed_evidence_payload_valid_v3" in sql:
            return [{"ok": True}]
        return [self.row]

    def test_typed_fixture(self):
        self.assertEqual(assess_execution(self.case, self.read)["quality"], "PASS")

    def test_missing_schema(self):
        self.row["schema_version"] = None
        self.assertEqual(assess_execution(self.case, self.read)["quality"], "UNVERIFIED")

    def test_all_domains(self):
        self.row.update(id="B", rules=[], linked=False, schema_version=None)
        result = assess_execution(self.case, self.read)
        self.assertEqual(len(result["validation"]["failures"]), 4)
        self.assertEqual(result["findings"], [])

    def test_g05_denied(self):
        def denied(sql, params):
            if len(params) == 3:
                raise PermissionError()
            return [self.row]
        self.assertEqual(assess_execution(self.case, denied)["quality"], "UNVERIFIED")


if __name__ == "__main__":
    unittest.main()
