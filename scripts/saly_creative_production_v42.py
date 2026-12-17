"""PRODUCTION V4.2: deterministic recommendations backed by the canonical component library.

Only the two sealed V4 experimental scenarios are supported. Never fall back to
the rectangular GPT compositor or change copy, identity, or functional state.
"""
from collections import Counter
from copy import deepcopy
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import unicodedata

from PIL import Image, ImageOps
from playwright.sync_api import sync_playwright
import creative_patterns_v1 as patterns
from saly_creative_contract_v4 import canonical, require, verify_route
from saly_creative_render_v1 import crop_alpha, DESIGN_PROBE_JS, evaluate_design, contrast_failures
from creative_component_catalog_v1 import load_catalog, select_pattern, recommend_slots, style_operations, APPLY_STYLES_JS, resolve_style_guidance, digest

ENGINE_VERSION = "4.2"
LIBRARY = "scripts/creative_patterns_v1.py"
CATALOG_PATH = Path(__file__).with_name("creative_selection_catalog_v1.json")
SOLICITAR = {"Titulo","Disponible","Monto","Pregunta","Opcion1","Opcion2","Opcion3","Otro","CTA"}
HOME = {"Saludo","Disponible","Monto","CTA","Aviso","AvisoDetalle","AvisoAccion",
        "Descuento","DescuentoFecha","Acceso1","Acceso2","Acceso3","Acceso4","Nav1","Nav2","Nav3","Nav4"}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def selection_items(copy):
    items = []
    for key in ("Opcion1", "Opcion2", "Opcion3"):
        literal = copy[key]
        parts = literal.split(" — ", 1)
        require(len(parts) == 2 and all(parts), "PRODUCTION_SELECTION_LITERAL_SHAPE")
        items.append({"key":key,"literal":literal,"amount":parts[0],"descriptor":"— "+parts[1]})
    return items


def recommend_selection(spec, contract, catalog=None):
    # The current V4 experiment encodes recommendation in its sealed copy.
    # Selection is a separate functional-state field, never the source of recommendation.
    items = selection_items(spec["copy"])
    recommendation = [i["key"] for i in items if i["descriptor"] == "— Recomendado"]
    require(len(recommendation) == 1, "PRODUCTION_RECOMMENDATION_AMBIGUOUS")
    selected = contract["functional_state"]["selected"]
    require(selected in [i["key"] for i in items], "PRODUCTION_SELECTION_UNKNOWN")
    recommended = recommendation[0]
    catalog = deepcopy(catalog) if catalog is not None else json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    require(catalog.get("schema_version") == "SALY_SELECTION_PATTERN_CATALOG_V1", "PRODUCTION_CATALOG_VERSION")
    result=select_pattern(catalog["patterns"],"amount_selection",{"business":spec["business"],
        "slot":"request.selection","device":contract["device"]["model"],"copy_keys":list(spec["copy"]),
        "option_count":len(items),"descriptor_chars":max(len(i["descriptor"]) for i in items),
        "amount_chars":max(len(i["amount"]) for i in items),"facts":["exclusive","compact","recommended"]},
        {"APPROVED_INITIAL"})
    return {**result,"catalog_sha256":sha(canonical(catalog)),
            "selected":selected,"recommended":recommended,"items":items}



