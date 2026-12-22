"""Regression for competing UPDATE and expansion obligations on one baseline."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import compare_s26_profile_evolution_v1 as proof


class ScopePriority(unittest.TestCase):
    def test_paired_repair_does_not_admit_expansion(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            base, candidate = root / "base", root / "candidate"
            for tree in (base, candidate):
                tree.mkdir()
                (tree / "SKILL.md").write_text(tree.name)
            cases = root / "cases" / "example"
            runs = cases / "runs"
            runs.mkdir(parents=True)
            meter = proof.opc

            def case(name, **extra):
                data = dict(schema_version=meter.CASE_SCHEMA, profile_slug="example",
                            case_id=name, checks=[dict(id="ok", op="eq",
                            pointer="/validator/valid", value=True)], **extra)
                (cases / (name + ".case.json")).write_text(json.dumps(data))

            def run(name, tree, valid):
                key = name + tree.name
                data = dict(schema_version=meter.RUN_SCHEMA, profile_slug="example",
                            case_id=name, run_id=key, profile_tree_sha256=meter.tree_sha256(tree),
                            output={}, output_sha256=meter.canonical_sha256({}),
                            validator=dict(valid=valid), attestation="NONE")
                (runs / (key + ".json")).write_text(json.dumps(data))

            case("existing")
            case("future", scope_expansion=dict(baseline_tree_sha256=meter.tree_sha256(base),
                 parent_execution_id="EXEC-OTHER", request_sha256="a"*64, target_code="example"))
            floor = dict(dimensions={"d": {"pass": True}}, score=1, required=1)

            def compare():
                # Only S26 and the static binding are fixed. Real files, joins,
                # tree digests, operational checks and verdict are exercised.
                with patch.object(proof, "_load_evaluator"), patch.object(
                        proof, "_evaluate", return_value=floor), patch.object(
                        proof, "runtime_validator_binding_check", return_value={"status": "PASS"}):
                    return proof.compare(root, "example", base, candidate, cases.parent)

            run("existing", base, False)
            missing = compare()
            self.assertIn("SCOPE_EXPANSION_EXISTING_REGRESSION_UNMEASURED", missing["blocking_codes"])
            self.assertEqual(missing["operational"]["checks_total"], 0)
            run("existing", candidate, True)
            updated = compare()
            self.assertEqual(updated["technical_validation"], "PASS")
            op = updated["operational"]
            self.assertEqual(op["deferred_scope_expansion"], ["future"])
            self.assertEqual(op["scope_expansion"][0]["status"], "UNMEASURED")
            self.assertTrue(op["scope_expansion"][0]["admission_required"])
            self.assertEqual(op["checks_total"], 1)
            run("existing", base, True)
            self.assertIn("SCOPE_EXPANSION_CANDIDATE_CHECKS_INCOMPLETE", compare()["blocking_codes"])
            run("existing", base, False)
            run("future", candidate, False)
            self.assertIn("SCOPE_EXPANSION_CANDIDATE_CHECKS_INCOMPLETE", compare()["blocking_codes"])
            run("future", candidate, True)
            self.assertEqual(compare()["technical_validation"], "PASS")
            run("existing", base, True)
            run("existing", candidate, False)
            self.assertEqual(compare()["technical_validation"], "FAIL")


if __name__ == "__main__":
    unittest.main()
