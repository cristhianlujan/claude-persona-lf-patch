"""SALY v0.4 — fail-closed QA for the pilot DTCG subset and bound PNGs.
Contrast is audited for rendered flat text/background pairs, not all WCAG.
Requires Pillow. No network, no API, no production writes.
"""
from __future__ import annotations
import argparse, hashlib, json, math, re, sys
from pathlib import Path
from PIL import Image

CHANNELS = {"mobile": (390,844), "web": (1440,900), "slide": (1600,900), "social": (1080,1350)}
DOMAINS = {
 "1_strategy_and_semiotics": ("strategy","audience","semiotics"),
 "2_w3c_design_tokens": ("palette","typography","geometry"),
 "3_generative_art_direction": ("photography","light_and_depth","visual_treatment"),
 "4_channel_and_risk_governance": ("channels","quality","risks")}
PALETTE = ("paper","surface","ink","muted","line","subtle","brand","cta","onCta","charcoal","warm")
TYPE = {"family":"fontFamily","headingFamily":"fontFamily","metricFamily":"fontFamily","regular":"fontWeight","bold":"fontWeight","body":"dimension","small":"dimension","title":"dimension","display":"dimension","number":"dimension","lineHeight":"number"}
GEOMETRY = ("unit","space","radius","stroke","accent")


def need(ok, code):
    if not ok: raise ValueError(code)
def read_json(path): return json.loads(Path(path).read_text(encoding="utf-8"))
def sha_file(path): return hashlib.sha256(Path(path).read_bytes()).hexdigest()
def canon_sha(obj): return hashlib.sha256(json.dumps(obj,ensure_ascii=False,sort_keys=True,separators=(",", ":"),allow_nan=False).encode("utf-8")).hexdigest()
def finite_num(x): return type(x) in (int,float) and math.isfinite(x)
def text_ok(x): return isinstance(x,str) and bool(x.strip()) and len(x)<=1500

def token_value(node, typ):
    need(isinstance(node,dict) and node.get("$type")==typ and "$value" in node, f"TOKEN_TYPE_{typ}")
    v=node["$value"]
    if typ=="color":
        need(isinstance(v,dict) and v.get("colorSpace")=="srgb" and v.get("alpha",1)==1,"TOKEN_SRGB_OPAQUE")
        c=v.get("components"); need(isinstance(c,list) and len(c)==3 and all(finite_num(x) and 0<=x<=1 for x in c),"TOKEN_COLOR_COMPONENTS")
        return tuple(round(x*255) for x in c)
    if typ=="dimension":
        need(isinstance(v,dict) and v.get("unit")=="px" and finite_num(v.get("value")) and 0<v["value"]<=200,"TOKEN_DIMENSION_PX")
        return v["value"]
    if typ=="fontFamily":
        need(isinstance(v,str) and bool(re.fullmatch(r"[A-Za-z0-9 -]{1,64}",v)),"TOKEN_FONT_FAMILY")
    elif typ=="fontWeight": need(type(v)==int and 100<=v<=900,"TOKEN_FONT_WEIGHT")
    elif typ=="number": need(finite_num(v) and 1<=v<=2,"TOKEN_LINE_HEIGHT")
    else: raise ValueError("TOKEN_TYPE_UNSUPPORTED")
    return v

def parse_hex(s):
    need(isinstance(s,str) and bool(re.fullmatch(r"#[0-9A-Fa-f]{6}",s)),"IDENTITY_COLOR_HEX")
    return tuple(int(s[i:i+2],16) for i in (1,3,5))
def validate_identity_lock(lock):
    need(isinstance(lock,dict) and lock.get("schema_version")=="identity_lock.v1" and lock.get("brand")=="SALY" and text_ok(lock.get("source_authority")) and lock.get("policy")=="OFFICIAL_HASH_VERIFIED_ASSET","IDENTITY_LOCK_SCHEMA")
    need(lock.get("authority")=="SUPABASE" and lock.get("storage_mirror_non_authoritative")=="GOOGLE_DRIVE","SSOT_AUTHORITY_REQUIRED")
    for k in ("anchor","cta"):need(isinstance(lock.get(k),dict) and text_ok(lock[k].get("usage")),"IDENTITY_LOCK_ROLE")
    anchor,cta=(parse_hex(lock[k]["hex"]) for k in ("anchor","cta"))
    assets=lock.get("official_assets");need(isinstance(assets,list) and bool(assets),"OFFICIAL_ASSET_REGISTRY_REQUIRED")
    for a in assets:
        need(isinstance(a,dict) and a.get("format") in ("PNG","SVG") and a.get("approval_status")=="APPROVED" and all(text_ok(a.get(k)) for k in ("code","file","source")) and bool(re.fullmatch(r"[0-9a-f]{64}",str(a.get("sha256","")))),"OFFICIAL_ASSET_ENTRY_INVALID")
    need(len({a["code"] for a in assets})==len(assets) and len({(a["format"],a["sha256"]) for a in assets})==len(assets),"OFFICIAL_ASSET_REGISTRY_AMBIGUOUS")
    return anchor,cta

