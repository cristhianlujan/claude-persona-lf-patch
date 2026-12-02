"""Offline screenshot, semantic selection and optical regression with synthetic IDs."""
from copy import deepcopy
from pathlib import Path
import hashlib
import json
import tempfile
from unittest.mock import patch

from saly_creative_dispatch_v4 import compile_contract, run
from saly_creative_contract_v4 import canonical
from saly_creative_production_v42 import recommend, recommend_selection, build_candidate, ENGINE_VERSION, CATALOG_PATH, sha, resolve_guided_pilot, prefer_guided_pilot, resolve_transversal_pilot, operational_plan, render_candidate, read_literal, crop_alpha
import creative_patterns_v1 as patterns
from creative_component_catalog_v1 import load_catalog, select_pattern, style_operations, translate, digest, guidance_inventory, validate_guidance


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
    assert contract["baseline_component_plan_sha256"] == hashlib.sha256(canonical(plan)).hexdigest()
    actual=operational_plan(spec,contract,plan)
    assert contract["component_plan_sha256"] == sha(canonical(actual))
    assert contract["component_plan_sha256"] != contract["baseline_component_plan_sha256"]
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
    assert receipt["component_plan"]==actual
    assert receipt["guidance_activation"]=="PRODUCTION_CONTEXTUAL_V1"
    assert receipt["transversal_guidance_evidence"]["scope"]=="PRODUCTION_CONTEXTUAL_V1"
    assert receipt["baseline_component_plan_sha256"]==contract["baseline_component_plan_sha256"]
    assert all(x["matched_context"] for x in receipt["transversal_guidance_evidence"]["slots"])
    expected_hash={"SOLICITAR_ADELANTO_V1":"85772dd4d6f698d748a9926b83241b7349ed247dd2fbf708fba91a43f34db2fa","HOME_SALY_V2":"ea5fd4212cd5a681d52aee6a1e30aa77b7d44bfed63e4469986a96c7871586cb"}[spec["layout"]]
    assert receipt["sha256"]==expected_hash
    print("OPERATIONAL_GUIDANCE_PASS",spec["layout"],receipt["sha256"],receipt["component_plan_sha256"])
    assert receipt["component_plan_sha256"]==contract["component_plan_sha256"]
    from saly_creative_contract_v4 import seal
    from saly_creative_production_v42 import run_production
    bad=deepcopy(contract);bad.pop("spec_sha256");bad["component_plan_sha256"]="f"*64
    reject(lambda: run_production(spec,seal(bad),root/"tampered.png",root/"tampered.json"),"PRODUCTION_PLAN_SEAL_MISMATCH")
    assert not (root/"tampered.png").exists()
    assert receipt["selected_variant"] in plan["variants"]
    assert set(receipt["ocr_proof"])==set(spec["copy"])
    assert receipt["sha256"]==hashlib.sha256((root/"screen.png").read_bytes()).hexdigest()
    assert receipt["design_qa"]["score"]>=5
    slots=plan["component_catalog"]["slots"]
    assert len(slots)==len(plan["components"])
    assert {e["slot"] for e in receipt["component_style_evidence"]}=={x["slot"] for x in slots}
    assert all(e["properties_applied"] for e in receipt["component_style_evidence"])
    assert all(x["pattern_sha256"]==digest(x["pattern"]) for x in slots)
    assert all(c["design_signals"]["preference"] and c["design_signals"]["delegated"] for c in plan["components"])
    assert plan["component_catalog"]["catalog_sha256"]==digest(load_catalog())
    theme={**patterns.theme_of(spec),"cta":spec["cta_bg"],"cta_fg":spec["cta_fg"]}
    invalid=deepcopy(plan["component_catalog"])
    invalid["slots"][0]["pattern"]["visual"]["styles"][0]["properties"]["font_weight"]=400
    reject(lambda: style_operations(invalid,spec["copy"],theme),"CREATIVE_CATALOG_PATTERN_HASH")
    reject(lambda: translate({"css":"color:red"},theme),"CREATIVE_CATALOG_STYLE_UNKNOWN")
    print("STYLE_READBACK",json.dumps(receipt["component_style_evidence"],ensure_ascii=False))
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


