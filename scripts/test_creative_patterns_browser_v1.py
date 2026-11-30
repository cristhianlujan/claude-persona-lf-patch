"""Chromium smoke: synthetic identities only, no production IO.
Run from scripts/: python test_creative_patterns_browser_v1.py
Requires playwright, pillow and Chromium at CHROMIUM_PATH (default /usr/bin/chromium).
This proves geometry/literal visibility, not original image fidelity or complete design_qa_v1.
"""
from playwright.sync_api import sync_playwright
from test_creative_patterns_generic_v1 import GenericPatterns
import creative_patterns_v1 as p
import saly_creative_render_v1 as renderer
from PIL import Image, ImageDraw
import base64
import hashlib
import io
import os
import copy

COLORS=dict(bg='#F4F7FA',surface='#FFFFFF',ink='#10243A',muted='#42556A',line='#D0D9DF',tint='#E8F5EC',accent='#008200',band='#10243A',band_ink='#FFFFFF',reward_icon='#B47812',reward_bg='#FFF4DB',benefits_icon='#603CC4',benefits_bg='#F4EFFA',nav_inactive='#42556A',danger='#A01B22',warn='#975A00',warn_bg='#FFF4DB')

def png_asset(size, color):
    im=Image.new('RGB',size,color)
    ImageDraw.Draw(im).rectangle((4,4,24,24),fill='#008200')
    buf=io.BytesIO(); im.save(buf,format='PNG')
    return buf.getvalue()

def spec_for(business):
    spec=GenericPatterns().generic_spec()
    spec['business']=business
    roles=p.THEME_ROLES.get(business,p.THEME_ROLES['SALY'])
    if business=='CUSTOM':
        roles={k:'custom.'+k for k in COLORS}
        spec['theme_roles']=roles
        spec['theme_shape']=p.THEME_SHAPE['SALY']
    # Shared identity aliases must resolve to one value; never overwrite a primary role with a secondary role.
    spec['tokens']={}
    for k,v in roles.items():
        spec['tokens'].setdefault(v,COLORS[k])
    spec['schema_version']='SALY_RENDER_SPEC_V3'
    spec['visual']={'components':spec.pop('components')}
    if business=='CUSTOM':
        for k in ('theme_roles','theme_shape'):
            spec['visual'][k]=spec.pop(k)
    return spec

def check(browser,spec,logo,variant,case):
    html,literals=p.build(spec,logo,variant)
    page=browser.new_page(viewport={'width':spec['width'],'height':spec['height']})
    try:
        page.set_content(html)
        page.evaluate(p.FIT_JS)
        bad=page.eval_on_selector_all('[data-literal]', '''els=>els.filter(e=>{const r=e.getBoundingClientRect();if(r.width<1||r.height<1||r.top<0||r.left<0||r.bottom>innerHeight+.5||r.right>innerWidth+.5)return true;const pts=[[.5,.5],[.1,.5],[.9,.5]].map(([a,b])=>document.elementFromPoint(r.left+r.width*a,r.top+r.height*b));return pts.some(h=>!h||!e.contains(h));}).map(e=>e.dataset.literal)''')
        found=page.eval_on_selector_all('[data-literal]','els=>els.map(e=>e.dataset.literal)')
        assert set(literals)==set(found),(case,'copy',set(literals)^set(found))
        assert not bad,(case,variant,bad)
        assert page.eval_on_selector_all('img','els=>els.every(e=>e.complete && e.naturalWidth>0)'),case
        assert page.locator('#logo').count()==1
        assert page.locator('#cta').count()==1
        assert page.eval_on_selector('#cta','e=>getComputedStyle(e).backgroundColor')=='rgb(0, 130, 0)'
        assert Image.open(io.BytesIO(page.screenshot())).size==(spec['width'],spec['height'])
        print('PASS',spec['business'],case,variant,len(literals),'literals visible',flush=True)
    finally:
        page.close()

