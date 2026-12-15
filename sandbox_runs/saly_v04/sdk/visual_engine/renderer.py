"""SALY v0.4 — deterministic HTML/CSS/SVG compiler + local Chromium renderer.
Four real rendered views. Strict official source-hash binding, PNG or SVG.
No model calls, network, paid dependency or publication. See README.
"""
from __future__ import annotations
import argparse, base64, hashlib, html, json, re, shutil, subprocess, sys
from pathlib import Path
from xml.etree import ElementTree as ET
from playwright.sync_api import sync_playwright
from PIL import Image
from qa_checks import (CHANNELS, assess, canon_sha, need, read_json, sha_file, validate_territory, official_asset)

CSS = r'''
*{box-sizing:border-box}html,body{margin:0;width:100%;height:100%}body{font-family:var(--font);font-weight:400;color:var(--ink);background:var(--paper);font-size:16px;line-height:1.35;font-synthesis:none;-webkit-font-smoothing:antialiased}h1,h2,p,figure{margin:0}h1{font-family:var(--headingFont);font-weight:700;line-height:1.04;letter-spacing:-.02em}h2{font-weight:600;line-height:1.18}button{font:inherit}.canvas{position:relative;width:100%;height:100%;overflow:hidden;background:var(--paper)}.logo{display:block;width:210px;height:79px;object-fit:contain;flex:none}.brand-header{display:flex;align-items:center;justify-content:space-between}.eyebrow{font-weight:600;font-size:13px;letter-spacing:.10em;text-transform:uppercase;color:var(--muted)}.note{color:var(--muted);font-size:13px;line-height:1.4}.cta{display:inline-flex;align-items:center;justify-content:space-between;gap:18px;background:var(--cta);color:var(--onCta);border:0;border-radius:var(--radius);padding:14px 20px;font-weight:600;min-height:48px;text-align:left}.cta svg{width:20px;height:20px;flex:none}.amount,.num{font-family:var(--metricFont);font-variant-numeric:tabular-nums;letter-spacing:-.025em;font-weight:700}.spot{display:block;width:100%;height:100%;object-fit:cover}.progress{width:100%;height:22px;display:block}.foot{border-top:1px solid var(--line);padding-top:12px}.module{background:var(--surface);border-radius:var(--radius)}.dark{background:var(--charcoal);color:#fff}.dark .note,.dark .eyebrow{color:#fff}.dark .num{color:var(--brand)}.marker{width:38px;height:5px;background:var(--brand)}
/* T1: balanced modular sequence, separate components and functional green. */
.modular{padding:36px 64px}.modular .module{box-shadow:0 8px 30px rgba(20,45,30,.07);border:1px solid var(--line)}.modular .spot{object-fit:contain}.modular .brand-header{margin-left:-49px}.modular .hero1{display:grid;grid-template-columns:1fr 1fr;gap:62px;align-items:center;flex:1}.modular .copy1{display:grid;gap:25px;justify-items:start}.modular.web{display:flex;flex-direction:column;gap:26px}.modular.web h1{font-size:71px}.modular.web .copy1>p:not(.eyebrow){font-size:24px;max-width:560px;color:var(--muted)}.modular.web .flow1{padding:28px;display:grid;gap:12px}.modular.web .flow1 h2{font-size:28px}.modular.web .ill1{height:228px;background:var(--paper);border-radius:14px}.modular .step1{display:flex;align-items:center;gap:20px;background:var(--paper);border-radius:14px;padding:15px;font-size:20px}.modular .step1 .num{font-size:23px}.modular.mobile{padding:18px 20px;display:grid;grid-template-rows:64px auto auto 1fr auto auto;gap:16px}.modular.mobile .brand-header{margin-left:-47px}.modular.mobile .logo{width:190px;height:71px}.modular.mobile h1{font-size:34px;margin:10px 0}.modular.mobile .intro1>p:last-child{font-size:15px;color:var(--muted)}.modular.mobile .balance1{padding:22px;display:grid;gap:12px}.modular.mobile .amount{font-size:49px}.modular.mobile .decision1{display:grid;grid-template-columns:120px 1fr;gap:12px;align-items:center;padding:16px}.modular.mobile .decision1 .spot{height:130px}.modular.mobile .decision1 h2{font-size:19px;margin-bottom:8px}.modular.mobile .cta{width:100%;min-height:58px}.modular.slide{display:flex;flex-direction:column;gap:26px}.modular.slide h1{font-size:76px;margin-top:16px}.modular.slide .lead1{font-size:25px;color:var(--muted);margin-top:18px}.modular.slide .tiles1{display:grid;grid-template-columns:1.15fr 1fr;grid-template-rows:1fr 1fr;gap:20px;flex:1}.modular.slide .tile1{padding:30px;display:flex;flex-direction:column;gap:16px}.modular.slide .tile1:first-child{grid-row:span 2;border-top:8px solid var(--brand)}.modular.slide .tile1 h2{font-size:30px}.modular.slide .tile1 p{font-size:22px;color:var(--muted)}.modular.slide .tile1 .spot{height:210px}.modular.slide .num{font-size:25px}.modular.social{padding:42px 64px;display:flex;flex-direction:column;gap:24px}.modular.social .logo{width:290px;height:109px}.modular.social .brand-header{margin-left:-72px}.modular.social h1{font-size:105px;margin:20px 0}.modular.social .lead1{font-size:30px;color:var(--muted)}.modular.social .heroill1{flex:1;min-height:0;padding:30px;display:grid;grid-template-rows:1fr auto;gap:18px}.modular.social .heroill1 img{min-height:0;height:100%;max-height:540px}.modular.social .cta{font-size:28px;align-self:flex-start;padding:22px 30px}.modular.social .foot .note{font-size:19px}
/* T2: publishing asymmetry, image-led. Opaque editorial plates preserve audited contrast. */
.editorial h1{font-weight:400;letter-spacing:-.035em}.editorial .logo{width:210px;height:79px}.editorial .rule2{border-top:1px solid var(--line)}.editorial .spot{object-position:64% center}.editorial.web .photo2{position:absolute;right:0;top:0;width:56%;height:100%}.editorial.web .folio2{position:absolute;left:44px;top:32px;width:625px;padding:0 26px 24px;background:var(--paper);border-bottom:1px solid var(--line)}.editorial.web .folio2 .logo{margin-left:-52px}.editorial.web h1{font-size:68px;margin:21px 0}.editorial.web .lead2{font-size:23px;line-height:1.44;max-width:530px}.editorial.web .cta{margin-top:25px;font-size:19px}.editorial.web .index2{position:absolute;left:70px;bottom:104px;width:510px;display:grid;gap:13px}.editorial.web .index2 h2{font-size:20px}.editorial.web .row2{display:flex;gap:16px;padding:14px 0;border-top:1px solid var(--line);font-size:18px}.editorial.web .foot{position:absolute;left:70px;bottom:31px;width:520px}.editorial.mobile{padding:16px 20px;display:grid;grid-template-rows:62px auto auto 1fr auto auto;gap:14px}.editorial.mobile .logo{margin-left:-49px;width:190px;height:71px}.editorial.mobile h1{font-size:33px;margin:8px 0}.editorial.mobile .lead2{font-size:15px;color:var(--muted)}.editorial.mobile .photo2{height:166px;border-radius:6px;overflow:hidden}.editorial.mobile .photo2 .spot{object-position:70% 40%}.editorial.mobile .ledger2{border-top:1px solid var(--line);border-bottom:1px solid var(--line);padding:16px 0;display:grid;align-content:center;gap:12px}.editorial.mobile .amount{font-size:44px}.editorial.mobile .cta{width:100%}.editorial.slide{padding:32px 60px;display:grid;grid-template-columns:1.15fr .85fr;grid-template-rows:90px auto 1fr auto;gap:24px 46px}.editorial.slide .brand-header{grid-column:1/-1;margin-left:-50px}.editorial.slide h1{font-size:66px;margin:18px 0}.editorial.slide .lead2{font-size:23px;max-width:720px;color:var(--muted)}.editorial.slide .photo2{grid-column:2;grid-row:2/4;min-height:0;overflow:hidden;border-radius:6px}.editorial.slide .photo2 .spot{object-position:72% center}.editorial.slide .list2{display:grid;align-content:center}.editorial.slide .row2{display:grid;grid-template-columns:64px 1fr;gap:20px;padding:24px 0;border-top:1px solid var(--line)}.editorial.slide .num{font-size:23px}.editorial.slide .row2 h2{font-size:26px;margin-bottom:7px}.editorial.slide .row2 p{font-size:19px;color:var(--muted)}.editorial.slide .foot{grid-column:1/-1}.editorial.social .photo2{position:absolute;top:0;left:0;width:100%;height:840px}.editorial.social .photo2 .spot{object-position:center 42%}.editorial.social .plate2{position:absolute;top:38px;left:48px;width:505px;padding:0 22px 25px;background:var(--paper);border-bottom:1px solid var(--line)}.editorial.social .plate2 .logo{width:250px;height:94px;margin-left:-65px}.editorial.social .plate2 h1{font-size:82px;margin-top:20px}.editorial.social .bottom2{position:absolute;left:0;right:0;top:840px;bottom:0;background:var(--paper);padding:46px 60px;display:flex;flex-direction:column;justify-content:space-between}.editorial.social .lead2{font-size:34px;max-width:880px}.editorial.social .cta{align-self:flex-start;font-size:29px;padding:22px 30px}.editorial.social .foot .note{font-size:19px}
/* T3: architectural grid, deep anchors and tabular data. */
.architectural{padding:32px 56px}.architectural .brand-header{margin-left:-49px}.architectural .bento3{display:grid;gap:12px}.architectural .panel3{border-radius:4px;padding:26px;border:1px solid var(--line)}.architectural .panel3.dark{border-color:var(--charcoal)}.architectural .photo3{overflow:hidden;border-radius:4px}.architectural .num,.architectural .amount,.architectural .eyebrow{font-family:var(--metricFont)}.architectural.mobile{padding:16px 18px;display:flex;flex-direction:column;gap:14px}.architectural.mobile .brand-header{height:62px;margin-left:-47px}.architectural.mobile .logo{width:190px;height:71px}.architectural.mobile h1{font-size:33px;margin:8px 0}.architectural.mobile .lead3{font-size:15px;color:var(--muted)}.architectural.mobile .bento3{grid-template-columns:1fr 110px;grid-template-rows:minmax(176px,1.15fr) minmax(140px,1fr);gap:8px;flex:1;align-content:stretch}.architectural.mobile .balance3{grid-column:1/-1;padding:18px;display:grid;gap:10px}.architectural.mobile .amount{font-size:43px}.architectural.mobile .detail3{padding:14px;display:flex;flex-direction:column;justify-content:center;gap:10px}.architectural.mobile .detail3 h2{font-size:19px}.architectural.mobile .detail3 p{font-size:13px}.architectural.mobile .cta{width:100%}.architectural.web{display:flex;flex-direction:column;gap:16px}.architectural.web .bento3{flex:1;grid-template-columns:1.07fr .93fr;grid-template-rows:1fr 148px;min-height:0}.architectural.web .leadpanel3{display:flex;flex-direction:column;justify-content:space-between;align-items:flex-start;padding:40px}.architectural.web h1{font-size:70px;max-width:690px}.architectural.web .lead3{font-size:22px;max-width:570px}.architectural.web .photo3{grid-column:2;grid-row:1/3}.architectural.web .photo3 .spot{object-position:50% 62%}.architectural.web .process3{display:grid;grid-template-columns:repeat(3,1fr);gap:0;padding:0}.architectural.web .process3>div{padding:15px;border-right:1px solid var(--line);display:grid;align-content:center;gap:10px}.architectural.web .process3>div:last-child{border:0}.architectural.web .num{font-size:25px}.architectural.web .cta{font-size:20px}.architectural.slide{display:flex;flex-direction:column;gap:18px}.architectural.slide h1{font-size:66px;margin:12px 0}.architectural.slide .lead3{font-size:24px;color:var(--muted)}.architectural.slide .bento3{flex:1;min-height:0;grid-template-columns:1.12fr .85fr 1fr;grid-template-rows:1fr 1fr}.architectural.slide .photo3{grid-column:3;grid-row:1/3}.architectural.slide .panel3:first-child{grid-row:1/3;display:flex;flex-direction:column;justify-content:center;gap:30px}.architectural.slide .panel3{display:grid;align-content:center;gap:12px}.architectural.slide .num{font-size:46px}.architectural.slide .panel3 h2{font-size:28px}.architectural.slide .panel3 p{font-size:21px}.architectural.social{padding:40px 56px;display:flex;flex-direction:column;gap:18px}.architectural.social .brand-header{margin-left:-65px}.architectural.social .logo{width:275px;height:104px}.architectural.social .bento3{flex:1;min-height:0;grid-template-columns:1fr 1fr;grid-template-rows:1fr 320px}.architectural.social .headline3{grid-column:1/-1;padding:44px;display:flex;flex-direction:column;justify-content:center;gap:24px}.architectural.social h1{font-size:112px;max-width:900px}.architectural.social .photo3{grid-column:2;grid-row:2}.architectural.social .detail3{padding:24px;display:flex;flex-direction:column;justify-content:center;gap:16px}.architectural.social .detail3 p{font-size:29px}.architectural.social .cta{font-size:28px;align-self:flex-start;padding:22px 30px}.architectural.social .foot .note{font-size:19px}
'''

