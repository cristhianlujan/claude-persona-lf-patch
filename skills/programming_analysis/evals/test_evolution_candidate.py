import copy
import hashlib
import json
import tempfile
import unittest
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"runtime"))
import entregar_candidato as candidate
import test_entrega as legacy

class Evolution(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder=Path(self.tmp.name)
        for name,value in legacy.FICHA.items():
            (self.folder/name).write_text(json.dumps(value))
        self.traces=copy.deepcopy(legacy.TRAZAS)
        self.nucleus=copy.deepcopy(legacy.NUCLEO)
        self.sources={"facts":[{"regla":"P-01","version":2,"hecho":"FACT-1","tipo_dato":"number","unidad":"veces","descripcion":"Cantidad que devuelve el servicio"}],
                      "tests":[{"regla":"P-01","version":2},{"regla":"P-02","version":1}]}
        self.pin()
    def pin(self):
        rows=[{"file":p.name,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(self.folder.glob("*.json")) if p.name!="SOURCE_PIN.json"]
        (self.folder/"SOURCE_PIN.json").write_text(json.dumps({"files":rows}))
    def run_candidate(self):
        return candidate.evaluate(self.folder,self.traces,self.nucleus,self.sources)
    def codes(self,r):
        return {x["code"] for x in r["validation_report"]["failures"]}
    def test_no_checkout_and_no_false_judgment(self):
        r=self.run_candidate()
        self.assertEqual(r["judge_step_70"],"NOT_INVOKED")
        self.assertFalse(r["effect_authority"])
        self.assertNotEqual(r["validation_report"]["verdict"],"PASS")
        self.assertIn("FACT_ORIGIN_UNVERIFIED",self.codes(r))
        self.assertNotIn("PIN_FILE_SET_MISMATCH",self.codes(r))
    def test_pin_tamper_and_full_failure_set(self):
        (self.folder/"effective_rules.json").write_text("{}")
        r=self.run_candidate()
        self.assertIn("PIN_BYTES_MISMATCH",self.codes(r))
        self.assertIn("FACT_ORIGIN_UNVERIFIED",self.codes(r))
    def test_unpinned_extra(self):
        (self.folder/"extra.json").write_text("{}")
        self.assertIn("PIN_FILE_SET_MISMATCH",self.codes(self.run_candidate()))
    def test_deferred_requires_lf_authority(self):
        (self.folder/"decision_asof.json").write_text('{"deferred":[{"code":"unverified"}]}')
        self.pin()
        self.assertIn("DEFERRED_COMPETENT_AUTHORITY_REQUIRED",self.codes(self.run_candidate()))
    def test_calculated_origin_is_not_forced_physical(self):
        f=self.sources["facts"][0]
        f["origin"]={"kind":"SERVICE","ref":"service:synthetic:v1"}
        self.assertIn("FACT_ORIGIN_UNVERIFIED",self.codes(self.run_candidate()))
        self.sources["resolved_origin_refs"]=["service:synthetic:v1"]
        self.assertNotIn("FACT_ORIGIN_UNVERIFIED",self.codes(self.run_candidate()))
        self.assertEqual(self.run_candidate()["metrics"]["facts_with_physical_origin"],0)
    def test_orphan_and_missing_test(self):
        self.sources["tests"]=[{"regla":"P-99","version":1}]
        r=self.run_candidate()
        self.assertIn("ORPHAN_RULE_VERSION",self.codes(r))
        self.assertIn("RULE_TEST_MISSING",self.codes(r))
    def test_field_origin(self):
        self.sources["facts"][0]["campo_id"]=7
        self.assertNotIn("FACT_ORIGIN_UNVERIFIED",self.codes(self.run_candidate()))
    def test_lf_original_interface_unchanged(self):
        self.assertIs(candidate.entregar, legacy.entregar)

if __name__=="__main__":
    unittest.main()
