import json
import tempfile
import unittest
from pathlib import Path
import importlib.util

ROOT = Path(__file__).resolve().parents[3]
MOD_PATH = ROOT / "scripts" / "lf_saly_creative_ops_contract.py"
spec = importlib.util.spec_from_file_location("creative_ops_contract", MOD_PATH)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class CreativeOpsDirectV1Test(unittest.TestCase):
    def event(self, request):
        return {
            "issue": {"number": 4879},
            "comment": {
                "author_association": "OWNER",
                "user": {"login": "cristhianlujan"},
                "body": "LF_CREATIVE_OPS_V1\n" + json.dumps(request, separators=(",", ":")),
            },
        }

    def parse(self, request):
        with tempfile.TemporaryDirectory() as td:
            ev = Path(td) / "event.json"
            out = Path(td) / "request.json"
            ev.write_text(json.dumps(self.event(request)), encoding="utf-8")
            mod.parse_event(ev, out)
            return json.loads(out.read_text(encoding="utf-8"))

    def test_begin_contract(self):
        got = self.parse({
            "action": "BEGIN",
            "order_id": 22,
            "worker_ref": "GPT_NATIVE_TEST",
            "idempotency_key": "SALY-22-DIRECT-TEST",
        })
        self.assertEqual(got["issue_number"], 4879)
        self.assertEqual(got["request"]["action"], "BEGIN")

    def test_reserve_contract(self):
        got = self.parse({
            "action": "RESERVE",
            "run_id": 22,
            "archive_reported_sha256": "a" * 64,
            "request_key": "SALY-22-ARCHIVE-1",
        })
        self.assertEqual(got["request"]["action"], "RESERVE")
        self.assertEqual(got["request"]["archive_reported_sha256"], "a" * 64)

    def test_arbitrary_sql_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "CREATIVE_OPS_REQUEST_NOT_ALLOWED"):
            self.parse({
                "action": "BEGIN",
                "order_id": 22,
                "worker_ref": "GPT_NATIVE_TEST",
                "idempotency_key": "SALY-22-DIRECT-TEST",
                "sql": "update saly.creative_orders set status='TERMINADO'",
            })

    def test_arbitrary_rpc_is_rejected_recursively(self):
        with self.assertRaisesRegex(ValueError, "CREATIVE_OPS_REQUEST_NOT_ALLOWED"):
            self.parse({
                "action": "RECORD_DELIVERY",
                "run_id": 22,
                "delivery_receipt": {"rpc": "anything"},
            })

    def test_non_owner_is_rejected(self):
        event = self.event({"action":"READBACK","run_id":22})
        event["comment"]["user"]["login"] = "attacker"
        with tempfile.TemporaryDirectory() as td:
            ev = Path(td) / "event.json"
            out = Path(td) / "request.json"
            ev.write_text(json.dumps(event), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "CREATIVE_OPS_OWNER_NOT_ALLOWED"):
                mod.parse_event(ev, out)

    def test_edge_has_one_fixed_rpc_and_no_db_password(self):
        edge = (ROOT / "supabase/functions/lf-saly-creative-ops-gateway-v1/index.ts").read_text()
        self.assertIn("/rpc/lf_saly_creative_ops_dispatch_v1", edge)
        self.assertEqual(edge.count("/rest/v1/rpc/"), 1)
        self.assertNotIn("DB_PASSWORD", edge)
        self.assertIn("workflow_ref", edge)
        self.assertIn("OIDC_CLAIMS_NOT_ALLOWED", edge)

    def test_migration_calls_governed_primitives(self):
        sql = (ROOT / "supabase/migrations/20261130000000_lf_saly_creative_ops_direct_v1.sql").read_text()
        for token in (
            "creative_queue_claim_by_id_v1",
            "creative_queue_admit_run_v1",
            "creative_native_render_wire_v1",
            "creative_queue_record_delivery_v1",
            "creative_queue_release_v1",
        ):
            self.assertIn(token, sql)
        self.assertIn("CREATIVE_OPS_ACTION_NOT_ALLOWED", sql)
        self.assertIn("REVOKE ALL", sql)

if __name__ == "__main__":
    unittest.main()
