"""Technical renderer test; synthetic plan/review, no native judgment."""
import copy
import hashlib
import os
import sys
from pathlib import Path
import tempfile
import unittest
from PIL import Image
from playwright.sync_api import sync_playwright
from blueprint_render import canonical, digest, materialize
from cta_treatment import contract
sys.path.insert(0,str(Path(__file__).resolve().parents[4]/'scripts'))
from test_saly_creative_blueprint_handoff_v1 import BlueprintTest

LOGO = Path(os.environ.get('SALY_TEST_LOGO', '/mnt/data/01_SALY_PRINCIPAL_TRANSPARENTE.png'))
FONT = Path(os.environ.get('SALY_TEST_INTER_BOLD', '/usr/share/fonts/opentype/inter/Inter-Bold.otf'))
LOGO_SHA = '5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
IDENTITY = {'colors':{'cta':'#008200','on_cta':'#FFFFFF'},'font_family':'Inter','logo_sha256':LOGO_SHA,'effect_authority':False}


def seal(p): return {'payload':p,'sha256':digest(canonical(p))}


def resource(path,status): return {'path':str(path),'sha256':digest(path.read_bytes()),'status':status}


def capture(html,size,routes,audit_js):
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=os.environ.get('SALY_CHROMIUM_PATH','/usr/bin/chromium'),args=['--no-sandbox','--disable-gpu'])
        try:
            page=browser.new_page(viewport={'width':size[0],'height':size[1]},device_scale_factor=1)
            def local(route):
                value=routes.get(route.request.url)
                if value is None: route.abort()
                else: route.fulfill(content_type=value[0],body=value[1],headers={'access-control-allow-origin':'*'})
            page.route('**/*',local)
            page.set_content(html,wait_until='load')
            page.evaluate('document.fonts.ready')
            page.locator('img').evaluate_all('(imgs)=>Promise.all(imgs.map(i=>i.decode()))')
            return page.screenshot(animations='disabled'),page.evaluate(audit_js)
        finally: browser.close()


def fixture(mode=None):
    if mode is not None:
        case=BlueprintTest()
        case.setUp()
        return case.reviewed_flexible_fixture(mode)
    typography={'size_px':32,'line_height_px':40,'tracking_px':0,'align':'center','vertical_align':'center','wrap':False}
    logo={'id':'logo','kind':'logo','box':[0,26,288,108],'font_weight':None,'text_layout':None}
    cta={'id':'action','kind':'cta','box':[72,825,322,80],'font_weight':700,'text_layout':typography}
    roles=['cta','on_cta'] if mode in (None,'FILLED','STRIP') else ['cta']
    if mode is not None:
        cta['cta_treatment']={'mode':mode,'radius_px':14 if mode=='FILLED' else 8 if mode=='OUTLINE' else 0,'padding_x_px':0 if mode=='EDITORIAL' else 14,'stroke_px':3 if mode=='OUTLINE' else 0}
    layers=[logo,cta]
    layout={'canvas':[1080,1350],'regions':[{'name':l['id'],'box':l['box']} for l in layers]}
    bp={'schema_version':'CREATIVE_VISUAL_BLUEPRINT_V1','mode':'PLAN_ONLY','composition_layout':layout,'layer_specs':layers,'design_lock':{'LOCK':{'composition_layout':copy.deepcopy(layout),'layer_specs':copy.deepcopy(layers)}}}
    bindings=[{'layer':l['id'],'box':copy.deepcopy(l['box']),'text_layout':copy.deepcopy(l['text_layout']),'font_weight':l['font_weight'],'font_family':'Inter' if l['font_weight'] else None,'colors':{k:IDENTITY['colors'][k] for k in roles} if l['kind']=='cta' else {}} for l in layers]
    if mode is not None: bindings[-1]['cta_treatment']=copy.deepcopy(cta['cta_treatment'])
    blueprint_sha=digest(canonical(bp))
    p={'state':'IDENTITY_BOUND_RESOURCES_PENDING','effect_authority':False,'production_ready':False,'identity_source':copy.deepcopy(IDENTITY),'plan':{'blueprint':bp,'components':[{'name':'logo','copy':[]},{'name':'action','copy':['Conoce SALY']}]},'bindings':bindings,'backdrop_color':'#FFFFFF','blueprint_sha256':blueprint_sha}
    if mode is not None:
        p['effective_request']={'payload':{'cta_treatment_contract':contract()}}
        # Minimal synthetic receipt for renderer path only; not an authentic judge response.
        p['preventive_review_cycle']=seal({'state':'BLUEPRINT_REVIEW_PASS','blueprint_sha256':blueprint_sha,'review_request':{'payload':{'cta_treatment_contract':contract()}}})
    return seal(p)


