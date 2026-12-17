import io
import unittest
from PIL import Image,ImageDraw,ImageFont
from saly_visible_text_receipt_v1 import build,digest,tokens,observation_items
import subprocess,tempfile
from pathlib import Path

class VisibleText(unittest.TestCase):
    def test_real_tesseract_full_raster_keeps_extra(self):
        im=Image.new("RGB",(800,400),"white")
        draw=ImageDraw.Draw(im)
        font=ImageFont.truetype("DejaVuSans.ttf",38)
        draw.text((25,40),"Confirmacion",fill="black",font=font)
        draw.text((25,230),"EXTRA",fill="black",font=font)
        buf=io.BytesIO(); im.save(buf,format="PNG"); png=buf.getvalue()
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/"image.png"; path.write_bytes(png)
            observations=[subprocess.check_output(["tesseract",str(path),"stdout","-l","spa+eng","--psm",str(p),"tsv"]) for p in (11,3)]
        spec=dict(copy={"title":"Confirmación"},width=800,height=400,layout="SCREEN",state_code="DEFAULT",spec_sha256="a"*64)
        receipt=dict(sha256=digest(png),visible_text_regions={"title":[0,0,500,150]})
        packet=build(spec,png,receipt,*observations)
        self.assertEqual(packet["ocr"]["scanned_bounds"],[0,0,800,400])
        self.assertEqual(packet["ocr"]["coverage"],"FULL")
        items=packet["ocr"]["items"]
        self.assertTrue(any(x["region"]=="title" and x["raw"]=="Confirmacion" for x in items))
        self.assertTrue(any(x["region"].startswith("EXTRA") and x["raw"]=="EXTRA" for x in items))
        with self.assertRaisesRegex(ValueError,"SC16B_RASTER_BINDING_INVALID"):
            build(spec,png,dict(receipt,sha256="b"*64),*observations)
        with self.assertRaisesRegex(ValueError,"SC16B_REGION_GEOMETRY_REQUIRED"):
            build(spec,png,dict(receipt,visible_text_regions={}),*observations)
if __name__=="__main__": unittest.main()