def modular_layout(c,s,head,cta,foot,spot,ch):
    if ch=='mobile':
        return head+f'<section class="intro1"><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p>{s["subtitle"]}</p></section><section class="module balance1"><p class="eyebrow">{s["label"]}</p><p class="amount">{s["amount"]}</p>{progress(2)}<p class="note">{s["helper"]}</p></section><section class="module decision1">{spot}<div><h2>Tu decisión</h2><p class="note">Elige después de conocer el detalle del adelanto.</p></div></section>'+cta+foot
    if ch=='web':
        steps=''.join(f'<div class="step1"><span class="num">{i+1:02d}</span><span>{escape(x)}</span></div>' for i,x in enumerate(c['steps']))
        return head+f'<section class="hero1"><div class="copy1"><div class="marker"></div><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p>{s["subtitle"]}</p>{cta}</div><div class="module flow1"><h2>{s["panel_title"]}</h2><figure class="ill1">{spot}</figure>{steps}</div></section>'+foot
    if ch=='slide':
        tiles=''.join(f'<article class="module tile1"><span class="num">{i+1:02d}</span><h2>{escape(x["title"])}</h2><p>{escape(x["body"])}</p>{spot if i==0 else ""}</article>' for i,x in enumerate(c['cards']))
        return head+f'<section><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead1">{s["subtitle"]}</p></section><div class="tiles1">{tiles}</div>'+foot
    return head+f'<section><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead1">{s["subtitle"]}</p></section><figure class="module heroill1">{spot}{progress(2)}</figure>'+cta+foot