def cases(business):
    spec=spec_for(business)
    for variant in p.candidate_variants(spec):
        yield spec,variant,'campaign_state'
    habitual=copy.deepcopy(spec)
    del habitual['visual']['components']['banner'];del habitual['copy']['Banner']
    for variant in p.candidate_variants(habitual):
        yield habitual,variant,'habitual_state'
    for style in p.NAV_STYLES:
        case=copy.deepcopy(habitual)
        case['copy'].update(NavAction='Acción',NavProfile='Perfil')
        case['visual']['components']['navigation']={'items':[{'icon':'home','label':'Inicio'},{'icon':'wallet','label':'Acción'},{'icon':'user','label':'Perfil'}],'active':0,'style':style,'action_index':1}
        yield case,'MINIMAL','nav_'+style
    raw=png_asset((96,96),'#D0D9DF')
    photo={'data_b64':base64.b64encode(raw).decode(),'sha256':hashlib.sha256(raw).hexdigest()}
    for style in p.BANNER_STYLES:
        case=copy.deepcopy(spec)
        case['copy'].update(BannerDetail='Detalle',BannerAction='Ver más')
        banner={'title':'Información','detail':'Detalle','action':'Ver más','icon':'star','style':style,'dismissible':True}
        if style.startswith('photo_'): banner['photo']=photo
        if style=='carousel': banner.update(page_count=4,page_index=1)
        case['visual']['components']['banner']=banner
        yield case,'CAMPAIGN','banner_'+style
    for style in p.ACCESS_STYLES:
        case=copy.deepcopy(habitual)
        case['copy'].update(AccessDetail='Detalle',AccessValue='Dato',AccessAction='Ver más',Access2='Perfil')
        access={'items':[{'icon':'user','label':'Cuenta','detail':'Detalle','value':'Dato','action':'Ver más'},{'icon':'home','label':'Perfil'}],'columns':2,'enriched':True,'style':style}
        if style=='carousel': access.update(page_count=4,page_index=1)
        case['visual']['components']['access']=access
        yield case,'MINIMAL','access_'+style
        if style in p.ACCESS_REPLACEMENT_STYLES:
            simple=copy.deepcopy(habitual)
            simple['copy'].update(Access2='Perfil',Access3='Historial',Access4='Inicio rápido')
            simple['visual']['components']['access']={'items':[{'icon':'user','label':'Cuenta'},{'icon':'home','label':'Perfil'},{'icon':'clock','label':'Historial'},{'icon':'wallet','label':'Inicio rápido'}],'columns':4,'enriched':False,'style':style}
            yield simple,'MINIMAL','access_simple_'+style

def composition_cases(business):
    identity=spec_for(business)
    for kind in ('form','tracking'):
        spec=GenericPatterns().compose_spec(kind)
        spec['business']=business
        spec['tokens']=identity['tokens']
        for key in ('theme_roles','theme_shape'):
            if key in identity['visual']:
                spec['visual'][key]=identity['visual'][key]
        for variant in p.candidate_variants(spec):
            yield spec,variant,'compose_'+kind

def replacement_composition_cases(business):
    identity=spec_for(business)
    for style in p.ACCESS_REPLACEMENT_STYLES:
        spec=GenericPatterns().compose_spec('tracking')
        spec['business']=business
        spec['tokens']=identity['tokens']
        for key in ('theme_roles','theme_shape'):
            if key in identity['visual']:
                spec['visual'][key]=identity['visual'][key]
        spec['copy'].update(AccessA='Cuenta',AccessB='Perfil')
        entries=spec['visual']['composition']['blocks']
        entries.insert(-1,{'component':'access','params':{'style':style,'columns':2,'items':[
            {'icon':'user','label':{'copy_key':'AccessA'}},{'icon':'home','label':{'copy_key':'AccessB'}}]}})
        yield spec,'AIRY','compose_access_'+style