def recommend(spec, contract):
    """Choose semantic component families before creating HTML; record why."""
    require(contract["mode"] == "PRODUCTION", "PRODUCTION_SELECTOR_MODE")
    require(contract["source_spec_sha256"] == spec["spec_sha256"], "PRODUCTION_SELECTOR_BINDING")
    c = spec["copy"]
    require(isinstance(c, dict) and all(isinstance(v, str) and v.strip() for v in c.values()),
            "PRODUCTION_SELECTOR_COPY")
    require(len(set(c.values())) == len(c), "PRODUCTION_SELECTOR_DUPLICATE_COPY")
    layout = contract["recipe"]
    require(spec["layout"] == layout, "PRODUCTION_SELECTOR_LAYOUT")
    choice=None
    if layout=="SOLICITAR_ADELANTO_V1":
        require(set(c)==SOLICITAR and contract["functional_state"]["selected"]=="Opcion2",
                "PRODUCTION_SELECTOR_SOLICITAR_CONTRACT")
        choice=recommend_selection(spec,contract)
        excluded=[{"family":"access","reason":"Navegación no equivale a seleccionar importe"},
                  {"family":"summary","reason":"No hay comisión ni restante sellados"}]
    else:
        require(layout=="HOME_SALY_V2","PRODUCTION_SELECTOR_UNKNOWN_LAYOUT")
        require(set(c)==HOME and contract["functional_state"]["selected"]=="Nav1",
                "PRODUCTION_SELECTOR_HOME_CONTRACT")
        excluded=[{"family":"banner","reason":"No hay campaña en el contrato"}]
    catalog=load_catalog()
    slots=recommend_slots(spec,contract,choice,catalog)
    signals=catalog['design_guidance']['family_signals']
    components=[]
    for r in slots["slots"]:
        p=r["pattern"]
        if p["family"]=="amount_selection":
            component={"family":"selection","implementation":"b_pattern_options",
                       "keys":[i["key"] for i in choice["items"]],
                       "selected":choice["selected"],"recommended":choice["recommended"],
                       "reason":"Referencia aprobada y compatible por atributos del catálogo"}
        else:
            component={"family":p["family"],"implementation":p["implementation"],
                       "keys":p["applicability"]["required_copy_keys"],"reason":p["function"]}
            if p["family"]=="navigation":
                component["selected"]=contract["functional_state"]["selected"]
        component.update(pattern_id=p["pattern_id"],pattern_version=p["version"],pattern_sha256=r["pattern_sha256"],
                         design_signals=deepcopy(signals[p["family"]]))
        components.append(component)
    plan={"layout":layout,"library":LIBRARY,"components":components,"variants":slots["variants"],
          "excluded":excluded,"component_catalog":slots}
    if choice is not None:
        plan["selection_pattern"]=choice
    return plan



def resolve_guided_pilot(plan, guidance, decisions, reasons):
    """Opt-in pilot; never replace the active production defaults.

    A preference miss is evidence, not failure. Technical adapter bounds and
    unclassified fields are protected; functional and identity checks remain
    in the canonical renderer. No arbitrary CSS or user-provided paths.
    """
    require(guidance["activation"]=="ISOLATED_TEST_ONLY","GUIDANCE_PILOT_SCOPE")
    choice=plan["selection_pattern"]
    original=choice["pattern"]
    require(original["pattern_id"]==guidance["pattern_id"] and
            original["version"]==guidance["pattern_version"],"GUIDANCE_PATTERN_BINDING")
    require(sha(canonical(original))==choice["pattern_sha256"],"GUIDANCE_PATTERN_HASH")
    prefs=guidance["preferences"]
    delegated=guidance["delegated"]
    allowed=set(prefs)|set(delegated)
    require(not set(prefs)&set(delegated) and allowed==set(guidance["technical_bounds"]),
            "GUIDANCE_POLICY_INVALID")
    require(isinstance(decisions,dict) and isinstance(reasons,dict) and
            set(decisions)<=allowed and set(reasons)<=set(decisions),"GUIDANCE_PROTECTED_FIELD")
    resolved=deepcopy(plan)
    target=resolved["selection_pattern"]["pattern"]
    evidence=[]
    for key,value in sorted(decisions.items()):
        low,high=guidance["technical_bounds"][key]
        require(type(value) in (int,float) and low<=value<=high,"GUIDANCE_TECHNICAL_BOUND:"+key)
        parts=key.split(".")
        obj=target["visual"]
        for name in parts[:-1]:
            obj=obj[name]
        before=obj[parts[-1]]
        require(type(before) in (int,float),"GUIDANCE_NON_NUMERIC")
        obj[parts[-1]]=value
        level="DELEGATED" if key in delegated else "PREFERENCE"
        outside=key in prefs and not prefs[key]["min"]<=value<=prefs[key]["max"]
        reason=reasons.get(key,"")
        require(not outside or isinstance(reason,str) and bool(reason.strip()),"GUIDANCE_DEVIATION_REASON:"+key)
        evidence.append({"field":key,"level":level,"baseline":before,"value":value,
                         "preference_deviation":outside,"reason":reason})
    digest=sha(canonical(target))
    resolved["selection_pattern"]["pattern_sha256"]=digest
    for slot in resolved["component_catalog"]["slots"]:
        if slot["slot"]=="request.selection":
            slot["pattern"]=deepcopy(target)
            slot["pattern_sha256"]=digest
    for component in resolved["components"]:
        if component["family"]=="selection":
            component["pattern_sha256"]=digest
    resolved["design_guidance_evidence"]={"policy_sha256":sha(canonical(guidance)),
        "baseline_pattern_sha256":choice["pattern_sha256"],"resolved_pattern_sha256":digest,
        "decisions":evidence,"scope":"ISOLATED_TEST_ONLY"}
    return resolved