def editorial_layout(c,s,head,cta,foot,spot,ch):
    if ch=='mobile':
        return head+f'<section><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead2">{s["subtitle"]}</p></section><figure class="photo2">{spot}</figure><section class="ledger2"><p class="eyebrow">{s["label"]}</p><p class="amount">{s["amount"]}</p><p class="note">{s["helper"]}</p></section>'+cta+foot
    if ch=='web':
        steps=''.join(f'<div class="row2"><span class="num">{i+1:02d}</span><span>{escape(x)}</span></div>' for i,x in enumerate(c['steps']))
        return f'<figure class="photo2">{spot}</figure><section class="folio2">{head}<p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead2">{s["subtitle"]}</p>{cta}</section><section class="index2"><h2>{s["panel_title"]}</h2>{steps}</section>'+foot
    if ch=='slide':
        rows=''.join(f'<article class="row2"><span class="num">{i+1:02d}</span><div><h2>{escape(x["title"])}</h2><p>{escape(x["body"])}</p></div></article>' for i,x in enumerate(c['cards']))
        return head+f'<section><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead2">{s["subtitle"]}</p></section><figure class="photo2">{spot}</figure><section class="list2">{rows}</section>'+foot
    return f'<figure class="photo2">{spot}</figure><section class="plate2">{head}<p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1></section><section class="bottom2"><p class="lead2">{s["subtitle"]}</p>{cta}{foot}</section>'

