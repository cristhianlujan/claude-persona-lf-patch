"""Local strict QA for SALY v0.4.6 candidate."""
from __future__ import annotations
import hashlib, json
from io import BytesIO
from pathlib import Path
from PIL import Image, ImageChops
from playwright.sync_api import sync_playwright
from renderer import P, LOGO, PHOTO, IDENTITY, CHANNELS, OUTPUTS, HTML_OUT, RECEIPTS, AUDIT_JS, LOGO_URL, PHOTO_URL, PHOTO_HASH, CHROMIUM, setup_local_assets, ensure_assets, verify_private_candidate, manifest_html, PRIVATE_CANDIDATE_SCOPE, PRIVATE_CANDIDATE_POLICY


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()



def run_qa(*, resolution=None, channel=None, synthetic=False, private_candidate=None):
    binding = None
    selected = None
    if private_candidate is not None:
        if resolution is not None or synthetic:
            raise ValueError('PRIVATE_CANDIDATE_MIXED_SCOPE_FORBIDDEN')
        binding, colors = verify_private_candidate(private_candidate)
        selected = binding.get("composition")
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
        from supabase_manifest_resolver import palette, composition
        colors=palette(resolution)
        selected=composition(resolution["manifest"])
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
            audit = page.evaluate(AUDIT_JS)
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
                checks['manifest_template_replay'] = HTML_OUT[name].read_text(encoding='utf-8') == manifest_html(name, colors, selected)
                checks['live_overflow'] = page.evaluate('document.documentElement.scrollHeight <= window.innerHeight && document.documentElement.scrollWidth <= window.innerWidth')
                checks['photo_bottom'] = checks['photo_bottom'] and all(abs(x['bottom_gap']) <= 1 for x in audit['photos'])
            if selected is not None:
                checks['composition_template_replay'] = HTML_OUT[name].read_text(encoding='utf-8') == manifest_html(name, colors, selected)
                checks['composition_live_overflow'] = page.evaluate('document.documentElement.scrollHeight <= window.innerHeight && document.documentElement.scrollWidth <= window.innerWidth')
                if name == 'mobile':
                    checks['composition_mobile_frozen'] = page.locator('.photo-stage').count() == 0
                else:
                    stage = page.locator('.photo-stage')
                    checks['composition_no_large_arc'] = stage.locator('svg.arc').count() == 0
                    style = stage.evaluate('(e) => {const s=getComputedStyle(e);return [s.borderRadius,s.borderTopWidth,s.backgroundColor]}')
                    rgb = lambda k: 'rgb('+', '.join(str(int(colors[k][i:i+2],16)) for i in (1,3,5))+')'
                    checks['composition_stage'] = (style[0]=='20px' and float(style[1][:-2])>=1 and style[2]==rgb('tech')) if name=='web' else style == ['0px','0px',rgb('white')]
                    if name=='slide':
                        line = page.locator('.hero .h1').evaluate("e=>{const s=getComputedStyle(e,'::before');return [s.width,s.backgroundColor]}")
                        checks['composition_line'] = line == ['4px',rgb('brand')]
                    if name=='social':
                        checks['composition_text_contrast_roles'] = page.locator('.copyCol .highlight-coral').evaluate('e=>getComputedStyle(e).color')==rgb('cta') and page.locator('.badge.commission').evaluate('e=>getComputedStyle(e).color')==rgb('ink')
                    checks['photo_bottom'] = checks['photo_bottom'] and all(abs(x['bottom_gap']) <= 1 for x in audit['photos'])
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


if __name__ == '__main__':
    raise SystemExit(0 if run_qa()['passed'] == 4 else 2)
