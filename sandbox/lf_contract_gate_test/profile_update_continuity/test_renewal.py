import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import lf_profile_renewal as renewal
from scripts import lf_profile_update_run as updater


class Renewal(unittest.TestCase):
    def setUp(self):
        self.profile = "PERFIL-TEST"
        previous, merge, commit = "a"*40, "b"*40, "c"*40
        self.state = dict(commit=commit, merge_sha=merge, execution_id="EXEC-1",
                          compare_run="123", compare={"proof_sha256": "d"*64},
                          continuity_readback={"trees": {"merged": merge},
                                               "changed_paths": ["manifest.json"]})
        self.c = renewal.checkpoint(self.profile, "test", self.state)
        steps = {k: {"clean": True, "ref": "ref"} for k in (
            "github_readback", "deterministic_validation", "semantic_judge",
            "regression_after", "post_merge_reconcile", "close", "report_output")}
        steps["github_readback"]["commit"] = commit
        steps["deterministic_validation"].update(technical="PASS", proof="d"*64, ref="actions-run:123")
        steps["post_merge_reconcile"]["merge"] = merge
        self.row = dict(profile=self.profile, execution="EXEC-1", slug="test", steps=steps,
                        qualified_commit=previous, qualified_tree=previous, qualification="q",
                        entry="f"*40, asset_entry="f"*40, descriptor="CURRENT",
                        executor={"admitted": False}, eligibility={"eligible": False})
        def tree(sha):
            return dict(truncated=False, tree=[
                dict(path="profiles/test", type="tree", sha=sha),
                dict(path="profiles/test/SKILL.md", type="blob", mode="100644", sha="f"*40),
                dict(path="profiles/test/manifest.json", type="blob", mode="100644", sha=sha),
                dict(path="profiles/test/existing", type="blob", mode="100644", sha=sha)])
        ran = patch.object(renewal, "canary", return_value={"status": "PASS", "note": "it's"})
        ran.start()
        self.addCleanup(ran.stop)
        self.data = {"branches/main": {"commit": {"sha": merge}},
                     "actions/runs/123": dict(conclusion="success", name="proof " + commit,
                                              path=".github/workflows/lf-profile-evolution-proof.yml")}
        for ref in (previous, merge, commit):
            self.data["git/trees/"+ref+"?recursive=1"] = tree(previous if ref == previous else merge)

    def resolve(self):
        return renewal.resume(self.c, lambda _: [self.row], self.data.__getitem__, "GPT_NATIVE")

    def test_accumulated_delta_and_replay(self):
        result = self.resolve()
        self.assertEqual(result, self.resolve())
        self.assertEqual(result["affected"], ["existing", "manifest.json"])
        self.assertEqual(result["unchanged"], 1)
        self.assertIn("RECOVER_BOUND_SEMANTIC_JUDGE_STEP", result["pending"])
        self.assertEqual(len(result["evidence"]), 7)

    def test_live_readback_only(self):
        self.row.update(qualified_tree=self.c["tree"], qualified_commit=self.c["merge"],
                        eligibility={"eligible": True})
        self.assertEqual(self.resolve()["pending"], ["VERIFY_EXECUTOR_ADMISSION"])
        self.row["executor"]["admitted"] = True
        self.assertEqual(self.resolve()["status"], "VERIFIED")

    def test_multiple_failures(self):
        self.row["steps"]["close"]["clean"] = False
        self.row["steps"]["regression_after"]["clean"] = False
        with self.assertRaises(ValueError) as err:
            self.resolve()
        self.assertEqual(len(err.exception.args[0]), 2)

    def test_train_request_is_deterministic_and_contains_no_approval(self):
        self.assertNotIn("train_request", self.resolve())
        self.row.update(reviews=1, authorized=True, successor=True, issued=True)
        req = self.resolve()["train_request"]
        self.assertEqual(req, renewal.train_request(self.c))
        self.assertIn("lf_profile_renewal_issue_v1", req["sql"])
        self.assertNotIn("UPDATE public", req["sql"])
        self.assertIn("lf_profile_support_train_v1", req["sql"])
        with self.assertRaises(ValueError):
            renewal.train_request({**self.c, "profile": "P'"})

    def test_superseded_update_is_never_applied(self):
        self.row["current_update"] = "EXEC-NEW"
        with self.assertRaisesRegex(ValueError, "latest governed update"):
            self.resolve()

    def test_drift(self):
        self.data["actions/runs/123"]["conclusion"] = "failure"
        self.c["tree"] = "0"*40
        with self.assertRaises(ValueError) as err:
            self.resolve()
        self.assertEqual(len(err.exception.args[0]), 2)

    def test_resume_does_not_reopen(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "state"
            path.write_text(json.dumps(dict(self.state, closed=True, formalization_renewal=self.c)))
            output = io.StringIO()
            with patch.object(updater, "run", side_effect=AssertionError), contextlib.redirect_stdout(output):
                rc = updater.main(["--state", str(path), "--target-code", self.profile,
                                   "--slug", "test", "--candidate-dir", tmp])
            self.assertEqual(rc, 0)
            self.assertEqual(json.loads(output.getvalue())["status"], "SOURCE_CLOSED_CONTINUE_RENEWAL")

    def test_serial_train_and_replay(self):
        calls = []
        self.row.update(reviews=1, authorized=True)
        def train(req):
            calls.append(req["migration_name"].split("_")[2])
            if len(calls) == 1:
                self.row.update(successor=True)
            elif len(calls) == 2:
                self.row.update(issued=True)
            else:
                self.row.update(qualified_tree=self.c["tree"], qualified_commit=self.c["merge"],
                                eligibility={"eligible": True}, executor={"admitted": True})
        for _ in range(2):
            out = renewal.resume(self.c, lambda _: [self.row], self.data.__getitem__, "GPT_NATIVE", train=train)
            self.assertEqual(out["status"], "VERIFIED")
        self.assertEqual(calls, ["qualification", "evidence", "formalization"])

    def test_wait_and_resume(self):
        self.row.update(reviews=1)
        self.assertNotIn("RECOVER_BOUND_SEMANTIC_JUDGE_STEP", self.resolve()["pending"])
        self.assertEqual(self.resolve()["phase"], "WAIT_AUTHORITY")
        self.row.update(authorized=True, successor=True)
        self.assertIn("lf_profile_evidence_apply_", self.resolve()["train_request"]["migration_name"])
        sql = self.resolve()["train_request"]["sql"]
        self.assertLess(sql.index("lf_profile_renewal_canary_v1"), sql.index("lf_profile_renewal_emit_v1"))
        self.assertIn("it''s", sql)
        with self.assertRaisesRegex(ValueError, "canary"):
            renewal.train_request(self.c, "EVIDENCE")
        self.row.update(reviews=2)
        self.assertNotIn("train_request", self.resolve())