def prefer_guided_pilot(plan, guidance, context):
    """Choose a contextual direction without making it a universal mandate."""
    require(guidance["activation"]=="ISOLATED_TEST_ONLY","GUIDANCE_PILOT_SCOPE")
    require(isinstance(context,list) and all(isinstance(x,str) and x for x in context),
            "GUIDANCE_CONTEXT_INVALID")
    facts=set(context)
    eligible=[p for p in guidance["preferred_treatments"]
              if set(p["when_all"])<=facts and not set(p["when_none"])&facts]
    require(len(eligible)<=1,"GUIDANCE_CONTEXT_AMBIGUOUS")
    direction=eligible[0] if eligible else {"id":"BASELINE","decisions":{},"reasons":{}}
    result=resolve_guided_pilot(plan,guidance,direction["decisions"],direction["reasons"])
    result["design_guidance_evidence"].update({"direction":direction["id"],"context":sorted(facts),
        "selection_reason":"MATCHED_CONTEXTUAL_PREFERENCE" if eligible else "NO_CONTEXTUAL_PREFERENCE",
        "intent":direction.get("intent","Conservar referencia base")})
    if "composition" in direction:
        composition=direction["composition"]
        bounds=guidance["composition_guidance"]
        require(bounds["activation"]=="ISOLATED_TEST_ONLY","GUIDANCE_COMPOSITION_SCOPE")
        require(set(composition)=={"max_gap_px","reason"} and
                type(composition["max_gap_px"]) is int and
                bounds["technical_bounds"][0]<=composition["max_gap_px"]<=bounds["technical_bounds"][1] and
                isinstance(composition["reason"],str) and bool(composition["reason"].strip()),
                "GUIDANCE_COMPOSITION_INVALID")
        result["design_guidance_evidence"]["composition"]=deepcopy(composition)
    return result


def resolve_transversal_pilot(spec,contract,plan,context=None,overrides=None):
    """Use one shared policy and the existing selection adapter, no production activation."""
    catalog=load_catalog()
    require(contract["mode"]=="PRODUCTION" and contract["source_spec_sha256"]==spec["spec_sha256"],
            "GUIDANCE_TRANSVERSAL_CONTRACT")
    require(sha(canonical(plan))==contract.get("baseline_component_plan_sha256",contract.get("component_plan_sha256")),"GUIDANCE_TRANSVERSAL_PLAN_SEAL")
    policy=catalog["design_guidance"]
    facts=deepcopy(policy["profiles"][spec["layout"]]) if context is None else context
    resolved=resolve_style_guidance(plan,catalog,facts,overrides)
    if "selection_pattern" in resolved:
        guidance=json.loads(CATALOG_PATH.read_text(encoding="utf-8"))["design_guidance_pilot"]
        # The component-level policy remains independent of the other families.
        resolved=prefer_guided_pilot(resolved,guidance,facts)
        ev=resolved["design_guidance_evidence"]
        resolved["transversal_guidance_evidence"]["slots"].append({
            "slot":"request.selection","pattern_id":"SEL-01",
            "baseline_sha256":ev["baseline_pattern_sha256"],
            "resolved_sha256":ev["resolved_pattern_sha256"],
            "matched_context":ev["selection_reason"]=="MATCHED_CONTEXTUAL_PREFERENCE",
            "decisions":ev["decisions"],"signals":deepcopy(policy["family_signals"]["amount_selection"])})
    require({x["slot"] for x in resolved["transversal_guidance_evidence"]["slots"]}==
            {x["slot"] for x in resolved["component_catalog"]["slots"]},"GUIDANCE_TRANSVERSAL_COVERAGE")
    return resolved