def check_guidance_pilot(spec):
    import base64
    import io
    import os
    from PIL import Image
    from playwright.sync_api import sync_playwright
    contract=compile_contract(spec)
    plan=recommend(spec,contract)
    baseline_hash=sha(canonical(plan))
    guidance=json.loads(CATALOG_PATH.read_text())["design_guidance_pilot"]
    reject(lambda: resolve_guided_pilot(plan,guidance,{"amount.color_role":"danger"},{}),"GUIDANCE_PROTECTED_FIELD")
    reject(lambda: resolve_guided_pilot(plan,guidance,{"radius_px":80},{}),"GUIDANCE_TECHNICAL_BOUND")
    reject(lambda: resolve_guided_pilot(plan,guidance,{"radius_px":22},{}),"GUIDANCE_DEVIATION_REASON")
    reject(lambda: resolve_guided_pilot(plan,guidance,{"recommended.badge.position":"none"},{}),"GUIDANCE_PROTECTED_FIELD")
    reject(lambda: resolve_guided_pilot(plan,guidance,{"min_height_px":True},{}),"GUIDANCE_TECHNICAL_BOUND")
    logo=next(b for p in Path(spec["logo_dir"]).rglob("*.png") if sha(b:=p.read_bytes())==spec["logo_sha256"])
    logo_b64=base64.b64encode(crop_alpha(logo)).decode()
    context=["mobile","transactional","multiple_options","preserve_space"]
    preferred=prefer_guided_pilot(plan,guidance,context)
    assert preferred["design_guidance_evidence"]["direction"]=="COMPACT_ADJUSTED"
    assert prefer_guided_pilot(plan,guidance,context+["campaign"])["design_guidance_evidence"]["direction"]=="BASELINE"
    assert prefer_guided_pilot(plan,guidance,["mobile","editorial"])["design_guidance_evidence"]["direction"]=="BASELINE"
    ambiguous=deepcopy(guidance)
    ambiguous["preferred_treatments"].append(deepcopy(ambiguous["preferred_treatments"][0]))
    reject(lambda: prefer_guided_pilot(plan,ambiguous,context),"GUIDANCE_CONTEXT_AMBIGUOUS")
    invalid_composition=deepcopy(guidance)
    invalid_composition["preferred_treatments"][0]["composition"]["max_gap_px"]=80
    reject(lambda: prefer_guided_pilot(plan,invalid_composition,context),"GUIDANCE_COMPOSITION_INVALID")
    assert preferred["design_guidance_evidence"]["composition"]["max_gap_px"]==49
    assert 'data-maxgap="49"' in build_candidate(spec,preferred,"LEFT","")
    assert 'data-maxgap="48"' in build_candidate(spec,plan,"LEFT","")
    cases=[
        ("BASELINE",{},{}),
        ("COMPACT",{"min_height_px":88,"radius_px":12,"amount.font_weight":700,"card.shadow.opacity":0.06,"gap_px":8,"padding_px":6,"card.shadow.y_px":3,"card.shadow.blur_px":9},{}),
        ("EXPRESSIVE",{"min_height_px":104,"radius_px":22,"amount.font_weight":800,"card.shadow.opacity":0.11,"gap_px":10,"padding_px":8,"card.shadow.y_px":6,"card.shadow.blur_px":18},
         {"radius_px":"Curvas ligeramente mayores para enfatizar el carácter suave de la tarjeta; preservar función y contraste.",
          "min_height_px":"Tratamiento expresivo de contraste para evaluar densidad."}),
        ("COMPACT_ADJUSTED",{}, {})
    ]
    hashes=[]
    previews=[]
    heights=[]
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=os.environ.get("CHROME_BIN") or None,channel=spec.get("chromium_channel"))
        try:
            page=browser.new_page(viewport={"width":1206,"height":2622},device_scale_factor=1)
            for name,decisions,reasons in cases:
                candidate=preferred if name=="COMPACT_ADJUSTED" else resolve_guided_pilot(plan,guidance,decisions,reasons)
                choice=candidate["selection_pattern"]
                assert choice["items"]==plan["selection_pattern"]["items"]
                assert choice["selected"]==plan["selection_pattern"]["selected"]
                assert choice["recommended"]==plan["selection_pattern"]["recommended"]
                assert sha(canonical(plan))==baseline_hash
                png,img,boxes,qa,gap,styles=render_candidate(page,spec,candidate,"LEFT",logo_b64)
                proof={k:read_literal(img,next(b for b in boxes if b["t"]==v),v) for k,v in spec["copy"].items()}
                assert len(proof)==9
                hashes.append(sha(png))
                card_heights=page.locator(".opt[data-pattern-id='SEL-01']").evaluate_all("els=>els.map(e=>e.getBoundingClientRect().height/3)")
                assert len(card_heights)==3
                heights.append(max(card_heights))
                evidence=candidate["design_guidance_evidence"]
                assert any(x["preference_deviation"] for x in evidence["decisions"])==(name=="EXPRESSIVE")
                print("GUIDANCE_PILOT_PASS",json.dumps({"case":name,"png_sha":sha(png),"plan_sha":sha(canonical(candidate)),
                      "ocr":len(proof),"qa":qa["score"],"gap":gap,"card_height_logical_px":card_heights,"guidance":evidence},ensure_ascii=False))
                previews.append(img.resize((402,874),Image.Resampling.LANCZOS))
        finally:
            browser.close()
    assert len(set(hashes))==4
    assert heights[3]<heights[1]<heights[0]
    print("COMPACT_CONTEXTUAL_PREFERENCE_PASS",heights)
    assert hashes[0]=="c689192a5841b87a80d65a8b3195792641c9709eb02cc52292fd214b6ab87f29"
    sheet=Image.new("RGB",(402*len(previews),874),"white")
    for i,preview in enumerate(previews):
        sheet.paste(preview,(402*i,0))
    buf=io.BytesIO()
    sheet.save(buf,format="PNG",optimize=True)
    data=buf.getvalue()
    print("GUIDANCE_PREVIEW_SHA",sha(data))
    encoded=base64.b64encode(data).decode("ascii")
    for offset in range(0,len(encoded),8000):
        print("GUIDANCE_PREVIEW_CHUNK",offset,encoded[offset:offset+8000])
    print("GUIDANCE_PILOT_ALL_PASS 4 renders 7 negative controls")


