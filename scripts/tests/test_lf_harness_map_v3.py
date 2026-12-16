import copy
import importlib.util
import io
import json
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("harness_map", HERE.parent / "lf_harness_map_v3.py")
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)

class MapTests(unittest.TestCase):
    def setUp(self):
        self.pulls = json.loads((HERE / "fixtures/lf_harness_map_v3.json").read_text())
    def change(self, idx, **updates):
        pr = self.pulls[idx]
        data = MOD.parse(pr["body"])
        data.update(updates)
        pr["body"] = MOD.START + "\n" + json.dumps(data) + "\n" + MOD.END
    def test_fixture(self):
        result = MOD.classify(self.pulls)
        self.assertEqual(result["classified"], 2)
        self.assertEqual(result["unclassified"], [3])
        self.assertEqual(result["issues"], [])
    def test_final_unique_block(self):
        body = self.pulls[0]["body"]
        for invalid in (body + "\nother text", body + body, MOD.END + MOD.START):
            with self.assertRaises(ValueError):
                MOD.parse(invalid)
        with self.assertRaises(ValueError):
            MOD.parse(body.replace('"schema_version":3', '"schema_version":3,"schema_version":3'))
    def test_wrong_primary(self):
        self.change(0, primary_block="H")
        self.assertEqual(MOD.classify(self.pulls)["issues"][0]["code"], "INVALID_MAP")
    def test_label_mismatch(self):
        self.pulls[0]["labels"] = []
        self.assertEqual(MOD.classify(self.pulls)["issues"][0]["code"], "LABEL_MISMATCH")
    def test_reference_not_open(self):
        self.change(0, depends_on=["PR#999"])
        self.assertIn("TARGET_NOT_OPEN", {x["code"] for x in MOD.classify(self.pulls)["issues"]})
    def test_cycle_and_self(self):
        self.change(1, depends_on=["PR#1"])
        self.assertIn("RELATION_CYCLE", {x["code"] for x in MOD.classify(self.pulls)["issues"]})
        self.change(1, depends_on=["PR#2"])
        self.assertIn([2], [x["prs"] for x in MOD.classify(self.pulls)["issues"] if x["code"]=="RELATION_CYCLE"])
    def test_absorption(self):
        self.change(0, decision="absorbe", absorbed_by="PR#2", depends_on=[])
        self.assertEqual(MOD.parse(self.pulls[0]["body"])["absorbed_by"], "PR#2")
        self.change(0, absorbed_by=None)
        with self.assertRaises(ValueError):
            MOD.parse(self.pulls[0]["body"])
    def test_receipt_schema_optional(self):
        self.assertNotIn("receipt_schema", MOD.parse(self.pulls[1]["body"]))
        self.change(1, receipt_schema=["test-evidence/v2"])
        self.assertEqual(MOD.parse(self.pulls[1]["body"])["receipt_schema"], ["test-evidence/v2"])
        self.assertEqual(MOD.classify(self.pulls)["issues"], [])
        valid = MOD.parse(self.pulls[1]["body"])
        for extra in ({"receipt_schema": []}, {"receipt_schema": "test-evidence/v2"},
                      {"receipt_schema": ["x", "x"]}, {"receipt_schema": [""]},
                      {"receipt_schema": [3]}, {"unknown_field": 1}):
            body = MOD.START + "\n" + json.dumps({**valid, **extra}) + "\n" + MOD.END
            with self.assertRaises(ValueError):
                MOD.parse(body)
    def test_out_of_map_is_listed_not_blocking(self):
        self.pulls[2]["labels"] = [{"name": "fuera-de-mapa"}]
        self.pulls[2]["body"] = "texto\nfuera-de-mapa: solo documentación externa al Harness\n"
        result = MOD.classify(self.pulls)
        self.assertEqual(result["out_of_map"], [{"pr": 3, "reason": "solo documentación externa al Harness"}])
        self.assertEqual(result["issues"], [])
        self.assertEqual(result["unclassified"], [3])
        self.pulls[2]["body"] = "sin motivo"
        self.assertEqual(MOD.classify(self.pulls)["out_of_map"], [{"pr": 3, "reason": None}])
        self.pulls[2]["labels"] = []
        self.assertEqual(MOD.classify(self.pulls)["out_of_map"], [])
    def test_readonly_pagination(self):
        requests = []
        def opener(req, timeout):
            requests.append(req)
            page = len(requests)
            batch = [{"number": n, "state": "open"} for n in range(1,101)] if page == 1 else [{"number":101,"state":"open"}]
            return io.BytesIO(json.dumps(batch).encode())
        self.assertEqual(len(MOD.fetch_open("owner/repo", "fixture", opener)), 101)
        self.assertEqual([r.get_method() for r in requests], ["GET", "GET"])
        self.assertTrue(requests[1].full_url.endswith("page=2"))

if __name__ == "__main__":
    unittest.main()
