#!/usr/bin/env python3
"""Raster-only blind technical evaluation; no model, producer imports, or ledger writes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import unicodedata

import numpy as np
from PIL import Image


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=False,
                                    separators=(",", ":"), allow_nan=False).encode()).hexdigest()


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def require(ok, code):
    if not ok:
        raise ValueError(code)


def normalize(text):
    text = unicodedata.normalize('NFKD', text.lower())
    return ' '.join(re.findall(r'[a-z0-9]+', ''.join(c for c in text if not unicodedata.combining(c))))


def inspect_raster(path, spec, rubric, *, read_text):
    require(path.stat().st_size <= 16_000_000, 'BLIND_PNG_TOO_LARGE')
    with Image.open(path) as source:
        require(source.format == 'PNG' and source.size == tuple(spec['dimensions']), 'BLIND_DIMENSIONS')
        im = np.asarray(source.convert('RGB'))
    # Exact RGB occupancy, not semantic area: unknown/antialiased pixels stay unknown.
    packed = (im[:,:,0].astype(np.uint32)<<16) | (im[:,:,1].astype(np.uint32)<<8) | im[:,:,2]
    values, counts = np.unique(packed, return_counts=True)
    counts = dict(zip(map(int, values), map(int, counts)))
    n = packed.size
    palette = {role: {int(c[1:],16) for c in colors} for role,colors in rubric['palette'].items()}
    require(sum(len(x) for x in palette.values()) == len(set().union(*palette.values())), 'BLIND_PALETTE_OVERLAP')
    pixels = {role:sum(counts.get(c,0) for c in colors) for role,colors in palette.items()}
    unknown = n - sum(pixels.values())
    occupancy = {k:round(v/n,8) for k,v in pixels.items()}
    occupancy['unclassified'] = round(unknown/n,8)
    # A dark 24x24 square is an objective alarm, not a semantic CSS surface measurement.
    x = im.astype(np.float32)/255
    lin = np.where(x<=0.04045, x/12.92, ((x+0.055)/1.055)**2.4)
    dark = (lin @ np.array([.2126,.7152,.0722], dtype=np.float32)) < rubric['raster_method']['dark_luminance_below']
    k = rubric['raster_method']['dark_square_px']
    integral = np.pad(dark.astype(np.int32), ((1,0),(1,0))).cumsum(0).cumsum(1)
    squares = integral[k:,k:]-integral[:-k,k:]-integral[k:,:-k]+integral[:-k,:-k]
    dark_alarm = int(np.count_nonzero(squares==k*k))
    known = set().union(*palette.values())
    unexpected = [{'hex':f'#{c:06X}','fraction':round(v/n,8)} for c,v in counts.items()
                  if c not in known and v/n >= rubric['raster_method']['unknown_solid_color_alarm_fraction']]
    ocr = normalize(read_text(path))
    missing = [s for s in spec['critical_phrases'] if normalize(s) not in ocr]
    # 80/15/5 is a target, not a tolerance band. The manifest only caps focal.
    # Exact focal occupancy above the cap is a defect; unknowns prevent certifying semantic compliance.
    checks = {'dimensions':'PASS',
              'focal_exact_pixel_alarm':'FAIL' if pixels['focal']/n > rubric['composition_target']['focal_max'] else 'PASS',
              'dark_square_alarm':'FAIL' if dark_alarm else 'PASS',
              'unknown_solid_color_alarm':'FAIL' if unexpected else 'PASS',
              'critical_copy_readback':'FAIL' if missing else 'PASS'}
    return {'sha256':sha(path),'dimensions':list(im.shape[1::-1]),'checks':checks,
            'exact_rgb_occupancy':occupancy,'target_delta':{k:round(occupancy[k]-rubric['composition_target'][k],8) for k in ('light','ink','focal')},
            'dark_square_positions':dark_alarm,'unexpected_solid_colors':unexpected,'missing_critical_phrases':missing,
            'semantic_surface_area':'UNVERIFIED','complete_legibility_and_contrast':'UNVERIFIED',
            'all_elements_authorized':'UNVERIFIED'}


def tesseract_text(path):
    # Raster-only evidence: OCR is a bounded readability signal, not complete text/contrast certification.
    return subprocess.check_output(['tesseract',str(path),'stdout','-l','spa','--psm','11'],
                                   stderr=subprocess.DEVNULL, text=True, timeout=45)


def evaluate(pack, trusted_rubric, *, read_text=tesseract_text):
    rubric = json.loads(trusted_rubric.read_text())
    require(rubric['schema']=='SALY_BLIND_RASTER_RUBRIC_V1','BLIND_RUBRIC_SCHEMA')
    expected = {s['file'] for s in rubric['channels'].values()} | {'rubric.json'}
    require(pack.is_dir() and {p.name for p in pack.iterdir()}==expected
            and all(p.is_file() and not p.is_symlink() for p in pack.iterdir()), 'BLIND_PACK_CONTENTS')
    require(sha(pack/'rubric.json')==sha(trusted_rubric),'BLIND_RUBRIC_DRIFT')
    channels = {k:inspect_raster(pack/s['file'], s, rubric, read_text=read_text) for k,s in rubric['channels'].items()}
    passed=all(all(v=='PASS' for v in r['checks'].values()) for r in channels.values())
    return {'schema_version':'LF_HARNESS_BLIND_ASSURANCE_V1', 'status':'PASS' if passed else 'FAIL',
            'scope':'SYNTHETIC_RASTER_TECHNICAL_ONLY', 'fixture_only':True,'effect_authority':False,
            'independence_attested':False,'semantic_verdict':'UNVERIFIED','ledger_anchored':False,
            'rubric_sha256':sha(trusted_rubric),'channels':channels}


def main():
    p=argparse.ArgumentParser();p.add_argument('pack',type=Path);p.add_argument('rubric',type=Path);p.add_argument('receipt',type=Path)
    args=p.parse_args();result=evaluate(args.pack,args.rubric)
    head=os.environ['SALY_CANDIDATE_HEAD'];run=int(os.environ['GITHUB_RUN_ID']);attempt=int(os.environ['GITHUB_RUN_ATTEMPT'])
    require(re.fullmatch(r'[0-9a-f]{40}',head) and run>0 and attempt>0,'BLIND_RUN_IDENTITY')
    result.update(head_sha=head,run_id=run,run_attempt=attempt)
    result['receipt_sha256']=digest(result)
    args.receipt.write_text(json.dumps(result,sort_keys=True,ensure_ascii=False,separators=(',',':'))+'\n')
    print('LF_HARNESS_BLIND_ASSURANCE_V1='+json.dumps(result,sort_keys=True,ensure_ascii=False,separators=(',',':')),flush=True)
    return 0 if result['status']=='PASS' else 1


if __name__=='__main__':
    raise SystemExit(main())