def official_asset(lock,digest,fmt):
    validate_identity_lock(lock)
    matches=[a for a in lock['official_assets'] if a['sha256']==digest and a['format']==fmt]
    need(len(matches)==1,"OFFICIAL_ASSET_HASH_NOT_REGISTERED")
    return matches[0]


def validate_tokens(tokens,lock):
    need(isinstance(tokens,dict),"TOKENS_OBJECT")
    need(set(tokens)-{"$schema","$description"}=={"palette","typography","geometry"},"TOKEN_GROUPS")
    p,t,g=(tokens.get(x) for x in ("palette","typography","geometry"))
    need(all(isinstance(x,dict) for x in (p,t,g)),"TOKEN_GROUP_OBJECT")
    need(set(p)==set(PALETTE) and set(t)==set(TYPE) and set(g)==set(GEOMETRY),"TOKEN_ROLE_COVERAGE")
    colors={k:token_value(p[k],"color") for k in PALETTE}
    ty={k:token_value(t[k],typ) for k,typ in TYPE.items()}
    geo={k:token_value(g[k],"dimension") for k in GEOMETRY}
    anchor,cta=validate_identity_lock(lock)
    need(colors["brand"]==anchor and colors["cta"]==cta and colors["onCta"]==(255,255,255),"OFFICIAL_GREEN_ROLES")
    return colors,ty,geo

def validate_territory(territory,lock):
    need(isinstance(territory,dict) and territory.get("schema_version")=="territory_master.v1" and territory.get("architecture")=="SALY_VIS_v0.4" and territory.get("cost_mode")=="ZERO_COST_ONLY","TERRITORY_VERSION_SCOPE")
    need(bool(re.fullmatch(r"T[123]",str(territory.get("territory_id","")))),"TERRITORY_ID")
    need(territory.get("status")=="CANDIDATE_PILOT_NOT_SELECTED","TERRITORY_NOT_CANDIDATE")
    for d,keys in DOMAINS.items():
        obj=territory.get(d); need(isinstance(obj,dict),f"DOMAIN_MISSING_{d}")
        need(all(isinstance(obj.get(k),dict) and obj[k] for k in keys),f"DIMENSION_COVERAGE_{d}")
    sem=territory["1_strategy_and_semiotics"]["semiotics"]
    alt=sem.get("alternatives",[])
    need(isinstance(alt,list) and len(alt)>=2 and all(isinstance(a,dict) and all(text_ok(a.get(k)) for k in ("id","structure","tradeoff")) for a in alt),"STRUCTURE_ALTERNATIVES")
    need(len({a["id"] for a in alt})==len(alt) and len({a["structure"] for a in alt})==len(alt) and sem.get("selected") in {a["id"] for a in alt},"STRUCTURE_SELECTION")
    gov=territory["4_channel_and_risk_governance"]; q=gov["quality"]; ch=gov["channels"]
    need(set(ch)==set(CHANNELS),"CHANNEL_COVERAGE")
    for k,(w,h) in CHANNELS.items():
        x=ch[k]; need(isinstance(x,dict) and x.get("size")==[w,h],f"CHANNEL_SIZE_{k}")
        keys=["title","subtitle","eyebrow","disclaimer"]
        if k in {"mobile","web","social"}: keys.append("cta")
        if k=="mobile": keys += ["label","amount","helper"]
        if k=="web": keys += ["panel_title"]
        need(all(text_ok(x.get(key)) for key in keys),f"COPY_COVERAGE_{k}")
        if k=="web": need(isinstance(x.get("steps"),list) and len(x["steps"])==3 and all(text_ok(s) for s in x["steps"]),"WEB_STEPS")
        if k=="slide": need(isinstance(x.get("cards"),list) and len(x["cards"])==3 and all(isinstance(a,dict) and text_ok(a.get("title")) and text_ok(a.get("body")) for a in x["cards"]),"SLIDE_CARDS")
    need(q.get("contrast_min")==4.5 and q.get("green_cap")==0.25 and q.get("max_repair_cycles")==2,"QUALITY_POLICY_DRIFT")
    lo=q.get("logo");need(isinstance(lo,dict) and lo.get("policy")=="OFFICIAL_HASH_VERIFIED_ASSET","STRICT_LOGO_POLICY")
    validate_identity_lock(lock)
    need(lo.get("identity_lock_sha256")==canon_sha(lock),"IDENTITY_LOCK_BINDING")
    need(sem.get('layout_mode') in {'modular','editorial','architectural'},'LAYOUT_MODE')
    art=territory['3_generative_art_direction']['visual_treatment']
    need(art.get('fallback_mode')==sem['layout_mode'] and art.get('slot_channels')==list(CHANNELS),'EDITORIAL_SLOT_BINDING')
    need(isinstance(art.get('optional_spots'),dict) and set(art['optional_spots'])<=set(art['slot_channels']),'EDITORIAL_SLOT_SCOPE')
    tokens=territory["2_w3c_design_tokens"].get("tokens")
    return validate_tokens(tokens,lock)

