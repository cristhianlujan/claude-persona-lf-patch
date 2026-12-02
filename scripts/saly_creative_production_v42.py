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
    candidates, eligible = [], []
    for pattern in catalog["patterns"]:
        a = pattern["applicability"]
        reasons = []
        if pattern["family"] != "amount_selection" or pattern["business"] != spec["business"]:
            reasons.append("FAMILY_OR_IDENTITY_MISMATCH")
        if pattern["status"] != "APPROVED_INITIAL":
            reasons.append("REFERENCE_NOT_APPROVED")
        if not a["min_options"] <= len(items) <= a["max_options"] or a["columns"] != len(items):
            reasons.append("OPTION_COUNT_MISMATCH")
        if any(len(i["descriptor"]) > a["max_descriptor_chars"] or len(i["amount"]) > a["max_amount_chars"] for i in items):
            reasons.append("TEXT_CAPACITY_MISMATCH")
        if not a["exclusive"] or not a["compact"]:
            reasons.append("CONTEXT_MISMATCH")
        if a["requires_recommended"] and not recommended:
            reasons.append("RECOMMENDATION_REQUIRED")
        candidates.append({"pattern_id":pattern["pattern_id"],"version":pattern["version"],
                           "eligible":not reasons,"reasons":reasons or ["APPROVED_REFERENCE","THREE_SHORT_EXCLUSIVE_OPTIONS","COMPACT_CONTEXT"]})
        if not reasons:
            eligible.append(pattern)
    # An ambiguous choice must not silently become list-order preference.
    require(len(eligible) == 1, "PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
    pattern = eligible[0]
    return {"pattern":pattern,"pattern_sha256":sha(canonical(pattern)),
            "catalog_sha256":sha(canonical(catalog)),"candidates":candidates,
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
    if layout == "SOLICITAR_ADELANTO_V1":
        require(set(c) == SOLICITAR and contract["functional_state"]["selected"] == "Opcion2",
                "PRODUCTION_SELECTOR_SOLICITAR_CONTRACT")
        choice = recommend_selection(spec,contract)
        return {
            "layout": layout, "library": LIBRARY,
            "selection_pattern": choice,
            "components": [
                {"family":"header","implementation":"b_header","reason":"Retorno a la pantalla anterior"},
                {"family":"text","implementation":"b_text","keys":["Titulo"],"reason":"Identificar la operación"},
                {"family":"hero","implementation":"b_hero_amount","keys":["Disponible","Monto"],"reason":"Monto como dato principal"},
                {"family":"text","implementation":"b_text","keys":["Pregunta"],"reason":"Introducir selección"},
                {"family":"selection","implementation":"b_pattern_options","keys":["Opcion1","Opcion2","Opcion3"],
                 "pattern_id":choice["pattern"]["pattern_id"],"pattern_version":choice["pattern"]["version"],
                 "selected":choice["selected"],"recommended":choice["recommended"],
                 "reason":"Referencia aprobada y compatible por atributos del catálogo"},
                {"family":"field","implementation":"b_field","keys":["Otro"],"reason":"Permitir importe alternativo"},
                {"family":"cta","implementation":"b_cta_anchored","keys":["CTA"],"reason":"Acción primaria única"},
            ],
            "variants":["LEFT","CENTER"],
            "excluded":[{"family":"access","reason":"Navegación no equivale a seleccionar importe"},
                        {"family":"summary","reason":"No hay comisión ni restante sellados"}],
        }
    require(layout == "HOME_SALY_V2", "PRODUCTION_SELECTOR_UNKNOWN_LAYOUT")
    require(set(c) == HOME and contract["functional_state"]["selected"] == "Nav1",
            "PRODUCTION_SELECTOR_HOME_CONTRACT")
    return {
        "layout": layout, "library": LIBRARY,
        "components":[
            {"family":"header","implementation":"_home_v2.header","keys":["Saludo"],"reason":"Referencia Home SALY v2 aprobada"},
            {"family":"operational_notice","implementation":"b_owner_notice",
             "keys":["Aviso","AvisoDetalle","AvisoAccion"],"reason":"Estado temporal con aviso crema aprobado; no producto"},
            {"family":"balance_card","implementation":"_home_v2.AvailableBalanceCard",
             "keys":["Disponible","Monto","CTA","Descuento","DescuentoFecha"],"reason":"Monto, CTA y descuento integrados"},
            {"family":"access","implementation":"_home_v2.access",
             "keys":["Acceso1","Acceso2","Acceso3","Acceso4"],"style":"icon_and_label",
             "reason":"Cuatro accesos con icono de identidad y nombre, sin caja"},
            {"family":"navigation","implementation":"_home_v2.BottomNavigation",
             "keys":["Nav1","Nav2","Nav3","Nav4"],"selected":"Nav1","reason":"Barra aprobada con indicador activo"},
        ],
        "variants":["A"],
        "excluded":[{"family":"system_notice","reason":"AV-01/02/03 sustituidos por referencia aprobada"},
                    {"family":"banner","reason":"No hay campaña en el contrato"},
                    {"family":"access.divided_list","reason":"Consume más altura y cambia referencia aprobada"}],
    }


def build_candidate(spec, plan, variant, logo_b64):
    require(variant in plan["variants"] and plan["layout"] == spec["layout"],
            "PRODUCTION_SELECTOR_VARIANT")
    if plan["layout"] == "HOME_SALY_V2":
        # Exactly the owner's existing reference recipe, not a new visual approximation.
        return patterns.build(spec, logo_b64, variant)[0]
    c, t = spec["copy"], patterns.theme_of(spec)
    expected = ["header","text","hero","text","selection","field","cta"]
    require([x["family"] for x in plan["components"]] == expected, "PRODUCTION_SELECTOR_PLAN")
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
    # Screen-only composition adjustments; all selection styling is read from JSON.
    css += (".skin .cta.anch{bottom:18px;border-radius:25px;min-height:50px}"
            ".skin .field{font-size:16px;font-weight:500;color:" + t["muted"] + "}")
    return ('<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><style>'+css+
            '</style></head><body class="skin"><div class="z">'+patterns.SPEC_BG+
            '<div class="content" data-maxgap="48">'+"".join(blocks)+'</div>'+fixed+'</div></body></html>')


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
    page.evaluate(patterns.FIT_JS)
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
        mark = active.locator("span[style*='width:48px']")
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
    require(qa["score"]>=5,"RENDER_DESIGN_QA_FAILED:"+json.dumps(qa))
    gap = int(re.search(r"máximo (\d+)px",qa["keys"]["balanced_space"]["evidence"]).group(1))
    return png,img,boxes,qa,gap


def run_production(spec,contract,out_png,out_receipt):
    verify_route(contract,"DETERMINISTIC_RECIPE",ENGINE_VERSION)
    plan = recommend(spec,contract)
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
                    png,img,boxes,qa,gap = render_candidate(page,spec,deepcopy(plan),variant,logo_b64)
                    reports.append({"variant":variant,"qa":qa["score"],"gap":gap,"state":"GEOMETRY_PASS"})
                    candidates.append((variant,png,img,boxes,qa,gap))
                except Exception as exc:
                    reports.append({"variant":variant,"state":"REJECTED","reason":str(exc)})
        finally:
            browser.close()
    for variant,png,img,boxes,qa,gap in sorted(candidates,key=lambda c:(-c[4]["score"],c[5],plan["variants"].index(c[0]))):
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
                       selected_variant=variant,candidates=reports)
        Path(out_png).write_bytes(png)
        Path(out_receipt).write_text(json.dumps(receipt,ensure_ascii=False))
        return
    raise ValueError("PRODUCTION_NO_VALID_CANDIDATE:"+json.dumps(reports,ensure_ascii=False))
