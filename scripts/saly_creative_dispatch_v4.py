"""Render a sealed SALY screen from a production recipe or an owner-delivered GPT layout."""
import base64
import hashlib
import html
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import unicodedata

from PIL import Image, ImageOps
from playwright.sync_api import sync_playwright
from saly_creative_contract_v4 import ENGINES, VERSION, canonical, require, seal, verify_route
from saly_creative_render_v1 import crop_alpha, DESIGN_PROBE_JS, evaluate_design
from creative_patterns_v1 import theme_of

DEVICE = dict(model="iPhone 16 Pro", width=1206, height=2622, logical_width=402,
              logical_height=874, scale=3, frame="SCREEN_ONLY")
SCENARIOS = {"26": ("Seleccionar el importe de adelanto", "Opcion2", "MONTO_RECOMENDADO_SELECCIONADO"),
             "27": ("Consultar el adelanto y acceder a servicios", "Nav1", "ADELANTO_EN_PROCESO")}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def compile_contract(spec):
    experiment = spec["experiment"]
    require(experiment in {"26-A", "26-B", "27-A", "27-B"}, "EXPERIMENT_INVALID")
    objective, selected, state = SCENARIOS[experiment[:2]]
    mode = spec["mode"]
    require(mode == ("PRODUCTION" if experiment.endswith("A") else "EXPLORE"), "EXPERIMENT_MODE_MISMATCH")
    require(spec["state_code"] == state and selected in spec["copy"], "STATE_MISMATCH")
    require((spec["width"], spec["height"]) == (1206, 2622), "DEVICE_MISMATCH")
    contract = {k:spec[k] for k in ("project_id","business","order_id","item_id","tokens",
                                     "cta_bg","cta_fg","logo_asset_id","logo_sha256")}
    contract.update(schema_version=VERSION, mode=mode, engine=ENGINES[mode], engine_version="4.1",
                    source_spec_sha256=spec["spec_sha256"], device=DEVICE, objective=objective,
                    functional_state={"code":state,"selected":selected},
                    required_copy=list(spec["copy"].values()), restrictions=["Solo textos del pedido", "SCREEN_ONLY"])
    if mode == "PRODUCTION":
        contract["recipe"] = spec["layout"]
    else:
        contract["reference_patterns"] = [spec["layout"]]
    return seal(contract)