def check_transversal(spec):
    import base64
    import io
    import os
    from PIL import Image
    from playwright.sync_api import sync_playwright
    contract=compile_contract(spec)
    plan=recommend(spec,contract)
    baseline_sha=sha(canonical(plan))
    catalog=load_catalog()
    policy=catalog["design_guidance"]
    facts=policy["profiles"][spec["layout"]]
    resolved=resolve_transversal_pilot(spec,contract,plan)
    assert sha(canonical(plan))==baseline_sha
    assert all(x["matched_context"] and x["decisions"] and x["resolved_sha256"]!=x["baseline_sha256"]
               for x in resolved["transversal_guidance_evidence"]["slots"])
    outside=resolve_transversal_pilot(spec,contract,plan,facts+["campaign"])
    assert all(not x["matched_context"] and not x["decisions"] and x["resolved_sha256"]==x["baseline_sha256"]
               for x in outside["transversal_guidance_evidence"]["slots"])
    slot=plan["component_catalog"]["slots"][0]
    adapter=policy["active_adapters"][slot["pattern"]["pattern_id"]]["decision_fields"][0]
    reject(lambda: resolve_transversal_pilot(spec,contract,plan,overrides={slot["slot"]:{"color_role":{"value":"danger","reason":""}}}),"GUIDANCE_PROTECTED_FIELD")
    reject(lambda: resolve_transversal_pilot(spec,contract,plan,overrides={slot["slot"]:{adapter["id"]:{"value":999,"reason":""}}}),"GUIDANCE_TECHNICAL_BOUND")
    bad=deepcopy(plan)
    bad["components"][0]["design_signals"]["preference"]="changed"
    reject(lambda: resolve_transversal_pilot(spec,contract,bad),"GUIDANCE_TRANSVERSAL_PLAN_SEAL")
    logo=next(b for p in Path(spec["logo_dir"]).rglob("*.png") if sha(b:=p.read_bytes())==spec["logo_sha256"])
    logo_b64=base64.b64encode(crop_alpha(logo)).decode()
    variant=plan["variants"][0]
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=os.environ.get("CHROME_BIN") or None,channel=spec.get("chromium_channel"))
        try:
            page=browser.new_page(viewport={"width":1206,"height":2622},device_scale_factor=1)
            png,img,boxes,qa,gap,styles=render_candidate(page,spec,resolved,variant,logo_b64)
            proof={k:read_literal(img,next(b for b in boxes if b["t"]==v),v) for k,v in spec["copy"].items()}
            assert len(proof)==len(spec["copy"])
            assert {x["slot"] for x in styles}=={x["slot"] for x in resolved["transversal_guidance_evidence"]["slots"]}
            print("TRANSVERSAL_GUIDANCE_RENDER_PASS",json.dumps({"layout":spec["layout"],"sha":sha(png),"plan_sha":sha(canonical(resolved)),"qa":qa,"ocr":len(proof),"gap":gap,"slots":resolved["transversal_guidance_evidence"]["slots"],"style_readback":styles},ensure_ascii=False))
            preview=img.resize((402,874),Image.Resampling.LANCZOS)
            buf=io.BytesIO()
            preview.save(buf,format="PNG",optimize=True)
            data=buf.getvalue()
            print("TRANSVERSAL_PREVIEW_SHA",spec["layout"],sha(data))
            encoded=base64.b64encode(data).decode("ascii")
            for offset in range(0,len(encoded),8000):
                print("TRANSVERSAL_PREVIEW_CHUNK",spec["layout"],offset,encoded[offset:offset+8000])
        finally:
            browser.close()


