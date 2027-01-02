"""Integration deltas. No Management API, effects, DB authority or credentials."""
import unittest
from unittest.mock import patch

from edge_operation_authority_probe_v1 import review_execution, diagnose
from test_edge_operation_authority_probe_v1 import records, TARGET
from test_edge_operation_step_judges_v1 import fixture, STEPS, A


class ReviewTest(unittest.TestCase):
    def setUp(self):
        self.a, self.steps = fixture()
        self.edits = {}

    def read(self, execution, step):
        assert execution == "EX-1"
        e = self.steps[step]
        a = dict(self.a)
        if step == "close":
            a["effect_state"] = "SUCCEEDED"
        a.update(self.edits.get(step, {}))
        return e, a, dict(actual=e, comparison_passed=True)

    def review(self, reader=None, typed=lambda _: True):
        return review_execution("EX-1", TARGET, A, read_step=reader or self.read,
                                validate_typed=typed)

    def test_exact_history_grants_nothing(self):
        r = self.review()
        self.assertEqual(r["verdict"], "PASS", r)
        self.assertEqual(tuple(r["domains"]), STEPS)
        self.assertFalse(r["can_deploy"] or r["effect_executed"])

    def test_mixed_executions_and_missing_provider_evidence(self):
        self.edits["human_authority"] = dict(execution_id="other")
        self.edits["effect_guard"] = dict(request_sha256="f"*64)
        self.edits["independent_readback"] = dict(provider_rollback_drill_executed=False)
        del self.steps["close"]
        r = self.review()
        self.assertEqual(r["verdict"], "FAIL")
        self.assertEqual([f["domain"] for f in r["failures"]],
                         ["human_authority", "effect_guard", "independent_readback", "close"])

    def test_g05_denial_precedes_step_judgment(self):
        with patch("sandbox.lf_contract_gate_test.edge_function_operation."
                   "edge_operation_step_judges_v1.validate_step") as judge:
            r = self.review(typed=lambda _: None)
            judge.assert_not_called()
        self.assertEqual(r["failure_count"], 8)

    def test_unchanged_pair_with_foreign_scope(self):
        self.edits["effect_guard"] = dict(effect_scope="foreign")
        self.steps["effect_guard"]["effect_scope"] = "foreign"
        self.assertEqual(self.review()["failures"][0]["code"], "EFFECT_TARGET")

    def test_r17_scoped_at_source(self):
        def read(table, params):
            if table == "lf_eventos":
                self.assertEqual(params["entidad_codigo"], "eq." + TARGET)
                self.assertEqual(params["entidad_tipo"], "eq.SUPABASE_EDGE_FUNCTION")
            return records()[table]
        self.assertFalse(diagnose(read, TARGET)["can_deploy"])



    def test_production_projection_keeps_router_and_runtime_gates(self):
        rows = records()
        rows["lf_operation_registry"][0].update(
            status="PRODUCCION_CONTROLADA", lifecycle_state_code="OP_OPERATIONAL")
        result = diagnose(lambda name, _: rows[name], TARGET)
        self.assertNotIn("OPERATION_NOT_OPERATIONAL", result["blockers"])
        self.assertIn("ROUTE_WRITE_NOT_AUTHORIZED", result["blockers"])
        self.assertIn("RUNTIME_EFFECT_DISABLED", result["blockers"])
        self.assertFalse(result["can_deploy"])

    def test_caller_effect_requires_caller_delta(self):
        from pathlib import Path
        import json
        import os
        import subprocess
        import tempfile
        import textwrap
        wf = ".github/workflows/lf-edge-deploy-credential-readback.yml"
        source = (Path(__file__).resolve().parents[3] / wf).read_text()
        job = source.split("  profile-merge-authority:", 1)[1].split("  native-profile-resume:", 1)[0]
        script = textwrap.dedent(job.split("        run: |\n", 1)[1])
        deploy = source.split("  deploy-caller:", 1)[1].split("    name:", 1)[0]
        self.assertIn("(github.event_name == 'push' || github.event_name == 'workflow_run') "
                      "&& needs.profile-merge-authority.outputs.approved == 'true'", deploy)
        # Run the workflow shell with stubbed GitHub responses, without tokens.
        mock = """
        gh() {
          case "$*" in
            */compare/*) echo "$COMPARE" ;;
            */commits/*) echo "$PRS" ;;
            *files*) echo "$FILES" ;;
            *) return 2 ;;
          esac
        }
        """
        for event in ["push", "workflow_run"]:
            for path, allowed in [
                (wf, False),
                ("sandbox/lf_contract_gate_test/edge_function_operation/edge_bundle_rollback_rehearsal_v1.py", False),
                ("supabase/functions/input-governance-validator-v1/index.ts", False),
                ("supabase/functions/lf-profiles-governance-caller-v1/caller.ts", True),
            ]:
                with self.subTest(event=event, path=path), tempfile.TemporaryDirectory() as tmp:
                    output = Path(tmp) / "out"
                    files = [dict(filename=path)]
                    env = dict(PATH=os.environ["PATH"], RUNNER_TEMP=tmp, GITHUB_OUTPUT=str(output),
                               GITHUB_EVENT_NAME=event, GITHUB_REPOSITORY="test/repo", GITHUB_SHA=A,
                               GITHUB_REF="refs/heads/main", BEFORE_SHA="b"*40, SOURCE_RESULT="success",
                               SOURCE_SHA="c"*40, FILES=json.dumps(files),
                               COMPARE=json.dumps(dict(status="ahead", files=files,
                                                       merge_base_commit=dict(sha="b"*40))),
                               PRS=json.dumps([dict(number=1, merged_at="now", merge_commit_sha=A,
                                                    base=dict(ref="main"))]))
                    subprocess.run(["bash", "-c", mock + script], env=env, check=True)
                    self.assertEqual(output.read_text().splitlines()[-1], "approved=" + str(allowed).lower())


if __name__ == "__main__":
    unittest.main()