def architectural_layout(c,s,head,cta,foot,spot,ch):
    if ch=='mobile':
        return head+f'<section><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead3">{s["subtitle"]}</p></section><section class="bento3"><article class="panel3 dark balance3"><p class="eyebrow">{s["label"]}</p><p class="amount">{s["amount"]}</p><div class="marker"></div><p class="note">{s["helper"]}</p></article><article class="panel3 detail3"><h2>Tu decisión</h2><p class="note">Elige después de conocer el detalle del adelanto.</p></article><figure class="photo3">{spot}</figure></section>'+cta+foot
    if ch=='web':
        steps=''.join(f'<div><span class="num">{i+1:02d}</span><p>{escape(x)}</p></div>' for i,x in enumerate(c['steps']))
        return head+f'<section class="bento3"><article class="panel3 dark leadpanel3"><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead3">{s["subtitle"]}</p>{cta}</article><figure class="photo3">{spot}</figure><article class="panel3 process3">{steps}</article></section>'+foot
    if ch=='slide':
        panels=''.join(f'<article class="panel3 {"dark" if i==0 else ""}"><span class="num">{i+1:02d}</span><h2>{escape(x["title"])}</h2><p>{escape(x["body"])}</p></article>' for i,x in enumerate(c['cards']))
        return head+f'<section><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><p class="lead3">{s["subtitle"]}</p></section><div class="bento3">{panels}<figure class="photo3">{spot}</figure></div>'+foot
    return head+f'<section class="bento3"><article class="panel3 dark headline3"><p class="eyebrow">{s["eyebrow"]}</p><h1>{s["title"]}</h1><div class="marker"></div></article><article class="panel3 detail3"><p>{s["subtitle"]}</p></article><figure class="photo3">{spot}</figure></section>'+cta+foot

