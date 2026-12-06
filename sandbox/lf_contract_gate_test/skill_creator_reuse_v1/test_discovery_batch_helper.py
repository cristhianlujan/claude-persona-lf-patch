import unittest
from pathlib import Path
from discovery_batch_helper import prepare_discovery_batch

class BindingTests(unittest.TestCase):
    def setUp(self):
        self.rev = "a"*40
        self.env = {"GITHUB_SHA": self.rev, "GITHUB_WORKFLOW_SHA": self.rev, "GITHUB_RUN_ID": "12345"}
        self.req = {"execution_id":"PARENT","child_execution_id":"CHILD","steps":[{"step_id":"repo_inventory_full","evidence_payload":{"discovery_request":{"capabilities":[{"id":"OCR","need":"text","terms":["OCR"]}]}}}]}
    def discover(self, repo, rev, caps):
        return {"revision":rev,"capabilities":caps,"hits":[]}
    def call(self):
        return prepare_discovery_batch(self.req,self.env,Path("."),self.discover)
    def test_binding(self):
        r=self.call()
        self.assertEqual((r["execution_id"],r["child_execution_id"],r["workflow_sha"],r["run_id"]),("PARENT","CHILD",self.rev,"12345"))
    def test_legacy(self):
        self.req["steps"][0]["evidence_payload"]={}
        self.assertIsNone(self.call())
    def test_injection(self):
        self.req["steps"][0]["evidence_payload"]["discovery_snapshot"]={}
        with self.assertRaisesRegex(ValueError,"ASSERTION_INJECTION"): self.call()
    def test_wrong_step(self):
        self.req["steps"][0]["step_id"]="github_write"
        with self.assertRaisesRegex(ValueError,"STEP_SCOPE_INVALID"): self.call()
    def test_revision(self):
        self.env["GITHUB_WORKFLOW_SHA"]="b"*40
        with self.assertRaisesRegex(ValueError,"RUN_BINDING_INVALID"): self.call()
    def test_limit(self):
        self.discover=lambda repo,rev,caps:{"revision":rev,"capabilities":caps,"hits":["x"*45000]}
        with self.assertRaisesRegex(ValueError,"WIRE_LIMIT"): self.call()
if __name__=="__main__": unittest.main()