def luminance(rgb):
    def linear(c):
        v=c/255.0
        return v/12.92 if v<=0.04045 else ((v+0.055)/1.055)**2.4
    r,g,b=map(linear,rgb);return 0.2126*r+0.7152*g+0.0722*b

def contrast(a,b):
    x,y=sorted((luminance(a),luminance(b)))
    return (y+0.05)/(x+0.05)

def valid_rgb(x): return isinstance(x,(list,tuple)) and len(x)==3 and all(type(v)==int and 0<=v<=255 for v in x)
def token_pairs(colors):
    pairs=[("ink","paper"),("ink","surface"),("muted","paper"),("muted","surface"),("ink","subtle"),("muted","subtle"),("onCta","cta"),("onCta","charcoal")]
    return [{"fg":a,"bg":b,"ratio":round(contrast(colors[a],colors[b]),4),"pass":contrast(colors[a],colors[b])>=4.5} for a,b in pairs]

def green_pixels(path,anchor,cta):
    with Image.open(path) as src:
        need(src.format=="PNG","RENDER_PNG_REQUIRED"); need(src.width*src.height<=20_000_000,"RENDER_TOO_LARGE")
        rgba=src.convert("RGBA");need(rgba.getchannel("A").getextrema()==(255,255),"RENDER_OPAQUE_REQUIRED")
        rgb=rgba.convert("RGB");total=rgb.width*rgb.height; histogram=rgb.getcolors(maxcolors=total)
        exact=near=broad=union=0
        import colorsys
        for count,(r,g,b) in histogram:
            ex=(r,g,b) in (anchor,cta)
            ne=any(max(abs(r-a[0]),abs(g-a[1]),abs(b-a[2]))<=16 for a in (anchor,cta))
            h,s,v=colorsys.rgb_to_hsv(r/255,g/255,b/255)
            gr=75<=h*360<=165 and s>=0.25 and v>=0.18
            exact+=count*ex; near+=count*ne; broad+=count*gr; union+=count*(ne or gr)
        return {"width":rgb.width,"height":rgb.height,"total_pixels":total,"exact_brand_or_cta_pixels":exact,"near_brand_or_cta_pixels":near,"broad_green_pixels":broad,"union_green_pixels":union,"green_fraction":union/total,"green_percent":round(100*union/total,4),"pass":union/total<=0.25}

