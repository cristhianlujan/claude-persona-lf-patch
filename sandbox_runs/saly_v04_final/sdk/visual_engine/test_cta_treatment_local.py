import hashlib
import unittest
from pathlib import Path
from playwright.sync_api import sync_playwright
from cta_treatment import appearance, contract, validate, AUDIT_FIELDS_JS

IDENTITY = {"cta": "#008200", "on_cta": "#FFFFFF"}
BOX = [10, 10, 310, 76]
TYPE = {"line_height_px": 34}


def spec(mode="FILLED", radius=14, pad=14, stroke=0):
    return dict(mode=mode, radius_px=radius, padding_x_px=pad, stroke_px=stroke)


class CTA(unittest.TestCase):
    def test_exact_source(self):
        raw = Path(__file__).with_name("cta_treatment.py").read_bytes()
        self.assertEqual(hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest(), "e8214eb95372c758e568f73b56205f3bac3e3922")

    def test_four_modes_chromium(self):
        with sync_playwright() as p:
            browser = p.chromium.launch(executable_path="/usr/bin/chromium", args=["--no-sandbox", "--disable-gpu"])
            try:
                page = browser.new_page(viewport={"width": 1080, "height": 1350})
                for s in [spec(), spec("STRIP",0,24), spec("OUTLINE",8,16,3), spec("EDITORIAL",0,0)]:
                    with self.subTest(mode=s["mode"]):
                        colors = {k: IDENTITY[k] for k in contract()["identity"][s["mode"]]}
                        css, fg, expected = appearance(s, BOX, TYPE, colors, IDENTITY)
                        page.set_content('<style>*{box-sizing:border-box}body{margin:0}</style><div id="cta" style="position:absolute;left:10px;top:10px;width:310px;height:76px;display:flex;align-items:center;overflow:hidden;font-size:28px;line-height:34px;color:'+fg+css+'"><div style="width:100%;text-align:center;white-space:nowrap">Conoce SALY</div></div>')
                        result = page.locator('#cta').evaluate('(e)=>{const s=getComputedStyle(e),r=e.getBoundingClientRect(),c=e.firstElementChild;return {'+AUDIT_FIELDS_JS+'box:[r.x,r.y,r.width,r.height],copy:e.textContent,clipped:c.scrollWidth>c.clientWidth};}')
                        self.assertEqual(result['cta_style'], expected)
                        self.assertEqual(result['box'], BOX)
                        self.assertEqual(result['copy'], 'Conoce SALY')
                        self.assertFalse(result['clipped'])
                        print(s['mode'], result['cta_style'])
            finally:
                browser.close()

    def test_invalid_mode(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_MODE'): validate(spec('custom'), BOX, TYPE, list(IDENTITY))

    def test_extra_css_field(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_FIELDS'): validate({**spec(),'css':'url(x)'}, BOX, TYPE, list(IDENTITY))

    def test_wrong_roles(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_IDENTITY'): validate(spec('EDITORIAL',0,0), BOX, TYPE, list(IDENTITY))

    def test_color_drift(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_COLOR_DRIFT'): appearance(spec(),BOX,TYPE,{'cta':'#00C853','on_cta':'#FFFFFF'},IDENTITY)

    def test_invalid_radius(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_GEOMETRY'): validate(spec(radius=100), BOX, TYPE, list(IDENTITY))

    def test_padding_eats_box(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_GEOMETRY'): validate(spec(pad=160), BOX, TYPE, list(IDENTITY))

    def test_stroke_eats_height(self):
        with self.assertRaisesRegex(ValueError, 'CTA_TREATMENT_GEOMETRY'): validate(spec('OUTLINE',0,0,24),BOX,TYPE,['cta'])

    def test_outline_without_stroke(self):
        with self.assertRaisesRegex(ValueError,'CTA_TREATMENT_STROKE'):validate(spec('OUTLINE',0,0),BOX,TYPE,['cta'])

    def test_strip_radius(self):
        with self.assertRaisesRegex(ValueError,'CTA_TREATMENT_RADIUS'):validate(spec('STRIP',3,0),BOX,TYPE,list(IDENTITY))

    def test_editorial_padding(self):
        with self.assertRaisesRegex(ValueError,'CTA_TREATMENT_PADDING'):validate(spec('EDITORIAL',0,8),BOX,TYPE,['cta'])

    def test_boolean_geometry(self):
        with self.assertRaisesRegex(ValueError,'CTA_TREATMENT_GEOMETRY'):validate(spec(radius=True),BOX,TYPE,list(IDENTITY))

if __name__ == '__main__': unittest.main(verbosity=2)
