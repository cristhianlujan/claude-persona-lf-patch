"""LF adapter for decision 114 / artifact 52 only. No stdout data or artifact uploads."""
import base64
import json
from pathlib import Path
import sys
from visible_text_receipt_v1 import digest,raster_observation,observe_file

# Fixed raster regions for the approved 1586x992 desktop layout, not text-derived matching.
# Labels and input placeholders are separate; modal, errors and removed trust row are excluded.
REGIONS={
    "brand":[110,25,170,70],"help":[1430,25,145,65],"step":[820,145,210,40],
    "heading":[820,245,550,52],"subtitle":[820,300,560,45],
    "name_label":[820,360,540,34],"name_placeholder":[840,400,505,48],
    "email_label":[820,485,540,35],"email_placeholder":[840,525,505,48],
    "terms":[855,616,505,45],"marketing":[855,700,505,45],
    "cta":[820,775,545,62],"copyright":[40,920,340,43],
    "privacy":[1170,920,185,43],"footer_terms":[1360,920,220,43]
}
def build(ctx,png,tsv11,tsv3):
    spec=ctx["spec"]; image=ctx["image"]
    if (ctx["artifact_id"],spec["screen"],spec["screen_version"],spec["state"],image["width"],image["height"])!=(52,"ONB_004","v0.4","A_NORMAL",1586,992):
        raise ValueError("SC16B_LF_SCOPE_INVALID")
    if set(REGIONS)!={x["region"] for x in spec["items"]}:
        raise ValueError("SC16B_LF_SPEC_REGIONS_INVALID")
    ocr=raster_observation(png,image["sha256"],image["width"],image["height"],REGIONS,tsv11,tsv3,"LF")
    return {"spec":spec,"image":image,"ocr":ocr}

def main():
    try:
        source,png_path,output=map(Path,sys.argv[1:4])
        payload=json.loads(source.read_text())
        ctx=payload["context"]; png=base64.b64decode(payload["png_base64"],validate=True)
        if digest(png)!=ctx["image"]["sha256"]:
            raise ValueError("SC16B_RASTER_BINDING_INVALID")
        png_path.write_bytes(png)
        packet=build(ctx,png,*observe_file(png_path))
        output.write_text(json.dumps({"action":"LF_RECORD_VISIBLE_TEXT","artifact_id":52,"packet":packet},ensure_ascii=False),encoding="utf-8")
        print("SC16B_LF_FULL_RASTER_OBSERVED",len(packet["ocr"]["items"]))
    except Exception:
        # Never print exception details that may contain source/OCR text or request bytes.
        print("SC16B_LF_OCR_BUILD_FAILED",file=sys.stderr)
        raise SystemExit(1)

if __name__=="__main__":
    main()
