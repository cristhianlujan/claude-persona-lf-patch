"""Extend the existing SALY Tesseract producer: two whole-image TSV observations.
No expected text is passed to OCR. Region alignment uses raster geometry only.
Coverage FULL means both uncropped raster passes completed; not perfect recognition.
Every primary token is retained, and unmatched secondary tokens remain uncertain.
"""
import csv
import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
from collections import defaultdict
from PIL import Image

METHOD = "TESSERACT_FULL_RASTER_PSM11_AND_PSM3_V1"

def digest(data):
    return hashlib.sha256(data).hexdigest()

def tokens(tsv, width, height):
    out = []
    for row in csv.DictReader(io.StringIO(tsv.decode("utf-8")), delimiter="\t"):
        if row["level"] != "5" or not row["text"].strip():
            continue
        box = tuple(int(row[k]) for k in ("left", "top", "width", "height"))
        x,y,w,h = box
        if min(x,y)<0 or min(w,h)<=0 or x+w>width or y+h>height:
            raise ValueError("SC16B_OCR_BBOX_INVALID")
        out.append(dict(raw=row["text"].strip(),bbox=box,conf=float(row["conf"]),
                        line=tuple(row[k] for k in ("page_num","block_num","par_num","line_num"))))
    return out

def intersect(a,b):
    x,y,w,h=a; X,Y,W,H=b
    return max(0,min(x+w,X+W)-max(x,X))*max(0,min(y+h,Y+H)-max(y,Y))

def region_for(token, regions):
    x,y,w,h=token["bbox"]
    scores=sorted(((intersect(token["bbox"],box)/(w*h),key) for key,box in regions.items()),reverse=True)
    if not scores or scores[0][0]<0.5:
        return None, False
    return scores[0][1], len(scores)>1 and scores[1][0]>=0.5

def observation_items(primary,secondary,regions,sha):
    groups=defaultdict(list)
    for t in primary:
        region,ambiguous=region_for(t,regions)
        # Keep an independent line identity for text outside all expected regions.
        key=region if region is not None else "EXTRA_P11_"+"_".join(t["line"])
        groups[key].append((t,ambiguous))
    for t in secondary:
        x,y,w,h=t["bbox"]
        # A secondary-only region is not silently discarded. Conflicting reading at
        # substantially the same coordinates is also uncertain.
        overlap=[p for p in primary if intersect(p["bbox"],t["bbox"])/(w*h)>=0.5]
        if any(p["raw"]==t["raw"] for p in overlap):
            continue
        region,_=region_for(t,regions)
        key="SECONDARY_UNCERTAIN_"+(region or "EXTRA") + "_"+"_".join(t["line"])
        groups[key].append((t,True))
    out=[]
    for num,(region,group) in enumerate(sorted(groups.items()),1):
        ordered=sorted(group,key=lambda pair:(pair[0]["line"],pair[0]["bbox"][0]))
        words=[t for t,_ in ordered]
        x=min(t["bbox"][0] for t in words); y=min(t["bbox"][1] for t in words)
        right=max(t["bbox"][0]+t["bbox"][2] for t in words)
        bottom=max(t["bbox"][1]+t["bbox"][3] for t in words)
        raw=" ".join(t["raw"] for t in words)
        ident=f"obs-{num:04d}"
        out.append(dict(id=ident,region=region,raw=raw,bbox=[x,y,right-x,bottom-y],
                        certainty="UNCERTAIN" if any(a or t["conf"]<80 for t,a in ordered) else "CONFIRMED",
                        ref=f"ocr://saly/tesseract/{sha}/{ident}"))
    return out

def build(spec,png,receipt,tsv11,tsv3):
    sha=digest(png)
    with Image.open(io.BytesIO(png)) as img:
        width,height=img.size
    if receipt.get("sha256")!=sha or (width,height)!=(spec["width"],spec["height"]):
        raise ValueError("SC16B_RASTER_BINDING_INVALID")
    regions=receipt.get("visible_text_regions")
    if not isinstance(regions,dict) or set(regions)!=set(spec["copy"]):
        raise ValueError("SC16B_REGION_GEOMETRY_REQUIRED")
    for bbox in regions.values():
        if not isinstance(bbox,list) or len(bbox)!=4 or not all(type(n) is int for n in bbox):
            raise ValueError("SC16B_REGION_GEOMETRY_INVALID")
        x,y,w,h=bbox
        if min(x,y)<0 or min(w,h)<=0 or x+w>width or y+h>height:
            raise ValueError("SC16B_REGION_GEOMETRY_INVALID")
    if not spec.get("state_code"):
        raise ValueError("SC16B_STATE_REQUIRED")
    a,b=digest(tsv11),digest(tsv3)
    source="ocr://saly/tesseract/"+sha+"/"+a
    items=observation_items(tokens(tsv11,width,height),tokens(tsv3,width,height),regions,sha)
    return dict(spec=dict(revision=spec["spec_sha256"],state=spec["state_code"]),
                sealed_copy=spec["copy"],
                image=dict(business="SALY",screen=spec["layout"],state=spec["state_code"],
                           sha256=sha,width=width,height=height),
                ocr=dict(business="SALY",ref=source,method=METHOD,image_sha256=sha,
                         coverage="FULL",coverage_ref=f"ocr://saly/full-raster/{sha}/{a}/{b}",
                         scanned_bounds=[0,0,width,height],raw_tsv_sha256=a,secondary_tsv_sha256=b,items=items))

def main():
    spec_path,png_path,receipt_path=map(Path,sys.argv[1:4])
    spec=json.loads(spec_path.read_text()); receipt=json.loads(receipt_path.read_text())
    png=png_path.read_bytes()
    raw=[]
    for psm in (11,3):
        run=subprocess.run(["tesseract",str(png_path),"stdout","-l","spa+eng","--psm",str(psm),"tsv"],
                           capture_output=True,check=True,timeout=45)
        Path(str(receipt_path)+f".psm{psm}.tsv").write_bytes(run.stdout)
        raw.append(run.stdout)
    receipt["visible_text_check"]=build(spec,png,receipt,*raw)
    receipt_path.write_text(json.dumps(receipt,ensure_ascii=False),encoding="utf-8")
    print("SC16B_FULL_RASTER_OBSERVED",len(receipt["visible_text_check"]["ocr"]["items"]))

if __name__=="__main__":
    main()
