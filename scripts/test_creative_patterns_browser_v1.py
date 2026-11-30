"""Optional Chromium smoke test with synthetic identities and no production IO.
Run from scripts/: python test_creative_patterns_browser_v1.py
Requires playwright, pillow and Chromium at CHROMIUM_PATH (default /usr/bin/chromium).
Does not certify the complete renderer/design_qa_v1 nor reference image fidelity.
"""
from playwright.sync_api import sync_playwright
from test_creative_patterns_generic_v1 import GenericPatterns
import creative_patterns_v1 as p
from PIL import Image, ImageDraw
import base64
import io
import os

def main():
    im=Image.new('RGBA',(100,30),'white')
    ImageDraw.Draw(im).rectangle((4,4,24,24),fill='#008200')
    buf=io.BytesIO()
    im.save(buf,format='PNG')
    logo=base64.b64encode(buf.getvalue()).decode()
    colors=dict(bg='#F4F7FA',surface='#FFFFFF',ink='#10243A',muted='#42556A',line='#D0D9DF',tint='#E8F5EC',accent='#008200',band='#10243A',band_ink='#FFFFFF',reward_icon='#B47812',reward_bg='#FFF4DB',benefits_icon='#603CC4',benefits_bg='#F4EFFA',nav_inactive='#42556A',danger='#A01B22',warn='#975A00',warn_bg='#FFF4DB')
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=os.environ.get('CHROMIUM_PATH','/usr/bin/chromium'),args=['--no-sandbox'])
        count=0
        for business in ['LF','SALY-001','CUSTOM']:
            spec=GenericPatterns().generic_spec()
            spec['business']=business
            roles=p.THEME_ROLES.get(business,p.THEME_ROLES['SALY'])
            if business=='CUSTOM':
                roles={k:'custom.'+k for k in colors}
                spec['theme_roles']=roles
                spec['theme_shape']=p.THEME_SHAPE['SALY']
            spec['tokens']={v:colors[k] for k,v in roles.items()}
            spec['schema_version']='SALY_RENDER_SPEC_V3'
            spec['visual']={'components':spec.pop('components')}
            if business=='CUSTOM':
                for k in ('theme_roles','theme_shape'):
                    spec['visual'][k]=spec.pop(k)
            for variant in p.HOME_STYLES:
                html,literals=p.build(spec,logo,variant)
                page=browser.new_page(viewport={'width':390,'height':844})
                page.set_content(html)
                page.evaluate(p.FIT_JS)
                bad=page.eval_on_selector_all('[data-literal]', '''els=>els.filter(e=>{const r=e.getBoundingClientRect();if(r.width<1||r.height<1||r.top<0||r.left<0||r.bottom>innerHeight+.5||r.right>innerWidth+.5)return true;const pts=[[.5,.5],[.1,.5],[.9,.5]].map(([a,b])=>document.elementFromPoint(r.left+r.width*a,r.top+r.height*b));return pts.some(h=>!h||!e.contains(h));}).map(e=>e.dataset.literal)''')
                found=page.eval_on_selector_all('[data-literal]','els=>els.map(e=>e.dataset.literal)')
                assert set(literals)<=set(found)
                assert not bad,(business,variant,bad)
                assert page.eval_on_selector('#logo','e=>e.complete && e.naturalWidth>0')
                assert page.locator('#cta').count()==1
                assert page.eval_on_selector('#cta','e=>getComputedStyle(e).backgroundColor')=='rgb(0, 130, 0)'
                png=page.screenshot()
                assert Image.open(io.BytesIO(png)).size==(390,844)
                print('PASS',business,variant,len(literals),'literals visible')
                count+=1
                page.close()
        browser.close()
        assert count==9
        print('BROWSER_SMOKE_PASS',count)

if __name__ == '__main__':
    main()