ARROW='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12h15M13 6l6 6-6 6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="square" stroke-linejoin="miter"/></svg>'

def escape(v): return html.escape(str(v),quote=True)
def rgb(c): return '#'+''.join(f'{x:02x}' for x in c)
def css_vars(colors,t,g):
    vals={**{k:rgb(v) for k,v in colors.items()},"font":f'"{t["family"]}"',"headingFont":f'"{t["headingFamily"]}"',"metricFont":f'"{t["metricFamily"]}"',"body":f'{t["body"]}px',"small":f'{t["small"]}px',"title":f'{t["title"]}px',"display":f'{t["display"]}px',"number":f'{t["number"]}px',"lh":str(t["lineHeight"]),"regular":str(t["regular"]),"bold":str(t["bold"]),**{k:f'{v}px' for k,v in g.items()}}
    return ':root{'+''.join(f'--{k}:{v};' for k,v in vals.items())+'}'

def progress(level=1):
    return '<svg class="progress" viewBox="0 0 300 28" preserveAspectRatio="none" aria-hidden="true">'+''.join(f'<rect x="{i*102}" y="8" width="96" height="12" fill="var(--{"brand" if i<level else "subtle"})"/>' for i in range(3))+'</svg>'

def visual_spot():
    return '''<svg viewBox="0 0 900 340" preserveAspectRatio="xMidYMid meet" aria-hidden="true"><g stroke="var(--line)" stroke-width="1" fill="var(--paper)"><rect x="50" y="65" width="240" height="210"/><rect x="330" y="65" width="240" height="210"/><rect x="610" y="65" width="240" height="210"/></g><rect x="91" y="110" width="158" height="120" fill="var(--warm)"/><rect x="371" y="110" width="158" height="120" fill="var(--charcoal)"/><rect x="651" y="110" width="158" height="120" fill="var(--brand)"/><path d="M290 170H330 M570 170H610" fill="none" stroke="var(--ink)" stroke-width="3"/><g fill="var(--ink)"><rect x="91" y="241" width="45" height="3"/><rect x="371" y="241" width="45" height="3"/><rect x="651" y="241" width="45" height="3"/></g></svg>'''

def logo_data(territory,logo_path,allow_png,lock):
    p=Path(logo_path);data=p.read_bytes();digest=hashlib.sha256(data).hexdigest();fmt=p.suffix.lower()
    need(fmt in (".png",".svg"),"OFFICIAL_ASSET_FORMAT_REQUIRED")
    registered=official_asset(lock,digest,fmt[1:].upper())
    if fmt=='.svg':
        # Preserve exact file bytes; reject active/external content. No reserialization.
        need(len(data)<=5_000_000 and not re.search(rb'<!DOCTYPE|<!ENTITY|<\?xml-stylesheet',data,re.I),"SVG_UNSAFE_XML")
        root=ET.fromstring(data);need(root.tag in ('svg','{http://www.w3.org/2000/svg}svg'),"SVG_ROOT")
        for e in root.iter():
            tag=e.tag.rsplit('}',1)[-1].lower()
            need(tag not in {"script","foreignobject","image","iframe","object","embed","style","animate","animatetransform","set","text"},"SVG_UNSUPPORTED_ACTIVE_OR_NONVECTOR_CONTENT")
            for k,v in e.attrib.items():
                key=k.rsplit('}',1)[-1].lower()
                need(not key.startswith('on') and (key!='href' or v.startswith('#')) and not re.search(r'javascript:|https?://|@import|url\(\s*["\']?(?!#)[^)]',v,re.I),"SVG_EXTERNAL_OR_ACTIVE_CONTENT")
        mime='image/svg+xml';fmt='SVG'
    elif fmt=='.png':
        with Image.open(p) as im:need(im.format=='PNG',"PNG_FORMAT");im.verify()
        mime='image/png';fmt='PNG'
    else: raise ValueError("OFFICIAL_ASSET_FORMAT_REQUIRED")
    uri=f'data:{mime};base64,'+base64.b64encode(data).decode('ascii')
    return uri,{"format":fmt,"mode":"OFFICIAL_HASH_VERIFIED_ASSET","sha256":digest,"filename":p.name,"asset_code":registered["code"]}