def check_replacement_quality(browser,spec,logo,case):
    # Real renderer metrics, no substitute score; select at least one eligible candidate.
    results=[]
    page=browser.new_page(viewport={'width':spec['width'],'height':spec['height']})
    try:
        for variant in p.candidate_variants(spec):
            html,literals=p.build(spec,logo,variant)
            page.set_content(html,wait_until='load')
            page.evaluate('document.fonts.ready')
            page.evaluate(p.FIT_JS)
            boxes=page.eval_on_selector_all('[data-literal]', '''els=>els.map(e=>{
                const r=e.getBoundingClientRect();return {t:e.dataset.literal,x:r.left,y:r.top,w:r.width,h:r.height,c:getComputedStyle(e).color};
            })''')
            visible=page.eval_on_selector_all('[data-literal]', '''els=>els.every(e=>{
                const r=e.getBoundingClientRect();
                if(r.width<1||r.height<1||r.top<0||r.left<0||r.bottom>innerHeight+.5||r.right>innerWidth+.5)return false;
                return [[.5,.5],[.1,.5],[.9,.5]].every(([a,b])=>{const h=document.elementFromPoint(r.left+r.width*a,r.top+r.height*b);return h&&e.contains(h);});
            })''')
            image=Image.open(io.BytesIO(page.screenshot())).convert('RGB')
            probe=page.evaluate(renderer.DESIGN_PROBE_JS)
            qa=renderer.evaluate_design(probe,spec)
            if case.startswith('candidate_'):
                print('COMPONENT_QA_DETAIL',spec['business'],case,variant,
                      {k:v['evidence'] for k,v in qa['keys'].items() if not v['score']},flush=True)
            low=renderer.contrast_failures(image,boxes)
            found=page.eval_on_selector_all('[data-literal]','els=>els.map(e=>e.dataset.literal)')
            cta=page.locator('#cta')
            logo_ok=page.eval_on_selector('#logo','e=>e.complete && e.naturalWidth>0')
            hard=visible and set(found)==set(literals) and not low and logo_ok and cta.count()==1 and image.size==(spec['width'],spec['height'])
            if hard:
                box=cta.bounding_box()
                rgb=tuple(int(spec['cta_bg'][i:i+2],16) for i in (1,3,5))
                hard=image.getpixel((int(box['x']+8),int(box['y']+box['height']/2)))==rgb
            results.append((variant,qa['score'],bool(hard),low))
        assert any(score>=5 and hard for _,score,hard,_ in results),(case,results)
        print('ACCESS_DESIGN_QA_PASS',spec['business'],case,results,flush=True)
    finally:
        page.close()

def component_candidate_cases(business):
    identity=spec_for(business)
    ref=lambda k:{"copy_key":k}
    for family,styles in (("selection",p.SELECTION_CANDIDATE_STYLES),("field",p.FIELD_CANDIDATE_STYLES),("summary",p.SUMMARY_CANDIDATE_STYLES)):
        for style in styles:
            spec=GenericPatterns().compose_spec("form")
            spec["business"]=business
            spec["tokens"]=identity["tokens"]
            for key in ("theme_roles","theme_shape"):
                if key in identity["visual"]:
                    spec["visual"][key]=identity["visual"][key]
            entries=spec["visual"]["composition"]["blocks"]
            if family=="summary":
                spec["copy"].update(SummaryLabel="Disponibilidad",SummaryValue="Activa")
                entries[1]={"component":"summary","params":{"style":style,"rows":[
                    {"icon":"user","label":ref("Label"),"value":ref("Value")},
                    {"icon":"clock","label":ref("SummaryLabel"),"value":ref("SummaryValue"),"highlight":True}]}}
            else:
                entry=next(e for e in entries if e["component"]==family)
                entry["params"]["style"]=style
                if family=="selection":
                    spec["copy"].update(ChoiceValue="Nivel 2",ChoiceDetail="Incluido")
                    entry["params"]["items"][0]["disabled"]=True
                    entry["params"]["items"][1].update(value=ref("ChoiceValue"),detail=ref("ChoiceDetail"))
            yield spec,"AIRY","candidate_"+family+"_"+style

def main():
    logo=base64.b64encode(png_asset((100,30),'white')).decode()
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=os.environ.get('CHROMIUM_PATH','/usr/bin/chromium'),args=['--no-sandbox'])
        count=0
        qa_count=0
        component_qa_count=0
        try:
            for business in ['LF','SALY-001','CUSTOM']:
                for spec,variant,case in list(cases(business))+list(composition_cases(business))+list(replacement_composition_cases(business))+list(component_candidate_cases(business)):
                    check(browser,spec,logo,variant,case)
                    count+=1
                    if any(case.endswith('_'+style) for style in p.ACCESS_REPLACEMENT_STYLES):
                        check_replacement_quality(browser,spec,logo,case)
                        qa_count+=1
                    if case.startswith('candidate_'):
                        check_replacement_quality(browser,spec,logo,case)
                        component_qa_count+=1
        finally:
            browser.close()
        assert count==180,count
        assert qa_count==54,qa_count
        assert component_qa_count==27,component_qa_count
        print('COMPONENT_CANDIDATE_QA_MATRIX_PASS',component_qa_count)
        print('ACCESS_QA_MATRIX_PASS',qa_count)
        print('BROWSER_SMOKE_PASS',count)

if __name__=='__main__':
    main()
