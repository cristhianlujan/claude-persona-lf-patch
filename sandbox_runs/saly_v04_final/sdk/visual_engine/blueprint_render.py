"""SALY P5 adapter: materialize an identity-bound artistic blueprint, not a template.
Candidate-only; no provider call, semantic verdict, or production activation.
"""
from hashlib import sha256
from html import escape
from io import BytesIO
import json
from pathlib import Path
import sys
from PIL import Image, ImageFont
from cta_treatment import accent_allowed, contract as cta_contract, appearance as cta_appearance, AUDIT_FIELDS_JS


def digest(raw):
    return sha256(raw).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')


def require(ok, code):
    if not ok:
        raise ValueError(code)


def materialize(bound, resources, output, capture):
    """Reuse P5 capture; source bytes are supplied via an isolated local route."""
    p = bound['payload']
    require(bound['sha256'] == digest(canonical(p)), 'ARTBOARD_BINDING_HASH')
    require(p['state'] == 'IDENTITY_BOUND_RESOURCES_PENDING' and p['effect_authority'] is False
            and p['production_ready'] is False, 'ARTBOARD_CANDIDATE_ONLY')
    flex = "cta_treatment_contract" in p.get("effective_request", {}).get("payload", {})
    if flex:
        # Use the existing handoff verifier; a self-sealed receipt is insufficient.
        scripts = str(Path(__file__).resolve().parents[4] / 'scripts')
        if scripts not in sys.path:
            sys.path.insert(0, scripts)
        from saly_creative_blueprint_handoff_v1 import verify_reviewed_render_binding
        verify_reviewed_render_binding(bound)
    identity = p['identity_source']
    require(identity['effect_authority'] is False, 'ARTBOARD_IDENTITY_AUTHORITY')
    plan = p['plan']
    bp = plan['blueprint']
    require(bp['schema_version'] == 'CREATIVE_VISUAL_BLUEPRINT_V1' and bp['mode'] == 'PLAN_ONLY', 'ARTBOARD_BLUEPRINT')
    layout = bp['composition_layout']
    require(layout == bp['design_lock']['LOCK']['composition_layout'] and layout['canvas'] == [1080, 1350], 'ARTBOARD_GEOMETRY')
    layers = bp['layer_specs']
    require(layers == bp['design_lock']['LOCK']['layer_specs'], 'ARTBOARD_LAYER_DRIFT')
    require([x['id'] for x in layers] == [x['name'] for x in plan['components']] == [x['name'] for x in layout['regions']], 'ARTBOARD_COVERAGE')
    require([x['layer'] for x in p['bindings']] == [x['id'] for x in layers], 'ARTBOARD_IDENTITY_COVERAGE')
    require(set(resources) == {'logo', 'fonts', 'generated'}, 'ARTBOARD_RESOURCE_FIELDS')
    required_weights = {str(x['font_weight']) for x in layers if x['font_weight'] is not None}
    required_images = {x['id'] for x in layers if x['kind'] == 'generated'}
    require(set(resources['fonts']) == required_weights and set(resources['generated']) == required_images, 'ARTBOARD_RESOURCE_COVERAGE')
    output = Path(output).resolve()
    require(not output.exists() and output.parent.is_dir(), 'ARTBOARD_OUTPUT_NOT_NEW')
    require(not any((x / '.git').exists() for x in (output, *output.parents)), 'ARTBOARD_GIT_OUTPUT_FORBIDDEN')
    routes, trace = {}, {}

    def read_asset(key, spec, expected_status, mime):
        require(set(spec) == {'path', 'sha256', 'status'} and spec['status'] in expected_status, 'ARTBOARD_RESOURCE_STATUS:'+key)
        fp = Path(spec['path']).resolve(strict=True)
        require(fp.is_file() and fp.stat().st_size <= 20_000_000 and not any((x / '.git').exists() for x in fp.parents), 'ARTBOARD_RESOURCE_PATH:'+key)
        raw = fp.read_bytes()
        require(digest(raw) == spec['sha256'], 'ARTBOARD_RESOURCE_HASH:'+key)
        if mime == 'image/png':
            with Image.open(BytesIO(raw)) as im:
                require(im.format == 'PNG' and im.width * im.height <= 8_000_000, 'ARTBOARD_RESOURCE_PNG:'+key)
                im.verify()
        url = 'https://saly-assets.invalid/blueprint/'+str(len(routes))
        routes[url] = (mime, raw)
        trace[key] = {'sha256': spec['sha256'], 'status': spec['status']}
        return url, raw

    logo_url, _ = read_asset('logo', resources['logo'], {'APPROVED_EXISTING'}, 'image/png')
    require(trace['logo']['sha256'] == identity['logo_sha256'], 'ARTBOARD_LOGO_IDENTITY')
    css = ['*{box-sizing:border-box}html,body{margin:0;width:1080px;height:1350px;overflow:hidden}',
           '.canvas{position:relative;width:1080px;height:1350px;overflow:hidden;background:'+p['backdrop_color']+'}',
           '.layer{position:absolute;display:flex;overflow:hidden}.copy{width:100%;min-width:0}.layer img{width:100%;height:100%;display:block}']
    styles = {'400':'Regular', '500':'Medium', '600':'SemiBold', '700':'Bold'}
    for weight in sorted(required_weights):
        url, raw = read_asset('font:'+weight, resources['fonts'][weight], {'LOCAL_CANDIDATE_FONT','APPROVED_FONT'}, 'font/otf')
        family, style = ImageFont.truetype(BytesIO(raw), 20).getname()
        require(family == identity['font_family'] and style.replace(' ','') == styles[weight], 'ARTBOARD_FONT_IDENTITY:'+weight)
        css.append('@font-face{font-family:BlueprintInter;src:url("'+url+'") format("opentype");font-weight:'+weight+';font-style:normal;font-display:block}')
    if flex:
        require(p["effective_request"]["payload"]["cta_treatment_contract"] == cta_contract(allow_accent=accent_allowed(identity)), "ARTBOARD_CTA_CONTRACT_DRIFT")
        cycle = p.get("preventive_review_cycle", {})
        require(cycle.get("sha256") == digest(canonical(cycle.get("payload"))) and cycle["payload"]["state"] == "BLUEPRINT_REVIEW_PASS"
                and cycle["payload"]["blueprint_sha256"] == p["blueprint_sha256"]
                and cycle["payload"]["review_request"]["payload"].get("cta_treatment_contract") == cta_contract(allow_accent=accent_allowed(identity)), "ARTBOARD_CTA_REVIEW_REQUIRED")
    markup, expected = [], []
    cta_expected = {}
    for i, (layer, binding, comp, region) in enumerate(zip(layers, p['bindings'], plan['components'], layout['regions'])):
        lid, kind = layer['id'], layer['kind']
        require(('cta_treatment' in layer) == (flex and kind == 'cta') and ('cta_treatment' in binding) == ('cta_treatment' in layer), 'ARTBOARD_CTA_TREATMENT_COVERAGE')
        require(binding.get('cta_treatment') == layer.get('cta_treatment'), 'ARTBOARD_CTA_TREATMENT_DRIFT')
        x,y,w,h = layer['box']
        require(binding['box'] == layer['box'] == region['box'] and binding['text_layout'] == layer['text_layout'], 'ARTBOARD_LAYER_CHANGED:'+lid)
        require(type(x) is type(y) is type(w) is type(h) is int and min(x,y)>=0 and min(w,h)>0 and x+w<=1080 and y+h<=1350, 'ARTBOARD_BOUNDS:'+lid)
        style = f'left:{x}px;top:{y}px;width:{w}px;height:{h}px;z-index:{i}'
        if kind in ('text','cta'):
            t = layer['text_layout']
            require(binding['font_weight']==layer['font_weight'] and binding['font_family']==identity['font_family'], 'ARTBOARD_FONT_BINDING:'+lid)
            colors = binding['colors']
            if kind == 'cta':
                if flex:
                    css_cta, color, cta_expected[lid] = cta_appearance(layer['cta_treatment'], layer['box'], t, colors, identity['colors'], allow_accent=accent_allowed(identity))
                    style += css_cta
                else:
                    require(colors == {'cta':identity['colors']['cta'], 'on_cta':identity['colors']['on_cta']}, 'ARTBOARD_CTA_BINDING')
                    style += ';background:'+colors['cta']+';border-radius:14px;padding:0 14px'
                    color = colors['on_cta']
            else:
                require(len(colors)==1, 'ARTBOARD_TEXT_COLOR_AMBIGUOUS:'+lid)
                color = next(iter(colors.values()))
            require(all(identity['colors'].get(k)==v for k,v in colors.items()), 'ARTBOARD_COLOR_DRIFT:'+lid)
            align = {'top':'flex-start','center':'center','bottom':'flex-end'}[t['vertical_align']]
            style += f';align-items:{align};font-family:BlueprintInter;font-weight:{layer["font_weight"]};font-size:{t["size_px"]}px;line-height:{t["line_height_px"]}px;letter-spacing:{t["tracking_px"]}px;text-align:{t["align"]};color:{color}'
            text = ' '.join(comp['copy'])
            require(bool(text), 'ARTBOARD_COPY_EMPTY:'+lid)
            child = '<div class="copy" style="white-space:'+('normal' if t['wrap'] else 'nowrap')+'">'+escape(text)+'</div>'
            expected.append({'id':lid,'copy':text,'box':layer['box'],'weight':layer['font_weight']})
        elif kind == 'logo':
            child = '<img alt="SALY" src="'+logo_url+'" style="object-fit:contain">'
        elif kind == 'generated':
            url, _ = read_asset('generated:'+lid, resources['generated'][lid], {'GENERATED_CANDIDATE','CANDIDATE_REFERENCE_NOT_SCENE'}, 'image/png')
            child = '<img alt="" src="'+url+'" style="object-fit:contain;object-position:center bottom">'
        else:
            raise ValueError('ARTBOARD_LAYER_UNSUPPORTED:'+str(kind))
        markup.append('<div class="layer" data-layer="'+escape(lid,quote=True)+'" style="'+style+'">'+child+'</div>')
    html = '<!doctype html><html lang="es"><meta charset="utf-8"><style>'+''.join(css)+'</style><body><main class="canvas">'+''.join(markup)+'</main></body></html>'
    # Actual browser readback of geometry, literals, font loading, and clipping.
    audit_js = '''() => [...document.querySelectorAll('[data-layer]')].map(e=>{
      const r=e.getBoundingClientRect(), c=e.querySelector('.copy'), im=e.querySelector('img');
      const cr=c&&c.getBoundingClientRect(); const s=getComputedStyle(e);
      return {id:e.dataset.layer,box:[r.x,r.y,r.width,r.height],copy:c?c.textContent:null,
        font_ready:!c||document.fonts.check(s.fontWeight+' '+s.fontSize+' BlueprintInter'),
        clipped:!!c&&(c.scrollWidth>c.clientWidth+1||cr.height>e.clientHeight+1||cr.top<r.top-1||cr.bottom>r.bottom+1),
        image_ready:!im||(im.complete&&im.naturalWidth>0)};
    })'''
    if flex:
        audit_js = audit_js.replace('return {id:', 'return {' + AUDIT_FIELDS_JS + 'id:', 1)
    png, audit = capture(html, (1080,1350), routes, audit_js)
    require([x['id'] for x in audit] == [x['id'] for x in layers], 'ARTBOARD_RENDER_LAYER_COVERAGE')
    require(all(a['box']==l['box'] and not a['clipped'] and a['font_ready'] and a['image_ready'] for a,l in zip(audit,layers)), 'ARTBOARD_RENDER_GEOMETRY_OR_CLIP:'+json.dumps(audit,ensure_ascii=False))
    byid = {x['id']:x for x in audit}
    require(all(byid[e['id']]['copy']==e['copy'] for e in expected), 'ARTBOARD_RENDER_COPY_DRIFT')
    if flex:
        require(len(cta_expected) == 1 and all(byid[lid].get('cta_style') == spec for lid,spec in cta_expected.items()), 'ARTBOARD_RENDER_CTA_STYLE_DRIFT')
    with Image.open(BytesIO(png)) as im:
        require(im.format=='PNG' and im.size==(1080,1350), 'ARTBOARD_RENDER_PNG')
    receipt = {'state':'CANDIDATE_RENDERED_TECHNICAL_ONLY','blueprint_sha256':p['blueprint_sha256'],
               'binding_sha256':bound['sha256'],'identity_source':identity,'resources':trace,
               'dimensions':[1080,1350],'layers':audit,'png_sha256':digest(png),
               'html_sha256':digest(html.encode()),'artistic_scene_complete':all(x['status']!='CANDIDATE_REFERENCE_NOT_SCENE' for x in trace.values()),
               'decisions_pending_blueprint_schema':['CTA radius 14px','asset contain alignment'],
               'semantic_qa':'NOT_RUN','effect_authority':False}
    if flex:
        receipt['cta_treatments'] = {l['id']:l['cta_treatment'] for l in layers if l['kind']=='cta'}
        receipt['decisions_pending_blueprint_schema'] = ['asset contain alignment']
    # The candidate is a visual preview, not a final delivery. Reuse the
    # original art director with the exact composition before final QA.
    refinement = None
    if flex and receipt['artistic_scene_complete']:
        from saly_creative_blueprint_handoff_v1 import request_art_refinement
        refinement = request_art_refinement(bound, png, receipt)
    output.mkdir()
    if refinement is not None:
        (output/'director_refinement_request.json').write_text(
            json.dumps(refinement, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    (output/'composition.png').write_bytes(png)
    (output/'composition.html').write_text(html,encoding='utf-8')
    (output/'receipt.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    require(digest((output/'composition.png').read_bytes())==receipt['png_sha256'],'ARTBOARD_READBACK')
    return receipt