def optional_spot(territory,asset_dir,channel):
    art=territory['3_generative_art_direction']['visual_treatment'].get('optional_spots',{}).get(channel)
    if art is None:return None,None
    need(isinstance(art,dict) and art.get('review_status')=='REVIEWED_NO_TEXT_NO_LOGO' and isinstance(art.get('review_ref'),str) and bool(art['review_ref'].strip()) and re.fullmatch(r'[0-9a-f]{64}',str(art.get('sha256',''))),"SPOT_REVIEW_AND_HASH_REQUIRED")
    p=(Path(asset_dir)/art['file']).resolve();need(p.parent==Path(asset_dir).resolve(),"SPOT_PATH_SCOPE")
    data=p.read_bytes();need(hashlib.sha256(data).hexdigest()==art['sha256'],"SPOT_HASH_MISMATCH")
    with Image.open(p) as im:
        need(im.format in ('PNG','JPEG') and im.width*im.height<=20_000_000,"SPOT_FORMAT");mime='image/png' if im.format=='PNG' else 'image/jpeg';im.verify()
    return 'data:'+mime+';base64,'+base64.b64encode(data).decode('ascii'),{"sha256":art['sha256'],"review_ref":art.get('review_ref'),"review_status":art['review_status']}

def fallback(mode):
    if mode=='editorial':return '<svg viewBox="0 0 800 400" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><rect width="800" height="400" fill="var(--warm)"/><rect x="0" width="310" height="400" fill="var(--subtle)"/><rect x="345" y="36" width="380" height="328" fill="var(--surface)"/><rect x="380" y="60" width="160" height="280" fill="var(--paper)"/><rect x="560" y="60" width="140" height="280" fill="var(--line)"/></svg>'
    if mode=='architectural':return '<svg viewBox="0 0 800 400" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><rect width="800" height="400" fill="var(--charcoal)"/><rect x="35" y="35" width="350" height="330" fill="var(--surface)"/><rect x="405" y="35" width="360" height="145" fill="var(--line)"/><rect x="405" y="200" width="160" height="165" fill="var(--warm)"/><rect x="585" y="200" width="180" height="165" fill="var(--ink)"/><rect x="35" y="35" width="12" height="330" fill="var(--brand)"/></svg>'
    return visual_spot()

def compile_html(territory,channel,logo_uri,lock,spot_uri=None):
    colors,t,g=validate_territory(territory,lock); c=territory['4_channel_and_risk_governance']['channels'][channel];w,h=CHANNELS[channel]
    mode=territory["1_strategy_and_semiotics"]["semiotics"]["layout_mode"]
    spot=f'<img class="spot" src="{spot_uri}" alt="Recurso editorial revisado">' if spot_uri else fallback(mode)
    s={k:escape(v) for k,v in c.items() if isinstance(v,str)}
    head=f'<header class="brand-header"><img class="logo" src="{logo_uri}" alt="SALY"></header>'
    cta=f'<button class="cta" type="button">{s.get("cta","")}{ARROW}</button>'
    foot=f'<footer class="foot"><p class="note">{s["disclaimer"]}</p></footer>'
    body={"modular":modular_layout,"editorial":editorial_layout,"architectural":architectural_layout}[mode](c,s,head,cta,foot,spot,channel)
    svg_class=' svg-master' if logo_uri.startswith('data:image/svg+xml') else ''
    return f'<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width={w},height={h},initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src \'none\'; img-src data:; style-src \'unsafe-inline\'; font-src \'none\';"><title>SALY {escape(channel)} — piloto</title><style>{css_vars(colors,t,g)}{CSS}</style></head><body><main class="canvas {channel} {mode}{svg_class}">{body}</main></body></html>'

