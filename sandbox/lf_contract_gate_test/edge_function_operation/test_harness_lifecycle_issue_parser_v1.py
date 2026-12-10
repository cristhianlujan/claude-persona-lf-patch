"""Contract: Harness lifecycle requests use the same governed Issue/OIDC lane; the body carries no authority."""
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[3]
os.environ.setdefault("LF_PROFILE_EDGE_URL","https://test-only.invalid")
spec=importlib.util.spec_from_file_location("governed_native_receiver_harness",ROOT/"scripts/lf_profile_native_resume.py")
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
REPO="cristhianlujan/claude-persona-lf-patch"

class HarnessLifecycleIssue(unittest.TestCase):
    def parse(self,body):
        event={"action":"labeled","label":{"name":"lf-profile-resume-governed"},
               "issue":{"state":"open","repository_url":"https://api.github.com/repos/"+REPO,"body":json.dumps(body)}}
        with tempfile.TemporaryDirectory() as tmp:
            f=Path(tmp)/"event.json"; f.write_text(json.dumps(event),encoding="utf8")
            with patch.dict(os.environ,{"LF_PROFILE_RESUME_REQUEST_MODE":"ISSUE","GITHUB_EVENT_NAME":"issues",
                                        "GITHUB_EVENT_PATH":str(f),"GITHUB_REPOSITORY":REPO}):
                return mod.governed_request()

    def test_claim_and_decide_are_transported(self):
        r=self.parse({"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"dispatch_claim","lane":"GPT_NATIVE","owner":"gpt:s1"})
        self.assertEqual(r,{"kind":"HARNESS_LIFECYCLE","payload":{"op":"dispatch_claim","lane":"GPT_NATIVE","owner":"gpt:s1"}})
        r=self.parse({"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"transition_decide","execution_id":"EXEC-X",
                      "step_id":"intake","event":"PRODUCE","facts":{"f":True},"evidence_refs":{"f":"github://x/1"}})
        self.assertEqual(r["payload"]["op"],"transition_decide")

    def test_authority_fields_and_unknown_ops_are_refused(self):
        for extra in ({"authority_receipt_ref":"x://y"},{"request_sha256":"a"*64},{"service_role":"k"}):
            with self.assertRaises(ValueError):
                self.parse({"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"dispatch_status",**extra})
        with self.assertRaises(ValueError):
            self.parse({"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"dispatch_enqueue"})

if __name__=="__main__":
    unittest.main()