class Render(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.dir=Path(self.tmp.name)
        self.resources={'logo':resource(LOGO,'APPROVED_EXISTING'),'fonts':{'700':resource(FONT,'LOCAL_CANDIDATE_FONT')},'generated':{}}
        scene=self.dir/'fixture_scene.png'
        Image.new('RGB',(660,600),'#F6F8FA').save(scene)
        semi=Path(os.environ.get('SALY_TEST_INTER_SEMIBOLD','/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'))
        self.full_resources={**self.resources,'fonts':{**self.resources['fonts'],'600':resource(semi,'LOCAL_CANDIDATE_FONT')},'generated':{'scene':resource(scene,'CANDIDATE_REFERENCE_NOT_SCENE')}}
        self.assertEqual(self.resources['logo']['sha256'],LOGO_SHA)

    def test_exact_renderer(self):
        raw=Path(__file__).with_name('blueprint_render.py').read_bytes()
        pin=os.environ.get('SALY_EXPECTED_RENDERER_BLOB')
        self.assertIn(b'verify_reviewed_render_binding(bound)',raw)
        if pin: self.assertEqual(hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),pin)

    def test_all_four_real_renders(self):
        for mode in ('FILLED','STRIP','OUTLINE','EDITORIAL'):
            with self.subTest(mode=mode):
                out=self.dir/mode
                rec=materialize(fixture(mode),self.full_resources,out,capture)
                self.assertEqual(rec['cta_treatments']['action']['mode'],mode)
                self.assertEqual(rec['layers'][-1]['copy'],'Conoce SALY')
                self.assertFalse(rec['layers'][-1]['clipped'])
                self.assertEqual(rec['semantic_qa'],'NOT_RUN')
                self.assertFalse(rec['effect_authority'])
                with Image.open(out/'composition.png') as im: self.assertEqual(im.size,(1080,1350))
                print(mode,rec['png_sha256'],rec['layers'][-1]['cta_style'])

    def test_legacy(self):
        rec=materialize(fixture(),self.resources,self.dir/'legacy',capture)
        self.assertNotIn('cta_treatments',rec)
        self.assertIn('CTA radius 14px',rec['decisions_pending_blueprint_schema'])
        self.assertEqual(rec['layers'][-1]['copy'],'Conoce SALY')
        print('LEGACY',rec['png_sha256'])

    def test_binding_drift(self):
        p=fixture('OUTLINE')['payload'];p['bindings'][-1]['cta_treatment']['radius_px']=6
        with self.assertRaisesRegex(ValueError,'ARTBOARD_REVIEWED_BINDING_DRIFT'):materialize(seal(p),self.full_resources,self.dir/'drift',capture)

    def test_no_review(self):
        p=fixture('EDITORIAL')['payload'];del p['preventive_review_cycle']
        with self.assertRaisesRegex(ValueError,'ARTBOARD_CTA_REVIEW_REQUIRED'):materialize(seal(p),self.full_resources,self.dir/'missing',capture)

    def test_readback_style_drift(self):
        def wrong(html,size,routes,js):
            png,audit=capture(html,size,routes,js);audit[-1]['cta_style']['radius']='999px';return png,audit
        with self.assertRaisesRegex(ValueError,'ARTBOARD_RENDER_CTA_STYLE_DRIFT'):materialize(fixture('STRIP'),self.full_resources,self.dir/'wrong',wrong)

if __name__=='__main__':unittest.main(verbosity=2)