def operational_plan(spec,contract,baseline):
    """Activate only the proven contextual policies for the two V4 production profiles.
    The baseline is immutable; the final resolved plan is sealed independently.
    """
    require(contract.get("guidance_activation")=="PRODUCTION_CONTEXTUAL_V1","GUIDANCE_OPERATIONAL_ACTIVATION")
    require(contract.get("baseline_component_plan_sha256")==sha(canonical(baseline)),"GUIDANCE_TRANSVERSAL_PLAN_SEAL")
    resolved=resolve_transversal_pilot(spec,contract,baseline)
    resolved["transversal_guidance_evidence"]["scope"]="PRODUCTION_CONTEXTUAL_V1"
    if "design_guidance_evidence" in resolved:
        resolved["design_guidance_evidence"]["scope"]="PRODUCTION_CONTEXTUAL_V1"
    return resolved


def build_candidate(spec, plan, variant, logo_b64):
    require(variant in plan["variants"] and plan["layout"] == spec["layout"],
            "PRODUCTION_SELECTOR_VARIANT")
    if plan["layout"] == "HOME_SALY_V2":
        expected=["_home_v2.header","b_owner_notice","_home_v2.AvailableBalanceCard","_home_v2.access","_home_v2.BottomNavigation"]
        require([c["implementation"] for c in plan["components"]]==expected,"PRODUCTION_CATALOG_ADAPTER_UNSUPPORTED")
        return patterns.build(spec, logo_b64, variant)[0]
    c, t = spec["copy"], patterns.theme_of(spec)
    expected = ["header","text","hero","text","selection","field","cta"]
    require([x["family"] for x in plan["components"]] == expected, "PRODUCTION_SELECTOR_PLAN")
    require([x["implementation"] for x in plan["components"]]==["b_header","b_text","b_hero_amount","b_text","b_pattern_options","b_field","b_cta_anchored"],"PRODUCTION_CATALOG_ADAPTER_UNSUPPORTED")
    choice = plan["selection_pattern"]
    require(choice["pattern_sha256"] == sha(canonical(choice["pattern"])), "PRODUCTION_PATTERN_HASH")
    require(choice["items"] == selection_items(c), "PRODUCTION_PATTERN_COPY_BINDING")
    selection = patterns.b_pattern_options(choice["items"],choice["selected"],choice["recommended"],t,choice["pattern"])
    # Reuse the field component with one sealed placeholder, not an invented label/value.
    field = patterns.b_field(None, "", c["Otro"])
    blank = patterns.lit("", cls="flab")
    require(field.startswith(blank), "PRODUCTION_FIELD_ADAPTER_DRIFT")
    field = field[len(blank):]
    blocks = [patterns.b_status_ios(t["ink"]), patterns.b_header(logo_b64,t["ink"],True),
              patterns.b_text(c["Titulo"]),
              patterns.b_hero_amount("",c["Disponible"],c["Monto"],align=variant.lower(),label_lit=True),
              patterns.b_text(c["Pregunta"],"q"),
              selection, field]
    fixed = patterns.b_cta_anchored(c["CTA"]) + '<div class="homebar"></div>'
    css = patterns.base_css(t,spec,402,874,3) + patterns.skin_css(t,spec["cta_bg"],spec["tokens"]["color.brand.primary"])
    # All active slot styling is materialized from the sealed catalog before fitting.
    max_gap=48
    evidence=plan.get("design_guidance_evidence",{})
    if "composition" in evidence:
        require(evidence.get("scope") in ("ISOLATED_TEST_ONLY","PRODUCTION_CONTEXTUAL_V1"),"GUIDANCE_COMPOSITION_SCOPE")
        max_gap=evidence["composition"]["max_gap_px"]
        require(type(max_gap) is int and 40<=max_gap<=52,"GUIDANCE_COMPOSITION_INVALID")
    return ('<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><style>'+css+
            '</style></head><body class="skin"><div class="z">'+patterns.SPEC_BG+
            '<div class="content" data-maxgap="'+str(max_gap)+'">'+"".join(blocks)+'</div>'+fixed+'</div></body></html>')


def norm(value):
    return " ".join(unicodedata.normalize("NFC",value).split())


