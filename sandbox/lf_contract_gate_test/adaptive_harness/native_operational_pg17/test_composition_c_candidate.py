"""Deterministic fixture tests. No production execution or fabricated native receipt."""
import copy
import unittest
from composition_c_candidate import digest, route_need, validate_consumption

class CompositionCandidate(unittest.TestCase):
    def setUp(self):
        self.parent = dict(execution_id="FIXTURE-P", pin="p1", cursor=50, last_pass=40,
            scope="PUBLIC_SOURCE_SANDBOX_NON_EFFECT", business="LF", effect_authority=False,
            remaining=3, ancestor_competences=[], responsible="QUALITY",
            competences=["COUNT"], consumer_scope="OPERATION/EJECUCION_PERFIL_LF")
        self.need = dict(execution_id="FIXTURE-P", pin="p1", cursor=50, business="LF",
            effect="READ_ONLY", competence="SECURITY", kind="PROFESSIONAL_DECISION", risk="HIGH",
            input={"tenant":"B", "row":"A", "expected":"DENY", "actual":"ALLOW"},
            requirement={"interface_code":"SCOPED_REVIEW","contract_sha256":"b"*64})
        self.need["input_sha256"] = digest(self.need["input"])

    def provider(self, code="SECURITY", scope="OPERATION/EJECUCION_PERFIL_LF"):
        manifest = dict(capability_code=code,version="1",compatibility={"provided_interfaces":[
            {**self.need["requirement"],"consumer_scopes":[scope]}]})
        sha=digest(manifest)
        return dict(capability_code=code, version="1", manifest_sha256=sha,
            manifest=manifest, qualification="QUALIFIED_FIXTURE", business="LF", effect="READ_ONLY",
            competences=["SECURITY"], professional=True, denied=False,
            release_state="RELEASED", mode="PINNED", execution_id="FIXTURE-P",
            readback={"key":{"type":"CAPABILITY","code":code}, "identity":{"state":"PRESENT"},
                "revision":{"state":"KNOWN","kind":"CAPABILITY_VERSION","version":"1","manifest_sha256":sha},
                "activation":{"state":"PINNED","source":"lf_capability_binding"}})

    def test_specialist_and_unchanged_parent(self):
        frozen=copy.deepcopy(self.parent)
        result=route_need(self.parent,self.need,[self.provider()])
        self.assertEqual(result["route"],"SPECIALIST")
        self.assertEqual(result["responsible"],"QUALITY")
        self.assertFalse(result["effect_authority"])
        self.assertEqual(self.parent,frozen)

    def test_direct(self):
        need={**self.need,"kind":"METHOD","risk":"LOW","competence":"COUNT"}
        self.assertEqual(route_need(self.parent,need,[])["route"],"DIRECT")

    def test_consult_only_with_interpretation_competence(self):
        n={**self.need,"kind":"METHOD","risk":"HIGH"}
        p={**self.provider(),"professional":False}
        self.assertEqual(route_need(self.parent,n,[p])["route"],"BLOCK")
        self.assertEqual(route_need({**self.parent,"competences":["SECURITY"]},n,[p])["route"],"CONSULT")

    def test_missing_and_multiple(self):
        for records in ([],[self.provider(),self.provider("S2")]):
            self.assertEqual(route_need(self.parent,self.need,records)["route"],"BLOCK")

    def test_replacement_compatible_consumer_unchanged(self):
        old=route_need(self.parent,self.need,[self.provider()])
        new=route_need(self.parent,self.need,[self.provider("NEW")])
        self.assertEqual(old["route"],new["route"])
        self.assertNotEqual(old["offer"]["capability_code"],new["offer"]["capability_code"])
        self.assertEqual(old["need_sha256"],new["need_sha256"])

    def test_authority_and_compatibility_no_fallback(self):
        for patch in ({"business":"SALY"},{"effect":"WRITE_GOVERNED"},{"qualification":"STALE"},
                      {"denied":True},{"execution_id":"FOREIGN"},{"release_state":"RETIRED"}):
            self.assertEqual(route_need(self.parent,self.need,[{**self.provider(),**patch}])["route"],"BLOCK")
        self.assertEqual(route_need(self.parent,self.need,[self.provider(scope="OPERATION/OTHER")])["route"],"BLOCK")

    def test_all_failures(self):
        p={**self.parent,"remaining":0,"pin":"foreign","effect_authority":True}
        n={**self.need,"input_sha256":"bad"}
        result=route_need(p,n,[self.provider()])
        self.assertEqual(result["route"],"BLOCK")
        self.assertEqual(result["validation"]["failure_count"],4)

    def test_cycle(self):
        self.assertEqual(route_need({**self.parent,"ancestor_competences":["SECURITY"]},self.need,
                                    [self.provider()])["route"],"BLOCK")

    def test_result_and_tamper(self):
        output={"finding":"cross-tenant exposure","required_action":"deny foreign tenant"}
        r=dict(need_sha256=digest(self.need),input_sha256=self.need["input_sha256"],
               output=output,output_sha256=digest(output),disposition="BLOCK",
               consumer="QUALITY",producer="SECURITY",effect_authority=False)
        self.assertEqual(validate_consumption(self.need,r,"QUALITY")["verdict"],"PASS")
        bad={**r,"need_sha256":"bad","output_sha256":"bad","consumer":"OTHER","effect_authority":True}
        self.assertEqual(validate_consumption(self.need,bad,"QUALITY")["failure_count"],4)

if __name__ == "__main__":
    unittest.main()
