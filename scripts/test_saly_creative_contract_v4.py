import copy
import unittest
from saly_creative_contract_v4 import seal, verify, verify_route, LOGO_SHA, VERSION

def fixture(mode="PRODUCTION"):
    x=dict(schema_version=VERSION,mode=mode,engine="DETERMINISTIC_RECIPE" if mode=="PRODUCTION" else "GPT_COMPOSITION",engine_version="test-v1",project_id=2,business="SALY-001",order_id=100,item_id=101,logo_asset_id=9,logo_sha256=LOGO_SHA,cta_bg="#008200",cta_fg="#FFFFFF",tokens={"color.action.primary.bg":"#008200","semantic.color.action.primary.text":"#FFFFFF","color.brand.primary":"#00C853"},device=dict(model="iPhone 16 Pro",width=1206,height=2622,logical_width=402,logical_height=874,scale=3,frame="SCREEN_ONLY"),required_copy=["Solicitar adelanto","Continuar"],functional_state={"selected":"S/ 299"},objective="Seleccionar monto",restrictions=["no extra copy"])
    x.update(recipe="test-recipe") if mode=="PRODUCTION" else x.update(reference_patterns=["test-reference"])
    return x

class ContractTest(unittest.TestCase):
    def test_both_modes(self):
        for mode in ("PRODUCTION","EXPLORE"):
            x=fixture(mode); s=seal(x)
            self.assertEqual(verify(s),x)
            self.assertEqual(verify_route(s,x["engine"],x["engine_version"]),x)
    def test_wrong_route(self):
        for mode in ("PRODUCTION","EXPLORE"):
            x=fixture(mode)
            with self.assertRaisesRegex(ValueError,"ENGINE_MODE_MISMATCH"):
                verify_route(seal(x),"GPT_COMPOSITION" if mode=="PRODUCTION" else "DETERMINISTIC_RECIPE","test-v1")
    def test_mutations(self):
        for key,value,code in [
            ("mode",None,"MODE_REQUIRED"),("engine","OTHER","ENGINE_MODE_MISMATCH"),
            ("project_id",1,"PROJECT_MISMATCH"),("logo_asset_id",4,"IDENTITY_MISMATCH"),
            ("cta_bg","#00C853","IDENTITY_MISMATCH"),("device",{},"DEVICE_MISMATCH"),
            ("required_copy",[],"COPY_REQUIRED"),("functional_state",{},"STATE_REQUIRED"),
            ("recipe","","RECIPE_REQUIRED"),("tokens",{},"TOKENS_REQUIRED"),
            ("engine_version","","ENGINE_VERSION_REQUIRED")]:
            with self.subTest(key=key):
                x=fixture();x[key]=value
                with self.assertRaisesRegex(ValueError,code):seal(x)
    def test_tampered_seal(self):
        x=seal(fixture());x["required_copy"].append("Extra")
        with self.assertRaisesRegex(ValueError,"SPEC_SHA_MISMATCH"):verify(x)
    def test_nested_fields(self):
        for field, value, code in [
            ("tokens", {"bogus": " "}, "TOKEN_COLOR_INVALID"),
            ("tokens", {"color.action.primary.bg": "#00C853"}, "TOKEN_IDENTITY_MISMATCH"),
            ("restrictions", [""], "RESTRICTIONS_REQUIRED"),
            ("reference_patterns", [None], "REFERENCES_REQUIRED"),
            ("mode", {}, "MODE_REQUIRED"),
        ]:
            with self.subTest(field=field, code=code):
                contract = fixture("EXPLORE")
                contract[field] = value
                with self.assertRaisesRegex(ValueError, code):
                    seal(contract)

    def test_screen_geometry(self):
        for key, value in [("frame","IPHONE_V1"), ("logical_width",1206), ("scale",3.0)]:
            with self.subTest(key=key):
                contract = fixture()
                contract["device"][key] = value
                with self.assertRaisesRegex(ValueError, "DEVICE_MISMATCH"):
                    seal(contract)

    def test_snapshot_isolation(self):
        contract = fixture()
        sealed = seal(contract)
        contract["required_copy"].clear()
        verify(sealed)["required_copy"].clear()
        self.assertEqual(verify(sealed)["required_copy"], ["Solicitar adelanto", "Continuar"])

    def test_explore_recipe(self):
        x=fixture("EXPLORE");x["recipe"]="fallback"
        with self.assertRaisesRegex(ValueError,"EXPLORE_RECIPE_FORBIDDEN"):seal(x)
    def test_explore_refs(self):
        x=fixture("EXPLORE");x["reference_patterns"]=[]
        with self.assertRaisesRegex(ValueError,"REFERENCES_REQUIRED"):seal(x)

if __name__=="__main__":unittest.main()