def assess(territory,png,receipt=None,tokens=None,identity_lock=None):
    colors,_,_=validate_territory(territory,identity_lock)
    embedded=territory["2_w3c_design_tokens"]["tokens"]
    if tokens is not None: need(canon_sha(tokens)==canon_sha(embedded),"TOKEN_EXPORT_BINDING")
    tp=token_pairs(colors); gp=green_pixels(png,colors["brand"],colors["cta"])
    report={"schema":"SALY_QA_REPORT_V1","structure":"PASS","token_pairs":tp,"green":gp,"render_sha256":sha_file(png),"render_text_pairs":[],"strict_identity":"UNVERIFIED","status":"UNVERIFIED_WITHOUT_RENDER_RECEIPT"}
    if receipt is None:
        if not all(x["pass"] for x in tp) or not gp["pass"]: report["status"]="FAIL"
        return report
    need(isinstance(receipt,dict) and receipt.get("schema")=="SALY_RENDER_RECEIPT_V1","RECEIPT_SCHEMA")
    need(receipt.get("territory_sha256")==canon_sha(territory) and receipt.get("tokens_sha256")==canon_sha(embedded) and receipt.get("identity_lock_sha256")==canon_sha(identity_lock) and receipt.get("png_sha256")==report["render_sha256"],"RENDER_RECEIPT_BINDING")
    channel=receipt.get("channel"); need(channel in CHANNELS and [gp["width"],gp["height"]]==list(CHANNELS[channel]),"PNG_CHANNEL_DIMENSIONS")
    pairs=receipt.get("text_pairs");need(isinstance(pairs,list) and len(pairs)>0,"DOM_TEXT_PAIRS_REQUIRED")
    expected_text_count=receipt.get("visible_text_count");need(type(expected_text_count)==int and expected_text_count==len(pairs),"DOM_TEXT_COVERAGE")
    for x in pairs:
        ok=x.get("verified") is True and x.get("inside_canvas") is True and valid_rgb(x.get("fg")) and valid_rgb(x.get("bg"))
        ratio=contrast(x["fg"],x["bg"]) if ok else None
        report["render_text_pairs"].append({"text":x.get("text"),"fg":x.get("fg"),"bg":x.get("bg"),"ratio":round(ratio,4) if ratio is not None else None,"inside_canvas":x.get("inside_canvas"),"pass":ok and ratio>=4.5,"reason":x.get("reason")})
    asset=receipt.get("logo",{})
    try:
        registered=official_asset(identity_lock,asset.get("sha256"),asset.get("format"))
        strict=asset.get('asset_code')==registered['code'] and asset.get('embedded_source_verified') is True and asset.get('display_integrity_verified') is True and asset.get('mode')=='OFFICIAL_HASH_VERIFIED_ASSET'
    except (ValueError,KeyError,TypeError): strict=False
    report["strict_identity"]="OFFICIAL_HASH_VERIFIED_ASSET" if strict else "FAIL_OFFICIAL_ASSET_BINDING"
    report["identity_information"]=[] if any(x['format']=='SVG' for x in identity_lock['official_assets']) else ['INFO: VECTOR_MASTER_NOT_IN_SUPABASE_REGISTRY']
    report["technical_logo_binding"]="PASS" if strict else "FAIL"
    report["layout"]=receipt.get("layout")
    report["technical_pass"]=all(x["pass"] for x in tp) and gp["pass"] and all(x["pass"] for x in report["render_text_pairs"]) and receipt.get("layout",{}).get("pass") is True and strict
    report["status"]="PASS_STRICT_IDENTITY" if report["technical_pass"] else "FAIL"
    report["limitations"]=["Receipt and PNG must come from trusted renderer; hashes bind bytes but do not authenticate author.","Contrast checks actual flat text/background CSS pairs; no gradient, image-backed or translucent text supported.","No full accessibility, market validation, ranking or independent judge claim."]
    return report

def main():
    p=argparse.ArgumentParser();p.add_argument("--territory",required=True);p.add_argument("--tokens");p.add_argument("--identity-lock",required=True);p.add_argument("--png",required=True);p.add_argument("--receipt");p.add_argument("--output");p.add_argument("--allow-technical-only",action="store_true");a=p.parse_args()
    try:
        r=assess(read_json(a.territory),a.png,read_json(a.receipt) if a.receipt else None,read_json(a.tokens) if a.tokens else None,read_json(a.identity_lock))
        s=json.dumps(r,ensure_ascii=False,indent=2);print(s)
        if a.output: Path(a.output).write_text(s+"\n",encoding="utf-8")
        return 0 if r["status"]=="PASS_STRICT_IDENTITY" else 2
    except (ValueError,KeyError,TypeError,OSError) as e: print(json.dumps({"status":"FAIL","error":str(e)},ensure_ascii=False),file=sys.stderr);return 2
if __name__=="__main__": raise SystemExit(main())
