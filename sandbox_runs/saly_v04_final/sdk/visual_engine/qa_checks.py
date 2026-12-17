"""Local strict QA for SALY v0.4.6 candidate."""
from __future__ import annotations
import hashlib, json
from io import BytesIO
from pathlib import Path
from PIL import Image, ImageChops
from playwright.sync_api import sync_playwright
from renderer import P, LOGO, PHOTO, IDENTITY, CHANNELS, OUTPUTS, HTML_OUT, RECEIPTS, AUDIT_JS, LOGO_URL, PHOTO_URL, PHOTO_HASH, CHROMIUM, setup_local_assets, ensure_assets, verify_private_candidate, manifest_html, audit_script, overflow_script, social_brief, social_brief_digest, PRIVATE_CANDIDATE_SCOPE, PRIVATE_CANDIDATE_POLICY


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()



def run_qa(*, resolution=None, channel=None, synthetic=False, private_candidate=None, creative_brief=None):
    if creative_brief is not None and (private_candidate is None or channel != "social"):
        raise ValueError("CREATIVE_BRIEF_PRIVATE_SOCIAL_ONLY")
    binding = None
    selected = None
    ui = None
    if private_candidate is not None:
        if resolution is not None or synthetic:
            raise ValueError('PRIVATE_CANDIDATE_MIXED_SCOPE_FORBIDDEN')
        binding, colors = verify_private_candidate(private_candidate)
        selected = binding.get("composition")
        ui = binding.get("operational_ui")
        lock = {'policy': PRIVATE_CANDIDATE_POLICY}
        expected_logo = binding['logo_sha256']
        expected_photo = binding['photo_sha256']
    elif synthetic:
        import os
        if os.environ.get("SALY_P5_SYNTHETIC_CI")!="1" or resolution is None or resolution["mode"]!="EXPLORE":
            raise ValueError("P5_SYNTHETIC_SCOPE_REQUIRED")
        lock={"policy":"SYNTHETIC_CI_NOT_OFFICIAL_ASSETS"}
        expected_logo=sha(LOGO)
        expected_photo=sha(PHOTO)
    else:
        ensure_assets()
        lock=json.loads(IDENTITY.read_text())
        expected_logo=lock['primary_png']['sha256']
        expected_photo=sha(PHOTO)
        assert expected_photo == PHOTO_HASH
        assert lock['policy'] == 'OFFICIAL_HASH_VERIFIED_ASSET'
        assert lock['dark_surface_area_max'] == 0.0
        assert sha(LOGO) == expected_logo

    allowed_bgs = {
        'rgb(255, 255, 255)',
        'rgb(246, 248, 250)',
        'rgb(232, 248, 237)',
        'rgb(253, 246, 226)',
        'rgb(245, 237, 255)',
    }
    if resolution is not None:
        from supabase_manifest_resolver import palette, composition, operational_ui
        colors=palette(resolution)
        selected=composition(resolution["manifest"])
        ui=operational_ui(resolution["manifest"])
    if resolution is not None or binding is not None:
        allowed_bgs={"rgb("+", ".join(str(int(colors[k][i:i+2],16)) for i in (1,3,5))+")" for k in ("white","tech","plus_bg","rewards_bg","benefits_bg")}
    rows = []
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=CHROMIUM, args=['--no-sandbox','--disable-gpu'])
        for name, (w, h) in CHANNELS.items():
            if channel is not None and channel!=name:
                continue
            page = browser.new_page(viewport={'width': w, 'height': h}, device_scale_factor=1)
            setup_local_assets(page)
            page.set_content(HTML_OUT[name].read_text(encoding='utf-8'), wait_until='load')
            page.evaluate('document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve()')
            page.locator('img').evaluate_all('(xs)=>Promise.all(xs.map(i=>i.decode ? i.decode().catch(()=>null) : Promise.resolve(null)))')
            audit = page.evaluate(audit_script(name, ui))
            hashes = []
            for item in audit['images']:
                src = item['src']
                asset_path = {LOGO_URL: LOGO, PHOTO_URL: PHOTO}.get(src)
                if asset_path is not None and item['loaded']:
                    hashes.append(sha(asset_path))
                else:
                    hashes.append('UNVERIFIED_IMAGE')
            expected_photo_count = 0 if name == 'mobile' else 1
            png = Image.open(OUTPUTS[name]).convert('RGB')
            replay = Image.open(BytesIO(page.screenshot())).convert('RGB')
            receipt = json.loads(RECEIPTS[name].read_text(encoding='utf-8'))
            diff = ImageChops.difference(png, replay)
            channels = diff.split()
            maximum = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
            changed_pixels = w * h - maximum.histogram()[0]
            max_delta = maximum.getextrema()[1]
            # Chromium can vary by one 8-bit level in antialiased image pixels.
            # Hash binding remains exact; raster replay tolerance is explicitly bounded.
            raster_ok = max_delta <= 1 and changed_pixels <= int(w * h * 0.0001)
            checks = {
                'dimensions': png.size == (w, h),
                ('synthetic_logo' if synthetic else 'official_logo'): hashes.count(expected_logo) == 1,
                'photo_asset': hashes.count(expected_photo) == expected_photo_count and len(hashes) == 1 + expected_photo_count,
                'photo_bottom': (len(audit['photos']) == expected_photo_count and all(x['loaded'] and x['bottom_gap'] <= 1 for x in audit['photos'])),
                'no_text_clipping': not audit['clipped_text'],
                'allowed_backgrounds': set(audit['backgrounds']) <= allowed_bgs,
                'zero_dark_surface': not audit['dark_surfaces'],
                'overflow_ok': receipt['overflow_ok'] is True,
                'png_readback': sha(OUTPUTS[name]) == receipt['png_sha256'] and sha(HTML_OUT[name]) == receipt['html_sha256'] and raster_ok,
                'resolution_bound': resolution is None or (receipt.get('resolution_binding') == {k:resolution[k] for k in ('standard_version_id','manifest_sha256','context_id','mode','channel')} and receipt.get('asset_scope')==('SYNTHETIC_CI' if synthetic else 'OFFICIAL_EXTERNAL')),
            }
            if binding is not None:
                checks['private_candidate_bound'] = (receipt.get('private_candidate_binding') == binding
                    and receipt.get('asset_scope') == PRIVATE_CANDIDATE_SCOPE
                    and receipt.get('policy') == PRIVATE_CANDIDATE_POLICY
                    and receipt.get('photo_official') is False and receipt.get('effect_authority') is False
                    and receipt.get('resolution_binding') is None
                    and verify_private_candidate(private_candidate)[0] == binding)
                checks['manifest_template_replay'] = HTML_OUT[name].read_text(encoding='utf-8') == manifest_html(name, colors, selected, ui, creative_brief=creative_brief)
                checks['live_overflow'] = page.evaluate(overflow_script(name, ui))
                checks['photo_bottom'] = checks['photo_bottom'] and all(abs(x['bottom_gap']) <= 1 for x in audit['photos'])
            if selected is not None:
                checks['composition_template_replay'] = HTML_OUT[name].read_text(encoding='utf-8') == manifest_html(name, colors, selected, ui, creative_brief=creative_brief)
                checks['composition_live_overflow'] = page.evaluate(overflow_script(name, ui))
                if name == 'mobile':
                    checks[('composition_mobile_operational' if ui is not None else 'composition_mobile_frozen')] = page.locator('.photo-stage').count() == 0
                else:
                    stage = page.locator('.photo-stage')
                    checks['composition_no_large_arc'] = stage.locator('svg.arc').count() == 0
                    style = stage.evaluate('(e) => {const s=getComputedStyle(e);return [s.borderRadius,s.borderTopWidth,s.backgroundColor]}')
                    rgb = lambda k: 'rgb('+', '.join(str(int(colors[k][i:i+2],16)) for i in (1,3,5))+')'
                    checks['composition_stage'] = (style[0]==('14px' if ui is not None else '20px') and float(style[1][:-2])>=1 and style[2]==rgb('tech')) if name=='web' else style == ['0px','0px',rgb('white')]
                    if name=='slide':
                        line = page.locator('.hero .h1').evaluate("e=>{const s=getComputedStyle(e,'::before');return [s.width,s.backgroundColor]}")
                        checks['composition_line'] = line == ['4px',rgb('brand')]
                    if name=='social':
                        checks['composition_text_contrast_roles'] = page.locator('.copyCol .highlight-coral').evaluate('e=>getComputedStyle(e).color')==rgb('cta') and page.locator('.badge.commission').evaluate('e=>getComputedStyle(e).color')==rgb('ink')
                    checks['photo_bottom'] = checks['photo_bottom'] and all(abs(x['bottom_gap']) <= 1 for x in audit['photos'])
            if creative_brief is not None:
                b = social_brief(creative_brief)
                expected = {' .top .badge': b['label'], '.kicker': b['kicker'], '.h1': b['headline']+' '+b['emphasis'], '.body': b['body'], '.badge.commission': b['badge'], '.cta': b['cta'], '.helper': b['helper']}
                checks['creative_brief_bound'] = receipt.get('creative_brief_sha256') == social_brief_digest(b)
                if 'direction' in b:
                    checks['creative_direction_applied'] = page.locator('#social-creative-direction').count() == 1 and page.locator('.h1').evaluate('e=>parseInt(getComputedStyle(e).fontSize)') == b['direction']['headline_px']
                checks['creative_copy_exact'] = all(page.locator(selector.strip()).count() == 1 and page.locator(selector.strip()).is_visible() and page.locator(selector.strip()).text_content() == text for selector, text in expected.items())
            rows.append({
                'channel': name,
                'png': OUTPUTS[name].name,
                'dimensions': [w, h],
                'checks': checks,
                'dark_surface_area': 0.0 if checks['zero_dark_surface'] and checks['allowed_backgrounds'] else None,
                'photo_bottom_gap_px': [x['bottom_gap'] for x in audit['photos']],
                'clipped_text': audit['clipped_text'],
                'raster_replay': {'changed_pixels': changed_pixels, 'max_channel_delta': max_delta, 'pixel_identical': changed_pixels == 0, 'limit_fraction': 0.0001, 'limit_channel_delta': 1},
                'png_sha256': sha(OUTPUTS[name]),
                'html_sha256': sha(HTML_OUT[name]),
                'status': 'PASS' if all(checks.values()) else 'FAIL'
            })
            page.close()
        browser.close()

    report = {
        'policy': lock['policy'],
        'dark_surface_area_max': 0.0,
        'logo_sha256': expected_logo,
        'photo_sha256': expected_photo,
        'channels': rows,
        'passed': sum(1 for x in rows if x['status'] == 'PASS'),
        'summary': {'pass': sum(1 for x in rows if x['status'] == 'PASS'), 'fail': sum(1 for x in rows if x['status'] != 'PASS')},
        'scope': 'Local candidate QA with DOM audit, bottom-anchor verification, clipping checks and hash-bound raster replay with explicitly bounded 8-bit antialias tolerance.'
    }
    if binding is not None:
        report.update(private_candidate_binding=binding, asset_scope=PRIVATE_CANDIDATE_SCOPE,
                      photo_official=False, effect_authority=False, db_resolution_attested=False)
    (P / 'qa_report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return report


OPERATIONAL_AUDIT_JS = r'''() => {
const rgba=s=>{let a=s.match(/rgba?\(([^)]+)\)/);return a?a[1].split(',').map(Number):null};
const L=c=>c.slice(0,3).map(n=>n/255).map(n=>n<=.04045?n/12.92:((n+.055)/1.055)**2.4).reduce((a,n,i)=>a+n*[.2126,.7152,.0722][i],0);
const bg=e=>{for(let p=e;p;p=p.parentElement){let a=rgba(getComputedStyle(p).backgroundColor);if(a&&(a.length==3||a[3]==1))return a;}return [255,255,255]};
let text=[],clipped=[],weights=[],radius=[],links=[];
for(let e of document.querySelectorAll('body *')){if(e.closest('svg,script,style')||!e.getClientRects().length||getComputedStyle(e).visibility=='hidden')continue;let s=getComputedStyle(e);for(let n of e.childNodes){if(n.nodeType!=3||!n.textContent.trim())continue;let a=rgba(s.color);if(!a)continue;let b=bg(e),c=(Math.max(L(a),L(b))+.05)/(Math.min(L(a),L(b))+.05),w=+s.fontWeight,z=parseFloat(s.fontSize);let label=n.textContent.trim().slice(0,90),threshold=z>=24||(z>=18.6667&&w>=700)?3:4.5;text.push({label,ratio:c,threshold,pass:c>=threshold});weights.push(w);let range=document.createRange();range.selectNodeContents(n);for(let rect of range.getClientRects()){if(rect.left< -1||rect.right>innerWidth+1)clipped.push({label,reason:'viewport-x',rect:[rect.left,rect.right]});for(let p=e;p;p=p.parentElement){let st=getComputedStyle(p),pr=p.getBoundingClientRect();if(['hidden','clip'].includes(st.overflowX)&&(rect.left<pr.left-1||rect.right>pr.right+1))clipped.push({label,reason:'ancestor-x'});if(['hidden','clip'].includes(st.overflowY)&&(rect.top<pr.top-1||rect.bottom>pr.bottom+1))clipped.push({label,reason:'ancestor-y'})}}}}
for(let e of document.querySelectorAll('[data-bg-surface],.cta,.badge,.navItem,.demo-panel')){if(e.getClientRects().length){let s=getComputedStyle(e);radius.push({class:e.className,radius:s.borderRadius})}}
for(let e of document.querySelectorAll('a,button'))if(e.getClientRects().length){let b=e.getBoundingClientRect();links.push({name:e.getAttribute('aria-label')||e.textContent.trim(),href:e.getAttribute('href'),w:b.width,h:b.height,tag:e.tagName})}
return {width:innerWidth,height:innerHeight,scroll_width:document.documentElement.scrollWidth,scroll_height:document.documentElement.scrollHeight,device_pixel_ratio:devicePixelRatio,text_count:text.length,contrast_failures:text.filter(x=>!x.pass),weights:[...new Set(weights)].sort((a,b)=>a-b),radius_values:[...new Set(radius.map(x=>x.radius))],radius_failures:radius.filter(x=>!['0px','8px','12px','14px','9999px'].includes(x.radius)),clipped,links,semantic_nav:document.querySelectorAll('nav a,nav button').length};}'''


def run_operational_browser_checks(name, manifest, *, screenshot_dir=None):
    """Supplemental candidate checks. Never equate reflow with actual browser zoom."""
    from supabase_manifest_resolver import operational_ui, palette, composition
    ui = operational_ui(manifest)
    if ui is None:
        raise ValueError('SALY_UI_CONTRACT_REQUIRED')
    html = HTML_OUT[name].read_text(encoding='utf-8')
    if html != manifest_html(name,palette({'manifest':manifest}),composition(manifest),ui):
        raise ValueError('SALY_UI_TEMPLATE_MISMATCH')
    w,h=CHANNELS[name]
    sizes = ([(w,h),(ui['min_width_css_px'],h),(360,h),(768,h)] if name=='mobile' else
             [(w,h),(ui['min_width_css_px'],h),(720,h),(1024,h)] if name=='web' else [(w,h)])
    def load(page):
        setup_local_assets(page)
        page.set_content(html,wait_until='load')
        page.evaluate('document.fonts.ready')
        page.locator('img').evaluate_all('(xs)=>Promise.all(xs.map(x=>x.decode()))')
    rows=[];keys=[]
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=CHROMIUM,args=['--no-sandbox','--disable-gpu'])
        for width,height in sizes:
            page=browser.new_page(viewport={'width':width,'height':height},device_scale_factor=1)
            load(page)
            a=page.evaluate(OPERATIONAL_AUDIT_JS)
            a.update(channel=name,case='native' if (width,height)==(w,h) else 'reflow')
            a['targets_pass']=all(x['w']>=ui['min_target_px']-.1 and x['h']>=ui['min_target_px']-.1 for x in a['links'])
            a['pass']=a['scroll_width']<=width and not a['clipped'] and not a['contrast_failures'] and not a['radius_failures'] and set(a['weights'])<={400,500,600,700} and (name not in ('slide','social') or a['scroll_height']<=height)
            if name in ('mobile','web'):
                a['pass']=a['pass'] and a['targets_pass']
            if name=='mobile':a['pass']=a['pass'] and a['semantic_nav']==4
            if screenshot_dir is not None and width==ui['min_width_css_px']:
                page.screenshot(path=str(Path(screenshot_dir)/(name+'_320_full.png')),full_page=True)
            rows.append(a);page.close()
        if name in ('mobile','web'):
            page=browser.new_page(viewport={'width':ui['min_width_css_px'],'height':h})
            load(page);count=page.locator('a:visible').count();tabs=[]
            for _ in range(count):
                page.keyboard.press('Tab')
                tabs.append(page.evaluate("""()=>{const e=document.activeElement,s=getComputedStyle(e);return {tag:e.tagName,name:e.getAttribute('aria-label')||e.textContent.trim(),href:e.getAttribute('href'),inNav:!!e.closest('nav'),focus:s.outlineStyle!='none'&&parseFloat(s.outlineWidth)>=3}}"""))
            page.close()
            for i,tab in enumerate(tabs):
                page=browser.new_page(viewport={'width':ui['min_width_css_px'],'height':h});load(page)
                for _ in range(i+1):page.keyboard.press('Tab')
                page.keyboard.press('Enter');target=tab['href'];page.wait_for_timeout(80)
                actual=page.evaluate("""()=>({hash:location.hash,active:document.activeElement.id,target:document.querySelector(':target')?.id||null,visible:!!document.querySelector(':target')?.getClientRects().length,current:document.querySelector('nav [aria-current=location]')?.getAttribute('href')||null})""")
                ok=tab['tag']=='A' and tab['focus'] and target is not None and actual['hash']==target and actual['target']==target[1:] and actual['visible'] and actual['active']==target[1:] and (not tab['inNav'] or actual['current']==target)
                keys.append({'channel':name,'tab':i+1,'link':tab,'result':actual,'pass':ok});page.close()
            if len(keys)!=(7 if name=='mobile' else 1):
                raise ValueError('SALY_UI_KEYBOARD_CONTROL_DRIFT')
        browser.close()
    return {'channel':name,'viewport_checks':rows,'keyboard_checks':keys,'passed':all(x['pass'] for x in rows+keys),'browser_zoom_attested':False,'scope':'LOCAL_DEMO_ONLY'}


if __name__ == '__main__':
    raise SystemExit(0 if run_qa()['passed'] == 4 else 2)
