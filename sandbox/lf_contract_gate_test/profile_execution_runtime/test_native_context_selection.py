import copy
import unittest

from scripts.lf_profile_native_context import prepare_step50, from_checkpoint
from scripts.lf_profile_evidence_transport import expand


class Context(unittest.TestCase):
    def setUp(self):
        self.rows = [dict(skill_run_id=r, parent_execution_id="now", profile_code="p",
                          skill_code="s", input_sha256="1"*64, status="COMPLETED",
                          evidence_ref="SKILLRUN:"+r+":"+"2"*64, output={"msg": "a"*2048})
                     for r in ("one", "two")]
        self.snap = dict(execution_id="now", profile_code="p", eligible=True,
                         required_runs=["one", "two"], receipts=self.rows,
                         phase="NATIVE_MODEL_INPUT_READY")
        self.lesson = dict(codigo="x", prevencion="y", validacion="z")

    def render(self, count=len, reuse=None):
        return prepare_step50("now", "p", lambda *_: self.snap, {"s": "desc"},
                              self.lesson, count, resolve_reuse=reuse)

    def test_cursor(self):
        cursor = dict(phase="NATIVE_MODEL_INPUT_READY", next_step="execute_profile",
                      required_input="NATIVE_PROFILE_RAW_OUTPUT", execution_id="now", profile_code="p")
        def query(sql):
            self.assertIn("status='IN_PROGRESS'", sql)
            self.assertIn("s.selection_sha256", sql)
            return [self.snap]
        args = ({"s": "desc"}, self.lesson, len)
        self.assertIn("pool", from_checkpoint(cursor, ["one", "two"], query, *args))
        for ids in (["a'"], ["one", "one"]):
            with self.assertRaises(ValueError):
                from_checkpoint(cursor, ids, query, *args)
        with self.assertRaises(ValueError):
            from_checkpoint(cursor, ["one"], lambda _: [], *args)

    def test_ig_proposal_uses_only_current_selection(self):
        cursor = dict(phase="NATIVE_MODEL_INPUT_READY", next_step="execute_profile",
                      required_input="NATIVE_PROFILE_RAW_OUTPUT", execution_id="now",
                      profile_code="p", input_governance_proposal={"effect_authority": True})
        snap = dict(self.snap, required_runs=[], receipts=[])
        def read():
            return from_checkpoint(cursor, [], lambda _: [snap], None, None, None)
        self.assertEqual(read(), {"receipts": []})
        for target in ("MODULE", "PROCESS", "FLOW", "API"):
            with self.subTest(target=target):
                snap["ig_proposals"] = [dict(target_type=target, candidate_set_sha256="a"*64,
                                             bound=True, unrelated="private")]
                self.assertEqual(read(), {"receipts": [], "input_governance_proposal": {
                    "policy_code": "LF-IG-OBJECT-REVIEW-V1", "target_type": target,
                    "candidate_set_sha256": "a"*64, "action": "REVIEW_INPUT_GOVERNANCE_APPLICABILITY",
                    "effect_authority": False, "production_authorized": False}})

    def test_ig_proposal_requires_unique_bound_finding(self):
        hit = dict(target_type="API", candidate_set_sha256="a"*64, bound=True)
        for bad in ([hit, hit], [dict(hit, bound=False)], [dict(hit, target_type="PANTALLA")],
                    [dict(hit, candidate_set_sha256="stale")], [None], None):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.snap["ig_proposals"] = bad
                self.render()

    def test_ig_preserves_transport_and_module_resolution(self):
        original = expand(self.render())
        self.snap["ig_proposals"] = [dict(target_type="MODULE", candidate_set_sha256="f"*64, bound=True)]
        compact = self.render()
        self.assertIn("pool", compact)
        self.snap["module_resolution"] = {"status": "UNRESOLVED"}
        context = self.render()
        self.assertEqual(context.pop("module_resolution"), self.snap["module_resolution"])
        self.assertEqual(context, expand(compact))
        self.assertEqual(context["receipts"], original["receipts"])

    def test_roundtrip(self):
        old = copy.deepcopy(self.snap)
        result = self.render()
        self.assertEqual(len(result["pool"]), 1)
        self.assertEqual([r["skill_run_id"] for r in expand(result)["receipts"]], ["one","two"])
        self.assertEqual(self.snap, old)

    def test_fallback(self):
        for count in (None, lambda _: 1, lambda _: -5):
            self.assertNotIn("pool", self.render(count))
        self.rows[1]["output"] = {"different": True}
        self.assertNotIn("pool", self.render())

    def test_missing_or_revoked(self):
        for key, value in (("eligible", False), ("profile_code", "other"),
                           ("required_runs", ["one"]), ("phase", "COMPLETED")):
            with self.subTest(key=key):
                old = self.snap[key]
                self.snap[key] = value
                with self.assertRaises(ValueError):
                    self.render()
                self.snap[key] = old

    def test_prior_must_be_rebound(self):
        self.rows[0]["parent_execution_id"] = "old"
        with self.assertRaises(ValueError):
            self.render()
        scope = dict(tenant="t", purpose="p", revision="r", authority="a", skill_code="s",
                     input_sha256="1"*64, scope="limited", policy_revision="v")
        binding = dict(source=scope, target=scope.copy(), origin="old", destination="now",
                       evidence_ref=self.rows[0]["evidence_ref"])
        self.assertIn("pool", self.render(reuse=lambda *_: binding))
        for key in scope:
            binding["target"] = {**scope, key: "changed"}
            with self.assertRaises(ValueError):
                self.render(reuse=lambda *_: binding)

    def test_all_invalid_receipts(self):
        for r in self.rows:
            r["status"] = "BLOCKED"
        with self.assertRaises(ValueError) as error:
            self.render()
        self.assertEqual(len(error.exception.args[0]), 2)



