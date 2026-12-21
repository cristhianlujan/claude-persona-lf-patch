import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from compare import HERE, compare, digest


class Quality(unittest.TestCase):
    def setUp(self):
        self.pack = json.loads((HERE / "cases.json").read_text())
        self.source = (HERE.parents[3] / self.pack["source"]).read_bytes()
        self.records = json.loads((HERE / "reports.json").read_text())

    def test_history(self):
        for i in range(len(self.records)):
            out = compare(self.pack, self.pack["cases"][i], self.records[i], self.source)
            self.assertEqual(out["score"], 0)
            self.assertEqual(out["verdict"], "FAIL")
            self.assertEqual(len(out["blockers"]), 4)
            self.assertEqual([x["code"] for x in out["findings"]],
                             ["process.nodes", "process.transitions", "process.decisions", "mapa"])

    def test_multiple_and_no_review(self):
        r = self.records[1]
        raw = r["raw"].replace("16 transiciones", "15 transiciones").replace(
            "opcional en IMPORT_OFFERS", "obligatorio en IMPORT_OFFERS").replace(
            "#/screen_links", "#/wrong")
        r.update(raw=raw, sha256=digest(raw.encode()), review=None)
        case = dict(self.pack["cases"][1], judgment=True)
        out = compare(self.pack, case, r, self.source)
        self.assertEqual(out["counts"]["sources"], [4, 5])
        self.assertEqual(out["counts"]["errors"], [3, 5])
        self.assertIsNotNone(out["score"])

    def test_each_mandatory_component(self):
        case, record = self.pack["cases"][0], self.records[0]
        doc = json.loads(record["raw"])
        flow = doc["process"]
        flow.update(nodes=["A", "B"], decisions=["D"], transitions=json.loads(self.source)["transitions"])

        def evaluate():
            raw = json.dumps(doc, ensure_ascii=False)
            candidate = dict(record, raw=raw, sha256=digest(raw.encode()))
            return compare(self.pack, case, candidate, self.source)

        self.assertEqual(evaluate()["score"], 100)
        for key in ("nodes", "decisions", "transitions"):
            original = flow.pop(key)
            for value in (None, [], "texto", [None]):
                if value is not None:
                    flow[key] = value
                out = evaluate()
                self.assertEqual((out["verdict"], out["score"]), ("FAIL", 0))
                self.assertIn("process." + key, out["blockers"])
            flow[key] = original
        flow["transitions"].pop()
        self.assertEqual(evaluate()["blockers"], ["mapa"])
        self.assertEqual(evaluate()["score"], 0)

    def test_integrity(self):
        r = dict(self.records[0], raw="{}", input="otro")
        out = compare(self.pack, self.pack["cases"][0], r, b"{}")
        self.assertIsNone(out["score"])
        self.assertTrue({"source", "input", "candidate"} <= {x["code"] for x in out["findings"]})

    def test_transfer(self):
        src = b'{"currency":"PEN"}'
        pack = dict(type="quote", version=1, digest=digest(src))
        case = dict(execution="test", input="Moneda", fields=["currency"],
                    sources={"quote#/currency": "currency"}, expected=[["currency", "currency", "^PEN$"]],
                    errors=[["other", "USD"]])
        raw = json.dumps(dict(currency="PEN", evidence_map=[
            dict(source_ref="quote#/currency", supports=["currency"])]))
        r = dict(pack, execution="test", input="Moneda", raw=raw, sha256=digest(raw.encode()))
        self.assertEqual(compare(pack, case, r, src)["score"], 100)
        case["judgment"] = True
        self.assertIsNone(compare(pack, case, r, src)["score"])


if __name__ == "__main__":
    unittest.main()