# Each component supplies its literal key, bounds in logical points, font size and treatment.
def recipe(layout):
    if layout == "SOLICITAR_ADELANTO_V1":
        return [
            ["Titulo",22,72,358,43,25,"title"],["Disponible",22,133,358,40,17,"soft"],
            ["Monto",22,173,358,76,44,"soft"],["Pregunta",22,286,358,48,22,"title"],
            *[[f"Opcion{i+1}",22,349+74*i,358,60,18,"card"] for i in range(3)],
            ["Otro",22,650,358,70,18,"card"],["CTA",22,802,358,54,19,"action"]]
    require(layout == "HOME_SALY_V2", "RECIPE_UNKNOWN")
    return [
        ["Saludo",20,62,362,45,24,"title"],["Disponible",20,114,362,35,15,"soft"],
        ["Monto",20,149,362,65,40,"soft"],["CTA",20,223,362,50,18,"action"],
        ["Aviso",20,298,362,42,19,"soft"],["AvisoDetalle",20,340,362,42,15,"soft"],
        ["AvisoAccion",20,382,362,34,15,"link"],["Descuento",20,437,212,50,17,"card"],
        ["DescuentoFecha",235,437,147,50,17,"card"],
        *[[f"Acceso{i+1}",20+184*(i%2),540+102*(i//2),178,82,16,"card"] for i in range(4)],
        *[[f"Nav{i+1}",6+98*i,818,96,50,13,"nav"] for i in range(4)]]


def document(spec, contract, nodes, logo):
    require(isinstance(nodes,list) and len(nodes)==len(spec["copy"]), "COMPOSITION_COUNT")
    tokens=spec["tokens"]
    theme=theme_of(spec)
    ink=theme["ink"]
    bg=theme["surface"]
    selected=contract["functional_state"]["selected"]
    styles={"title":(bg,ink),"card":(bg,ink),"nav":(bg,ink),"link":(bg,spec["cta_bg"]),
            "soft":(theme["tint"],ink),"action":(spec["cta_bg"],spec["cta_fg"])}
    parts=['<meta charset="utf-8"><style>*{box-sizing:border-box}body{margin:0;font-family:Arial,sans-serif}'+
           'section{position:absolute;display:grid;place-items:center;border-radius:14px}span{white-space:nowrap}</style>',
           '<img id="logo" style="position:absolute;top:14px;left:22px;width:78px;height:36px;object-fit:contain" src="data:image/png;base64,'+
           base64.b64encode(crop_alpha(logo)).decode()+'">']
    seen=set()
    occupied=[(22,14,78,36)]
    for key,x,y,w,h,size,role in nodes:
        require(key in spec["copy"] and key not in seen and role in styles, "COMPOSITION_NODE")
        require(all(type(v) is int for v in (x,y,w,h,size)) and min(x,y)>=0 and w>0 and h>0
                and x+w<=402 and y+h<=874 and 12<=size<=58, "COMPOSITION_GEOMETRY")
        require((role=="action")==(key=="CTA"), "CTA_ROLE")
        require(all(x+w<=a or a+c<=x or y+h<=b or b+d<=y for a,b,c,d in occupied), "COMPOSITION_OVERLAP")
        occupied.append((x,y,w,h))
        seen.add(key)
        fill,fg=styles[role]
        border=spec["cta_bg"] if key==selected else (theme['line'] if role=='card' else fill)
        weight=700 if role in ("title","action") or key in ("Monto",selected) else 500
        if key==selected:
            fill,fg=theme["tint"],spec["cta_bg"]
        elid='id="cta"' if key=="CTA" else ''
        parts.append(f'<section {elid} style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;background:{fill};'
                     f'color:{fg};border:{3 if key==selected else 1}px solid {border};font-weight:{weight};font-size:{size}px">'
                     f'<span data-key="{html.escape(key,quote=True)}">{html.escape(spec["copy"][key])}</span></section>')
    return ''.join(parts)


def normalized(text):
    return ' '.join(unicodedata.normalize('NFC',text).split())


def run(spec, out_png, out_receipt, delivery):
    contract=compile_contract(spec)
    if contract["mode"]=="EXPLORE":
        require(isinstance(delivery,dict) and delivery.get("order_id")==spec["order_id"]
                and delivery.get("source_spec_sha256")==spec["spec_sha256"],"GPT_COMPOSITION_BINDING")
        nodes=delivery["nodes"]
        engine="GPT_COMPOSITION"
    else:
        require(delivery is None,"PRODUCTION_COMPOSITION_FORBIDDEN")
        nodes=recipe(contract["recipe"])
        engine="DETERMINISTIC_RECIPE"
    verify_route(contract,engine,"4.1")
    logo=next((b for p in Path(spec["logo_dir"]).rglob("*.png") if digest(b:=p.read_bytes())==spec["logo_sha256"]),None)
    require(logo is not None,"LOGO_SHA_MISMATCH")
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=os.environ.get("CHROME_BIN") or None,channel=spec.get("chromium_channel"))
        page=browser.new_page(viewport={"width":402,"height":874},device_scale_factor=3)
        page.set_content(document(spec,contract,nodes,logo))
        page.evaluate("document.fonts.ready")
        probe=page.evaluate(DESIGN_PROBE_JS)
        if any(key.startswith("Nav") for key in spec["copy"]):
            probe["hasBottomNav"]=True
            probe["navTop"]=min(y for key,x,y,w,h,size,role in nodes if key.startswith("Nav"))
        require(page.locator("#logo").evaluate("e=>e.complete && e.naturalWidth>0"),"LOGO_MISSING")
        boxes=page.locator("span[data-key]").evaluate_all("""els=>els.map(e=>{
          const a=e.getBoundingClientRect(),b=e.parentNode.getBoundingClientRect();
          if(a.left<b.left||a.right>b.right||a.top<b.top||a.bottom>b.bottom)throw Error('TEXT_CLIPPED');
          return [e.dataset.key,a.x,a.y,a.width,a.height]})""")
        png=page.screenshot()
        browser.close()
    image=Image.open(io.BytesIO(png)).convert('RGB')
    require(image.size==(1206,2622),"PNG_SIZE")
    def rgb(value):
        return tuple(bytes.fromhex(value[1:]))
    for key,x,y,w,h,size,role in nodes:
        if key=="CTA":
            require(image.getpixel(((x+8)*3,int((y+h/2)*3)))==rgb(spec["cta_bg"]),"CTA_PIXEL_MISMATCH")
        if key==contract["functional_state"]["selected"]:
            require(image.getpixel(((x+1)*3,int((y+h/2)*3)))==rgb(spec["cta_bg"]),"SELECTION_PIXEL_MISMATCH")
    ocr_proof={}
    for key,x,y,w,h in boxes:
        crop=image.crop((int(3*x)-3,int(3*y)-2,int(3*(x+w))+4,int(3*(y+h))+3))
        expected=normalized(spec["copy"][key])
        # Independent full-line recognition. Do not substitute lookalike glyphs.
        gray=ImageOps.grayscale(crop)
        if gray.getpixel((0,0))<128:
            gray=ImageOps.invert(gray)
        gray=ImageOps.expand(ImageOps.autocontrast(gray),border=16,fill=255)
        readings=[]
        for lang,psm,height in (("spa",7,0),("eng",7,0),("spa+eng",6,56),("eng",13,62),("spa",13,62)):
            sample=gray if not height else gray.resize((round(gray.width*height/gray.height),height),Image.Resampling.LANCZOS)
            buf=io.BytesIO()
            sample.save(buf,format="PNG")
            result=subprocess.run(["tesseract","stdin","stdout","-l",lang,"--psm",str(psm)],input=buf.getvalue(),
                                  capture_output=True,check=True,timeout=15)
            reading=normalized(result.stdout.decode())
            readings.append(reading)
            if reading==expected:
                ocr_proof[key]={"text":reading,"language":lang,"psm":psm}
                break
        require(key in ocr_proof,f"RENDER_FINAL_OCR:{key}:{readings}")
    qa=evaluate_design(probe,spec)
    require(qa["score"]>=5,"RENDER_DESIGN_QA_FAILED:"+json.dumps(qa))
    Path(out_png).write_bytes(png)
    receipt=dict(mode=contract["mode"],engine=engine,engine_version="4.1",contract_sha256=contract["spec_sha256"],
                 sha256=digest(png),logo_sha256=digest(logo),frame="SCREEN_ONLY",final_ocr="PASS",
                 ocr_proof=ocr_proof,literals_checked=len(boxes),literals_missing=0,design_qa=qa)
    if delivery is not None:
        receipt["composition_sha256"]=digest(canonical(delivery))
    Path(out_receipt).write_text(json.dumps(receipt,ensure_ascii=False))


if __name__=="__main__":
    spec=json.loads(Path(sys.argv[1]).read_text())
    body=os.environ.get("COMMENT_BODY","").splitlines()[1:]
    run(spec,sys.argv[2],sys.argv[3],json.loads("\n".join(body)) if body else None)