class ExternalReadback(unittest.TestCase):
    def test_bound_sources_are_not_claims(self):
        import json
        import runpy
        from pathlib import Path
        from scripts.lf_profile_native_context import resolved_evidence
        profile = Path(__file__).resolve().parents[3] / "profiles/process_architect"
        validate = runpy.run_path(str(profile / "validators/runtime_output.py"))["validate"]
        payload = json.loads((profile / "examples/good_output.json").read_text())
        refs = ["actions://a/b/runs/1/artifact/report/out.json",
                "supabase://public.example/E", "github://a/b@" + "a"*40 + "/proof.json"]
        for item, ref in zip(payload["evidence_map"], refs, strict=True):
            item["source_ref"] = ref
        payload["process"]["decisions"][0]["rule_ref"] = refs[0]
        def read(execution, ref):
            self.assertEqual("E", execution)
            return (profile / "fixtures/happy_path/input.json").read_bytes()
        evidence = resolved_evidence("E", refs, read_artifact=read, read_step=read, read_blob=read)
        self.assertTrue(validate(payload, resolved_source_refs=evidence)["valid"])
        del evidence[refs[0]]
        evidence[refs[1]]["content"] += " "
        self.assertEqual(validate(payload, resolved_source_refs=evidence)["errors"],
                         ["EVIDENCE_SOURCE_UNRESOLVED:0", "EVIDENCE_SOURCE_UNRESOLVED:1"])


    def test_same_run_inline(self):
        import hashlib
        import json
        import runpy
        from pathlib import Path
        profile = Path(__file__).resolve().parents[3] / "profiles/process_architect"
        runtime = runpy.run_path(str(profile / "validators/runtime_output.py"))
        payload = json.loads((profile / "examples/good_output.json").read_text())
        ref = "inline://output#/process/as_is"
        payload["evidence_map"] = [{"source_ref": ref, "supports": ["process.as_is"]}]
        payload["process"]["decisions"][0]["rule_ref"] = ref
        raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
        digest = hashlib.sha256(raw).hexdigest()
        gate = runtime["validate"](payload, raw_output_sha256=digest)
        self.assertTrue(gate["valid"], gate)
        self.assertEqual(runtime["evaluate"](payload, gate)["status"], "PASS")
        payload["process"]["as_is"] += " changed"
        errors = runtime["validate"](payload, raw_output_sha256=digest)["errors"]
        self.assertIn("SOURCE_SHA_MISMATCH:raw_output", errors)
        self.assertIn("EVIDENCE_SOURCE_UNRESOLVED:0", errors)


if __name__ == "__main__":
    unittest.main()
