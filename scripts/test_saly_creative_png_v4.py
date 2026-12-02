"""Offline screenshot, semantic selection and optical regression with synthetic IDs."""
from copy import deepcopy
from pathlib import Path
import hashlib
import json
import tempfile
from unittest.mock import patch

from saly_creative_dispatch_v4 import compile_contract, run
from saly_creative_contract_v4 import canonical
from saly_creative_production_v42 import recommend, recommend_selection, build_candidate, ENGINE_VERSION, CATALOG_PATH, sha
import creative_patterns_v1 as patterns


def reject(fn, code):
    try:
        fn()
    except ValueError as exc:
        assert code in str(exc), str(exc)
    else:
        raise AssertionError("Expected rejection: " + code)


def check(spec, root):
    contract = compile_contract(spec)
    plan = recommend(spec, contract)
    assert contract["engine_version"] == ENGINE_VERSION
    assert contract["component_plan_sha256"] == hashlib.sha256(canonical(plan)).hexdigest()
    assert sorted(k for c in plan["components"] for k in c.get("keys", [])) == sorted(spec["copy"])
    assert plan["excluded"]
    mutated = deepcopy(spec)
    mutated["copy"].pop(next(iter(mutated["copy"])))
    reject(lambda: recommend(mutated,contract),"PRODUCTION_SELECTOR_")
    altered = deepcopy(contract)
    altered["source_spec_sha256"] = "f"*64 if spec["spec_sha256"] != "f"*64 else "e"*64
    reject(lambda: recommend(spec,altered),"PRODUCTION_SELECTOR_BINDING")
    reject(lambda: build_candidate(spec,plan,"UNAPPROVED",""),"PRODUCTION_SELECTOR_VARIANT")
    reject(lambda: run(spec,root/"forbidden.png",root/"forbidden.json",{}),"PRODUCTION_COMPOSITION_FORBIDDEN")
    assert not (root/"forbidden.png").exists()
    # A production execution must never call the GPT compositor.
    with patch("saly_creative_dispatch_v4.document",side_effect=AssertionError("GPT_COMPOSITOR_BYPASS")):
        run(spec,root/"screen.png",root/"receipt.json",None)
    receipt=json.loads((root/"receipt.json").read_text())
    assert receipt["engine"]=="DETERMINISTIC_RECIPE" and receipt["engine_version"]==ENGINE_VERSION
    assert receipt["component_plan"]==plan
    assert receipt["component_plan_sha256"]==contract["component_plan_sha256"]
    assert receipt["selected_variant"] in plan["variants"]
    assert set(receipt["ocr_proof"])==set(spec["copy"])
    assert receipt["sha256"]==hashlib.sha256((root/"screen.png").read_bytes()).hexdigest()
    assert receipt["design_qa"]["score"]>=5
    if spec["layout"]=="HOME_SALY_V2":
        assert receipt["selected_variant"]=="A"
        assert any(c["implementation"]=="b_owner_notice" for c in plan["components"])
    else:
        assert any(c["implementation"]=="b_pattern_options" and c["selected"]=="Opcion2" for c in plan["components"])
        choice=plan["selection_pattern"]
        assert choice["pattern"]["pattern_id"]=="SEL-01"
        assert choice["pattern_sha256"]==sha(canonical(choice["pattern"]))
        assert any(not c["eligible"] and c["pattern_id"]=="SEL-LEGACY" for c in choice["candidates"])
        assert choice["selected"]==choice["recommended"]=="Opcion2"
        alternative=deepcopy(contract)
        alternative["functional_state"]["selected"]="Opcion1"
        other=recommend_selection(spec,alternative)
        assert other["selected"]=="Opcion1" and other["recommended"]=="Opcion2"
        html=patterns.b_pattern_options(other["items"],other["selected"],other["recommended"],patterns.theme_of(spec),other["pattern"])
        assert 'aria-checked="true" data-recommended="false"' in html
        assert 'aria-checked="false" data-recommended="true"' in html
        assert html.count('class="chk"')==1
        catalog=json.loads(CATALOG_PATH.read_text())
        changed=deepcopy(catalog)
        changed["patterns"][0]["applicability"]["max_options"]=2
        reject(lambda: recommend_selection(spec,contract,changed),"PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
        changed=deepcopy(catalog)
        changed["patterns"].append(deepcopy(changed["patterns"][0]))
        reject(lambda: recommend_selection(spec,contract,changed),"PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
        altered_plan=deepcopy(plan)
        altered_plan["selection_pattern"]["pattern"]["visual"]["amount"]["font_weight"]=400
        reject(lambda: build_candidate(spec,altered_plan,"LEFT",""),"PRODUCTION_PATTERN_HASH")
        # Style values must originate from the JSON, not a hardcoded override in the renderer.
        modified=deepcopy(plan)
        modified["selection_pattern"]["pattern"]["visual"]["amount"]["font_weight"]=700
        modified["selection_pattern"]["pattern_sha256"]=sha(canonical(modified["selection_pattern"]["pattern"]))
        assert "font-weight:700" in build_candidate(spec,modified,"LEFT","")
        assert "font-weight:800" in build_candidate(spec,plan,"LEFT","")
        assert len({x["variant"] for x in receipt["candidates"]})==2
    print("PRODUCTION_V42_PASS",spec["layout"],receipt["selected_variant"],receipt["design_qa"]["score"],receipt["sha256"],receipt["candidates"])
    print("PLAN",json.dumps(plan,ensure_ascii=False))
    print("OCR",receipt["ocr_proof"])
    # The fixture is synthetic; a reduced preview is audit evidence, not delivery.
    # Keep the real source PNG digest, and make inspection possible without ZIP.
    if spec["layout"]=="SOLICITAR_ADELANTO_V1":
        import base64
        import io
        from PIL import Image
        with Image.open(root/"screen.png") as im:
            preview=im.convert("RGB").resize((402,874),Image.Resampling.LANCZOS)
            buf=io.BytesIO()
            preview.save(buf,format="PNG",optimize=True)
        data=buf.getvalue()
        print("VISUAL_PREVIEW_SHA",receipt["sha256"],hashlib.sha256(data).hexdigest())
        encoded=base64.b64encode(data).decode("ascii")
        for offset in range(0,len(encoded),8000):
            print("VISUAL_PREVIEW_CHUNK",offset,encoded[offset:offset+8000])


if __name__ == "__main__":
    specs=json.loads(Path("sandbox/creative_factory/v4/screens.json").read_text())
    for spec in specs:
        with tempfile.TemporaryDirectory() as tmp:
            check(spec,Path(tmp))
    # EXPLORE's independent V4.1 route must not call the production selector.
    exp=deepcopy(specs[0])
    exp.update(mode="EXPLORE",experiment="26-B")
    with patch("saly_creative_dispatch_v4.recommend",side_effect=AssertionError("MODE_CROSSOVER")):
        assert compile_contract(exp)["engine_version"]=="4.1"
    print("PRODUCTION_SELECTOR_AND_MODE_ISOLATION_PASS")