if __name__ == "__main__":
    catalog=load_catalog()
    inventory=guidance_inventory(catalog)
    assert len(inventory)==len(catalog["patterns"])==92
    assert len({x["family"] for x in inventory})==35
    assert sum(x["activation"]=="PILOT_ADAPTER" for x in inventory)==12
    incomplete=deepcopy(catalog["design_guidance"])
    incomplete["family_signals"].pop("timeline")
    reject(lambda: validate_guidance(incomplete,catalog["patterns"]),"GUIDANCE_FAMILY_COVERAGE")
    print("TRANSVERSAL_GUIDANCE_INVENTORY_PASS",len(inventory),len({x["family"] for x in inventory}),12)
    assert set(catalog["registered_families"])==set(patterns.COMPONENTS)
    assert {e["family"] for e in catalog["patterns"] if e["status"]=="INVENTORIED_PENDING_HOMOLOGATION"}>=set(patterns.COMPONENTS)
    # Catalog coverage checks actual library style constants (no silent variant omission).
    for family,variants in {"access":(*patterns.ACCESS_STYLES,"multicolor"),"navigation":patterns.NAV_STYLES,"banner":patterns.BANNER_STYLES,"guide_card":patterns.GUIDE_STYLES,"info_split":patterns.INFO_STYLES,"tx_summary":patterns.TX_STYLES,"action_card":patterns.ACTION_STYLES,"promo_card":patterns.PROMO_STYLES,"status_card":patterns.STATUS_KINDS,"system_notice":patterns.NOTICE_STYLES}.items():
        assert set(variants)=={p["variant"] for p in catalog["patterns"] if p["family"]==family and p["status"]=="INVENTORIED_PENDING_HOMOLOGATION"},family
    # Same selector works on another family; an explicitly preferred matching attribute wins independent of list order.
    original=next(p for p in catalog["patterns"] if p["pattern_id"]=="HOME-ACCESS-01")
    another=deepcopy(original)
    another["pattern_id"]="SYNTHETIC-ONLY"
    another["applicability"]["preferred_when"]=["compact"]
    ctx={"business":"SALY-001","slot":"home.access","device":"iPhone 16 Pro","copy_keys":["Acceso1","Acceso2","Acceso3","Acceso4"],"facts":["compact"]}
    assert select_pattern([original,another],"access",ctx)["pattern"]["pattern_id"]=="SYNTHETIC-ONLY"
    assert select_pattern([another,original],"access",ctx)["pattern"]["pattern_id"]=="SYNTHETIC-ONLY"
    another["applicability"]["preferred_when"]=[]
    reject(lambda: select_pattern([another,original],"access",ctx),"PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
    wrong=deepcopy(ctx);wrong["device"]="UNKNOWN"
    reject(lambda: select_pattern([original],"access",wrong),"PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
    print("TRANSVERSAL_CATALOG_COVERAGE_PASS",len(catalog["registered_families"]),len(catalog["patterns"]))
    specs=json.loads(Path("sandbox/creative_factory/v4/screens.json").read_text())
    for spec in specs:
        with tempfile.TemporaryDirectory() as tmp:
            check(spec,Path(tmp))
    check_guidance_pilot(next(s for s in specs if s["layout"]=="SOLICITAR_ADELANTO_V1"))
    for spec in specs:
        check_transversal(spec)
    print("TRANSVERSAL_GUIDANCE_PILOT_PASS 2 screens 12 slots")
    # EXPLORE's independent V4.1 route must not call the production selector.
    exp=deepcopy(specs[0])
    exp.update(mode="EXPLORE",experiment="26-B")
    with patch("saly_creative_dispatch_v4.recommend",side_effect=AssertionError("MODE_CROSSOVER")):
        assert compile_contract(exp)["engine_version"]=="4.1"
    print("PRODUCTION_SELECTOR_AND_MODE_ISOLATION_PASS")