def read_literal(image, box, expected):
    # For deliberately grouped labels, OCR each actual line independently. The joined
    # recognized text must equal the full sealed literal, including its punctuation.
    if box.get("lines"):
        pieces = expected.split(" — ",1)
        require(len(pieces)==2 and len(box["lines"])==2,"PRODUCTION_OCR_GROUP_SHAPE")
        proofs = [read_literal(image,b,v) for b,v in zip(box["lines"],[pieces[0],"— "+pieces[1]])]
        reading = " ".join(p["text"] for p in proofs)
        require(reading==norm(expected),"PRODUCTION_OCR_GROUP_MISMATCH")
        return {"text":reading,"method":"INDEPENDENT_LINE_OCR","lines":proofs}

    x,y,w,h = [box[k] for k in ("x","y","w","h")]
    crop = image.crop((max(0,int(x)-3),max(0,int(y)-2),
                       min(image.width,int(x+w)+4),min(image.height,int(y+h)+3)))
    gray = ImageOps.grayscale(crop)
    if gray.getpixel((0,0)) < 128:
        gray = ImageOps.invert(gray)
    gray = ImageOps.expand(ImageOps.autocontrast(gray),border=16,fill=255)
    readings = []
    for lang,psm,height in (("spa",7,0),("eng",7,0),("spa+eng",6,0),("spa+eng",6,112),("spa",6,0),("eng",6,0),("spa",7,75),("eng",7,75),("spa",8,0),("eng",8,0),
                            ("eng",13,62),("spa",13,62)):
        sample = gray if not height else gray.resize((max(1,round(gray.width*height/gray.height)),height),Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        sample.save(buf,format="PNG")
        result = subprocess.run(["tesseract","stdin","stdout","-l",lang,"--psm",str(psm)],
                                input=buf.getvalue(),capture_output=True,check=True,timeout=15)
        reading = norm(result.stdout.decode())
        readings.append(reading)
        if reading == norm(expected):
            return {"text":reading,"language":lang,"psm":psm}
    raise ValueError("RENDER_FINAL_OCR:"+expected+":"+repr(readings))


def render_candidate(page,spec,plan,variant,logo_b64):
    page.set_content(build_candidate(spec,plan,variant,logo_b64),wait_until="load")
    page.evaluate("document.fonts.ready")
    theme={**patterns.theme_of(spec),"cta":spec["cta_bg"],"cta_fg":spec["cta_fg"]}
    style_evidence=page.evaluate(APPLY_STYLES_JS,style_operations(plan["component_catalog"],spec["copy"],theme))
    if "art_direction" not in plan:
        page.evaluate(patterns.FIT_JS)
    else:
        page.evaluate(patterns.SKIN_JS)
        # Composition is a per-screen decision; the technical checks below are unchanged.
        direction=plan["art_direction"]
        if direction["layout_gaps_px"]:
            page.evaluate("""gaps=>{
              const z=document.querySelector('.z'), content=document.querySelector('.content');
              if(!z||!content)throw Error('ART_COMPOSITION_CONTAINER');
              const kids=[...content.children];
              if(kids.length-1!==gaps.length)throw Error('ART_COMPOSITION_CARDINALITY');
              content.style.setProperty('--gap','0px');
              content.style.gap='0px';
              kids.forEach((e,i)=>{
                if(i){e.style.marginTop=gaps[i-1]+'px';}
              });
            }""", direction["layout_gaps_px"])
    require(page.locator("#logo").evaluate("e=>e.complete && e.naturalWidth>0"),"LOGO_MISSING")
    require(page.eval_on_selector_all("img","els=>els.every(e=>e.complete&&e.naturalWidth>0)"),"RENDER_ASSET_NOT_LOADED")
    boxes = page.eval_on_selector_all("[data-literal]", """els=>els.map(e=>{
      const range=document.createRange();range.selectNodeContents(e);
      const r=range.getBoundingClientRect(), cs=getComputedStyle(e);
      if(r.width<1||r.height<1||r.top<0||r.left<0||r.bottom>innerHeight+.5||r.right>innerWidth+.5)
        throw Error('TEXT_CLIPPED:'+e.dataset.literal);
      const unobscured=(q,n)=>[[.5,.5],[.1,.5],[.9,.5],[.5,.15],[.5,.85]].every(([a,b])=>{const h=document.elementFromPoint(q.left+q.width*a,q.top+q.height*b);return h&&n.contains(h)});
      const lines=[...e.querySelectorAll(".choice-amount,.choice-label")].map(n=>{
        const q=document.createRange();q.selectNodeContents(n);const z=q.getBoundingClientRect();
        if(z.width<1||z.height<1||z.left<0||z.right>innerWidth+.5||z.top<0||z.bottom>innerHeight+.5)
          throw Error("CHOICE_LINE_CLIPPED");
        const card=e.closest(".opt").getBoundingClientRect();
        if(z.left<card.left-.5||z.right>card.right+.5||!unobscured(z,n))
          throw Error("CHOICE_LINE_OVERFLOW_OR_OCCLUDED:"+e.dataset.literal);
        return {x:z.left,y:z.top,w:z.width,h:z.height,c:getComputedStyle(n).color};
      });
      if(!lines.length&&!unobscured(r,e))throw Error("TEXT_OCCLUDED:"+e.dataset.literal);
      return {t:e.dataset.literal,x:r.left,y:r.top,w:r.width,h:r.height,c:cs.color,lines};
    })""")
    require(Counter(b["t"] for b in boxes)==Counter(spec["copy"].values()),"PRODUCTION_LITERAL_MISMATCH")
    probe = page.evaluate(DESIGN_PROBE_JS)
    if plan["layout"] == "HOME_SALY_V2":
        nav = page.locator(".nav")
        require(nav.count()==1,"PRODUCTION_NAV_MISSING")
        active = nav.locator("div").filter(has_text=spec["copy"]["Nav1"]).first
        mark = active.locator("[data-pattern-role='nav-marker']")
        require(mark.count()==1,"PRODUCTION_NAV_ACTIVE_MISSING")
        selection_box = mark.bounding_box()
        probe["hasBottomNav"] = True
        probe["navTop"] = nav.bounding_box()["y"]
        selection_pixel = (selection_box["x"]+selection_box["width"]/2,selection_box["y"]+selection_box["height"]/2)
    else:
        choice = plan["selection_pattern"]
        require(page.locator(".opt[data-pattern-id='"+choice["pattern"]["pattern_id"]+"']").count()==len(choice["items"]),"PRODUCTION_PATTERN_NOT_RENDERED")
        rec = page.locator(".opt[data-recommended='true']")
        require(rec.count()==1 and rec.locator("[data-literal]").get_attribute("data-literal")==spec["copy"][choice["recommended"]],"PRODUCTION_RECOMMENDATION_MISSING")
        require(rec.locator(".choice-label").evaluate("e=>getComputedStyle(e).position")=="absolute","PRODUCTION_BADGE_NOT_FLOATING")
        style_evidence.append({"slot":"request.selection","pattern_id":choice["pattern"]["pattern_id"],"properties_applied":"CANONICAL_JSON_RENDERER","badge":"FLOATING"})
        selected = page.locator(".opt.sel[aria-checked='true']")
        require(selected.count()==1 and selected.locator(".chk svg").count()==1 and
                selected.locator("[data-literal]").get_attribute("data-literal")==spec["copy"][choice["selected"]],
                "PRODUCTION_SELECTION_MISSING")
        selection_box = selected.bounding_box()
        selection_pixel = (selection_box["x"]+2,selection_box["y"]+selection_box["height"]/2)
    cta = page.locator("#cta")
    require(cta.count()==1,"CTA_MISSING")
    cb = cta.bounding_box()
    png = page.screenshot()
    img = Image.open(io.BytesIO(png)).convert("RGB")
    require(img.size==(1206,2622),"PNG_SIZE")
    rgb = tuple(bytes.fromhex(spec["cta_bg"][1:]))
    require(img.getpixel((int(cb["x"]+24),int(cb["y"]+cb["height"]/2)))==rgb,"CTA_PIXEL_MISMATCH")
    require(img.getpixel(tuple(map(int,selection_pixel)))==rgb,"SELECTION_PIXEL_MISMATCH")
    contrast_boxes = [dict(line,t=b["t"]) for b in boxes for line in (b["lines"] or [b])]
    require(not contrast_failures(img,contrast_boxes),"RENDER_TEXT_CONTRAST_FAIL")
    qa = evaluate_design(probe,spec)
    # V4.3 candidates are deliberately provisional: the judge sees aesthetic
    # observations on the PNG. Publication still requires the existing score.
    if "art_direction" not in plan:
        require(qa["score"]>=5,"RENDER_DESIGN_QA_FAILED:"+json.dumps(qa))
    gap = int(re.search(r"máximo (\d+)px",qa["keys"]["balanced_space"]["evidence"]).group(1))
    return png,img,boxes,qa,gap,style_evidence


def run_production(spec,contract,out_png,out_receipt,directed_plan=None):
    verify_route(contract,"DETERMINISTIC_RECIPE",ENGINE_VERSION)
    baseline = recommend(spec,contract)
    plan = operational_plan(spec,contract,baseline) if directed_plan is None else deepcopy(directed_plan)
    require((directed_plan is None)==("art_direction" not in contract),"ART_DIRECTION_ROUTE_MISMATCH")
    require(sha(canonical(baseline))==contract["baseline_component_plan_sha256"],"PRODUCTION_BASELINE_SEAL_MISMATCH")
    if directed_plan is not None:
        require(sha(canonical(plan["art_direction"]))==contract["art_direction"],"ART_DIRECTION_SEAL_MISMATCH")
    plan_sha = sha(canonical(plan))
    require(plan_sha==contract.get("component_plan_sha256"),"PRODUCTION_PLAN_SEAL_MISMATCH")
    logo = next((b for p in Path(spec["logo_dir"]).rglob("*.png") if sha(b:=p.read_bytes())==spec["logo_sha256"]),None)
    require(logo is not None,"LOGO_SHA_MISMATCH")
    logo_b64 = base64.b64encode(crop_alpha(logo)).decode()
    reports, candidates = [], []
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=os.environ.get("CHROME_BIN") or None,channel=spec.get("chromium_channel"))
        try:
            page = browser.new_page(viewport={"width":1206,"height":2622},device_scale_factor=1)
            for variant in plan["variants"]:
                try:
                    png,img,boxes,qa,gap,style_evidence = render_candidate(page,spec,deepcopy(plan),variant,logo_b64)
                    reports.append({"variant":variant,"qa":qa["score"],"gap":gap,"state":"GEOMETRY_PASS"})
                    candidates.append((variant,png,img,boxes,qa,gap,style_evidence))
                except Exception as exc:
                    reports.append({"variant":variant,"state":"REJECTED","reason":str(exc)})
        finally:
            browser.close()
    for variant,png,img,boxes,qa,gap,style_evidence in sorted(candidates,key=lambda c:(-c[4]["score"],c[5],plan["variants"].index(c[0]))):
        try:
            proof = {key:read_literal(img,next(b for b in boxes if b["t"]==value),value) for key,value in spec["copy"].items()}
        except Exception as exc:
            reports.append({"variant":variant,"state":"OCR_REJECTED","reason":str(exc)})
            continue
        require(sha(canonical(plan))==plan_sha,"PRODUCTION_PLAN_CHANGED")
        receipt = dict(mode="PRODUCTION",engine="DETERMINISTIC_RECIPE",engine_version=ENGINE_VERSION,
                       contract_sha256=contract["spec_sha256"],sha256=sha(png),logo_sha256=sha(logo),
                       frame="SCREEN_ONLY",final_ocr="PASS",ocr_proof=proof,literals_checked=len(proof),
                       literals_missing=0,design_qa=qa,component_plan=plan,component_plan_sha256=plan_sha,
                       selected_variant=variant,candidates=reports,component_style_evidence=style_evidence,
                       baseline_component_plan_sha256=contract["baseline_component_plan_sha256"],
                       guidance_activation=contract["guidance_activation"],
                       transversal_guidance_evidence=plan["transversal_guidance_evidence"])
        # Bind actual DOM region to its sealed copy key, without OCR text matching.
        import math
        if len(set(spec["copy"].values()))==len(spec["copy"]):
            by_literal={value:key for key,value in spec["copy"].items()}
            receipt["visible_text_regions"]={}
            for b in boxes:
                x=max(0,math.floor(b["x"])-3); y=max(0,math.floor(b["y"])-3)
                right=min(img.width,math.ceil(b["x"]+b["w"])+3)
                bottom=min(img.height,math.ceil(b["y"]+b["h"])+3)
                receipt["visible_text_regions"][by_literal[b["t"]]]=[x,y,right-x,bottom-y]
        if directed_plan is not None:
            receipt["art_direction"]=deepcopy(plan["art_direction"])
            receipt["art_direction_sha256"]=sha(canonical(plan["art_direction"]))
        Path(out_png).write_bytes(png)
        Path(out_receipt).write_text(json.dumps(receipt,ensure_ascii=False))
        return
    raise ValueError("PRODUCTION_NO_VALID_CANDIDATE:"+json.dumps(reports,ensure_ascii=False))
