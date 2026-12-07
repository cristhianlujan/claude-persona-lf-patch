"""SALY adapter; preserves SC16B receipt shape and OCR behavior."""
import json
from pathlib import Path
import sys
from visible_text_receipt_v1 import METHOD,digest,tokens,observation_items,raster_observation,observe_file

def build(spec,png,receipt,tsv11,tsv3):
    sha=digest(png)
    if receipt.get("sha256")!=sha:
        raise ValueError("SC16B_RASTER_BINDING_INVALID")
    regions=receipt.get("visible_text_regions")
    if not isinstance(regions,dict) or set(regions)!=set(spec["copy"]):
        raise ValueError("SC16B_REGION_GEOMETRY_REQUIRED")
    if not spec.get("state_code"):
        raise ValueError("SC16B_STATE_REQUIRED")
    ocr=raster_observation(png,sha,spec["width"],spec["height"],regions,tsv11,tsv3,"SALY")
    return dict(spec=dict(revision=spec["spec_sha256"],state=spec["state_code"]),
                sealed_copy=spec["copy"],
                image=dict(business="SALY",screen=spec["layout"],state=spec["state_code"],
                           sha256=sha,width=spec["width"],height=spec["height"]),ocr=ocr)

def main():
    spec_path,png_path,receipt_path=map(Path,sys.argv[1:4])
    spec=json.loads(spec_path.read_text()); receipt=json.loads(receipt_path.read_text())
    receipt["visible_text_check"]=build(spec,png_path.read_bytes(),receipt,*observe_file(png_path,receipt_path))
    receipt_path.write_text(json.dumps(receipt,ensure_ascii=False),encoding="utf-8")
    print("SC16B_FULL_RASTER_OBSERVED",len(receipt["visible_text_check"]["ocr"]["items"]))

if __name__=="__main__":
    main()
