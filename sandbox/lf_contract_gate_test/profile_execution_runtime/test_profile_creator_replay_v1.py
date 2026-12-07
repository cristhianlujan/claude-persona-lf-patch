"""Offline tests of the Creator replay helper (no network, no GitHub, no DB)."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "scripts"))
import lf_profile_creator_replay as replay  # noqa: E402

OLD, NEW = "EXEC-LF-TEST-0000000002", "EXEC-LF-TEST-0000000003"


def request(payload):
    return {"schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1", "execution_id": OLD,
            "steps": [{"step_id": "canonical_design", "evidence_ref": "x", "evidence_payload": payload}]}


class ReplayTest(unittest.TestCase):
    def test_rebinds_every_path_blob_pair(self):
        data = {"files": [{"path": "a.md", "blob_sha": "old"}],
                "changed": [{"path": "profiles/p/a.md", "new_sha": "old"}],
                "case": {"input_path": "b.json", "input_blob_sha": "old"}}
        missing = set()
        replay.rebind_blobs(data, {"a.md": "A", "b.json": "B"}, "profiles/p", missing)
        self.assertEqual((data["files"][0]["blob_sha"], data["changed"][0]["new_sha"],
                          data["case"]["input_blob_sha"]), ("A", "A", "B"))
        self.assertEqual(missing, set())

    def test_unknown_path_is_reported_not_invented(self):
        data = {"path": "elsewhere.json", "blob_sha": "keep"}
        missing = set()
        replay.rebind_blobs(data, {"a.md": "A"}, "profiles/p", missing)
        self.assertEqual((data["blob_sha"], missing), ("keep", {"elsewhere.json"}))

    def test_string_rebinding_and_transport_parser(self):
        req = replay.walk_replace_strings(request({"ref": f"supabase://x/{OLD}/s"}), {OLD: NEW})
        parsed = replay.transport_parse("o/r", json.dumps(req))
        self.assertEqual((parsed["kind"], parsed["execution_id"]), ("CREATOR_STEP_BATCH", NEW))
        self.assertNotIn(OLD, json.dumps(req))

    def test_transport_rejects_reserved_fields(self):
        req = request({"step_result": "PASS"})
        with self.assertRaises(ValueError):
            replay.transport_parse("o/r", json.dumps(req))

    def test_resolve_anchor(self):
        self.assertEqual(replay.resolve({"a": [{"b": 7}]}, ["a", "0", "b"]), 7)


if __name__ == "__main__":
    unittest.main()
