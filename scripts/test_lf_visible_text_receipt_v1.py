import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from PIL import Image,ImageDraw,ImageFont
from lf_visible_text_receipt_v1 import REGIONS,build
from visible_text_receipt_v1 import digest,observe_file

def fixture_png(path):
    image=Image.new("RGB",(1586,992),"white")
    draw=ImageDraw.Draw(image); font=ImageFont.truetype("DejaVuSans.ttf",22)
    for region in ("heading","cta","name_label"):
        x,y,w,h=REGIONS[region]
        draw.text((x+8,y+5),"Synthetic "+region,fill="black",font=font)
    draw.text((300,500),"Unexpected synthetic",fill="black",font=font)
    image.save(path)

class PrivateOCR(unittest.TestCase):
    def test_synthetic_lf_full_raster(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/"synthetic.png"; fixture_png(path); png=path.read_bytes()
            ctx={"artifact_id":52,"spec":{"screen":"ONB_004","screen_version":"v0.4","state":"A_NORMAL","items":[{"region":r} for r in REGIONS]},"image":{"sha256":digest(png),"width":1586,"height":992}}
            raw=observe_file(path)
            packet=build(ctx,png,*raw)
            self.assertEqual(packet["ocr"]["coverage"],"FULL")
            self.assertTrue(any(x["region"]=="heading" for x in packet["ocr"]["items"]))
            self.assertTrue(any(x["region"].startswith("EXTRA") for x in packet["ocr"]["items"]))
            self.assertTrue(all(x["ref"].startswith("ocr://lf/") for x in packet["ocr"]["items"]))
            ctx["image"]["sha256"]="a"*64
            with self.assertRaisesRegex(ValueError,"SC16B_RASTER_BINDING_INVALID"):
                build(ctx,png,*raw)
if __name__=="__main__":
    unittest.main()