# Every non-empty text node inside canvas: actual CSS and nearest opaque background.
# Refuse opacity/gradient/image under text rather than assuming contrast.
AUDIT_JS = r'''() => {
 const canvas=document.querySelector('.canvas'), cb=canvas.getBoundingClientRect();
 const rgb=s=>{const m=s.match(/^rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?\)$/);return m?{rgb:[+m[1],+m[2],+m[3]],a:m[4]===undefined?1:+m[4]}:null};
 const walker=document.createTreeWalker(canvas,NodeFilter.SHOW_TEXT);let n;const rows=[];const issues=[];
 const inside=r=>r.width>0&&r.height>0&&r.left>=cb.left-0.8&&r.top>=cb.top-0.8&&r.right<=cb.right+0.8&&r.bottom<=cb.bottom+0.8;
 while(n=walker.nextNode()){
   const txt=n.textContent.trim();if(!txt)continue;const el=n.parentElement;
   if(el.closest('svg')){issues.push('UNSUPPORTED_SVG_TEXT');continue;}
   const st=getComputedStyle(el),range=document.createRange();range.selectNodeContents(n);const rects=[...range.getClientRects()];
   if(st.display==='none'||st.visibility==='hidden'||!rects.length){issues.push('HIDDEN_TEXT:'+txt);continue;}
   let fg=rgb(st.color), bg=null,reason=null, p=el;
   if(!fg||fg.a!==1)reason='TEXT_COLOR_NOT_OPAQUE';
   for(let a=el;a;a=a.parentElement){const c=getComputedStyle(a);if(+c.opacity!==1||c.filter!=='none'||c.mixBlendMode!=='normal'||c.backdropFilter!=='none')reason='UNSUPPORTED_COMPOSITING';}
   while(p){const c=getComputedStyle(p), b=rgb(c.backgroundColor);if(c.backgroundImage!=='none'){reason='NON_FLAT_BACKGROUND';break;}if(!b){reason='BACKGROUND_COLOR_UNSUPPORTED';break;}if(b.a===1){bg=b.rgb;break;}if(b.a!==0){reason='TRANSLUCENT_BACKGROUND';break;}p=p.parentElement;}
   if(!bg&&!reason)reason='BACKGROUND_UNVERIFIED';
   let clipped=false;
   for(let a=el;a&&a!==canvas;a=a.parentElement){const c=getComputedStyle(a);if(['hidden','clip','scroll','auto'].includes(c.overflowX)||['hidden','clip','scroll','auto'].includes(c.overflowY)){const ar=a.getBoundingClientRect();if(rects.some(r=>r.left<ar.left-0.8||r.right>ar.right+0.8||r.top<ar.top-0.8||r.bottom>ar.bottom+0.8))clipped=true;}}
   const bounded=rects.every(inside)&&!clipped;
   rows.push({text:txt.slice(0,200),fg:fg?fg.rgb:null,bg,verified:!reason,inside_canvas:bounded,reason:reason||(!bounded?'TEXT_CLIPPED_OR_OUTSIDE':null),font_family:st.fontFamily,font_size:st.fontSize});
 }
 const logo=canvas.querySelector('img.logo'); if(!logo||!logo.complete||!logo.naturalWidth)issues.push('LOGO_DECODE_FAILED');
 const buttons=[...canvas.querySelectorAll('button')]; if(buttons.some(b=>!inside(b.getBoundingClientRect())))issues.push('BUTTON_OUTSIDE');
 if(canvas.scrollHeight>canvas.clientHeight+1||canvas.scrollWidth>canvas.clientWidth+1)issues.push('CANVAS_OVERFLOW');
 const ls=logo?getComputedStyle(logo):null; const logoSafe=!!logo&&logo.complete&&logo.naturalWidth>0&&ls.objectFit==='contain'&&ls.filter==='none'&&ls.transform==='none'&&+ls.opacity===1&&ls.clipPath==='none'&&ls.mixBlendMode==='normal';
 return {text_pairs:rows,visible_text_count:rows.length,layout:{pass:issues.length===0&&rows.every(x=>x.inside_canvas),issues,canvas:[cb.width,cb.height]},logo_src:logo?logo.getAttribute('src'):null,logo_display_verified:logoSafe};
}'''

def render(territory,logo_path,outdir,allow_png=False,chromium=None,asset_dir=None,identity_lock=None):
    colors,t,g=validate_territory(territory,identity_lock); path=Path(outdir);path.mkdir(parents=True,exist_ok=True)
    # Strict preflight before opening browser or creating render files.
    logo_uri,logo=logo_data(territory,logo_path,allow_png,identity_lock)
    font_bindings={}
    for family in dict.fromkeys(t[k] for k in ('family','headingFamily','metricFamily')):
        rows=[]
        for style in ('Regular','Bold'):
            match=subprocess.run(['fc-match','-f','%{family}\n%{file}\n',family+':style='+style],capture_output=True,text=True,check=True).stdout.splitlines()
            need(len(match)>=2 and match[0].split(',')[0]==family,f'REQUIRED_FONT_UNAVAILABLE:{family}:{match}')
            rows.append({'style':style,'sha256':sha_file(match[1])})
        font_bindings[family]=rows
    font_match=t['family']
    exe=chromium or shutil.which('chromium') or shutil.which('chromium-browser') or shutil.which('google-chrome')
    need(bool(exe),'LOCAL_CHROMIUM_REQUIRED')
    reports={}
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=exe,headless=True,args=['--no-sandbox','--disable-dev-shm-usage','--disable-background-networking','--disable-gpu','--font-render-hinting=none','--force-color-profile=srgb'])
        try:
            for channel,(w,h) in CHANNELS.items():
                spot_uri,spot=optional_spot(territory,asset_dir or Path(logo_path).parent,channel)
                markup=compile_html(territory,channel,logo_uri,identity_lock,spot_uri)
                html_path=path/f'{channel}.html';png_path=path/f'{channel}.png';receipt_path=path/f'{channel}.receipt.json'
                html_path.write_text(markup,encoding='utf-8')
                ctx=browser.new_context(viewport={'width':w,'height':h},device_scale_factor=1,locale='es-PE',timezone_id='America/Lima',color_scheme='light',reduced_motion='reduce',offline=True)
                page=ctx.new_page();page.route('**/*',lambda route:route.abort());page.set_content(markup,wait_until='load');page.evaluate('document.fonts.ready');page.locator('img.logo').evaluate('(e)=>e.decode()')
                if spot_uri:page.locator('img.spot').evaluate('(e)=>e.decode()')
                audit=page.evaluate(AUDIT_JS);need(audit.pop('logo_src')==logo_uri,'EMBEDDED_LOGO_URI_DRIFT')
                need(audit.pop('logo_display_verified'),'LOGO_DISPLAY_INTEGRITY')
                # The data URI retains original source bytes exactly; verify independently.
                need(hashlib.sha256(base64.b64decode(logo_uri.split(',',1)[1],validate=True)).hexdigest()==logo['sha256'],'EMBEDDED_LOGO_HASH_DRIFT')
                page.screenshot(path=str(png_path),animations='disabled',scale='css',full_page=False)
                receipt={'schema':'SALY_RENDER_RECEIPT_V1','channel':channel,'territory_id':territory['territory_id'],'territory_sha256':canon_sha(territory),'tokens_sha256':canon_sha(territory['2_w3c_design_tokens']['tokens']),'identity_lock_sha256':canon_sha(identity_lock),'html_sha256':sha_file(html_path),'png_sha256':sha_file(png_path),'logo':{**logo,'embedded_source_verified':True,'display_integrity_verified':True},'spot':spot,'editorial_slot':{'status':'REVIEWED_RASTER' if spot else 'DETERMINISTIC_FALLBACK','channel':channel} if spot else None,'renderer':{'engine':'Chromium','version':browser.version,'font_family':font_match,'font_bindings':font_bindings,'device_scale_factor':1,'offline':True},**audit}
                receipt_path.write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
                report=assess(territory,png_path,receipt,identity_lock=identity_lock);(path/f'{channel}.qa.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8');reports[channel]=report;ctx.close()
        finally:browser.close()
    summary={'territory_id':territory['territory_id'],'technical_pass':all(x['technical_pass'] for x in reports.values()),'strict_identity_pass':all(x['strict_identity']=='OFFICIAL_HASH_VERIFIED_ASSET' for x in reports.values()),'channels':{k:{'status':x['status'],'png_sha256':x['render_sha256'],'green_percent':x['green']['green_percent'],'min_contrast':min(y['ratio'] for y in x['render_text_pairs'] if y['ratio'] is not None),'text_pairs':len(x['render_text_pairs']),'layout':x['layout'],'strict_identity':x['strict_identity']} for k,x in reports.items()}}
    (path/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n',encoding='utf-8');return summary

def main():
    p=argparse.ArgumentParser();p.add_argument('--territory',required=True);p.add_argument('--logo',required=True);p.add_argument('--identity-lock',required=True);p.add_argument('--out',required=True);p.add_argument('--assets');p.add_argument('--chromium');p.add_argument('--allow-approved-png-for-test',action='store_true');a=p.parse_args()
    try:
        s=render(read_json(a.territory),a.logo,a.out,a.allow_approved_png_for_test,a.chromium,a.assets,read_json(a.identity_lock));print(json.dumps(s,ensure_ascii=False,indent=2));return 0 if s['technical_pass'] and s['strict_identity_pass'] else 2
    except (ValueError,KeyError,TypeError,OSError,ET.ParseError) as e:print(json.dumps({'status':'FAIL','error':str(e)},ensure_ascii=False),file=sys.stderr);return 2
if __name__=='__main__':raise SystemExit(main())
