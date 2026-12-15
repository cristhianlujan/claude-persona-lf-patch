#!/usr/bin/env python3
"""Authenticate both completed CI job receipts; prepare a non-effect ledger handoff.
No DB credential, ledger writer, semantic independence or effect authority here.
"""
import argparse
import ast
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import urllib.parse
import zipfile

ROOT=Path(__file__).resolve().parents[1]


def require(ok, code):
    if not ok:
        raise ValueError(code)


def gh_api(endpoint,*args):
    return json.loads(subprocess.check_output(['gh','api',endpoint,*args],timeout=60))


def verified_archive_payload(artifact, raw):
    require(len(raw)<=2_000_000 and 'sha256:'+hashlib.sha256(raw).hexdigest()==artifact['digest'], 'BLIND_ARTIFACT_ARCHIVE_HASH')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        require(z.namelist()==['receipt.json'] and z.getinfo('receipt.json').file_size<=200_000,'BLIND_RECEIPT_ARCHIVE_CONTENTS')
        return json.loads(z.read('receipt.json'))


def read_artifact(artifact):
    # Read-only GitHub Actions transport. Never execute or extract artifact content.
    endpoint=f"repos/{os.environ['GITHUB_REPOSITORY']}/actions/artifacts/{artifact['id']}/zip"
    raw=subprocess.check_output(['gh','api',endpoint],timeout=60)
    return verified_archive_payload(artifact,raw)


def load_reader(root=ROOT):
    # Reuse exactly the existing pure function, avoiding the native profile CLI's
    # unrelated Edge environment and entrypoint. No rewritten receipt algorithm.
    source=root/'scripts/lf_profile_native_resume.py'
    tree=ast.parse(source.read_text(),filename=str(source))
    functions=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='github_actions_read_receipt']
    require(len(functions)==1,'BLIND_CANONICAL_READER_MISSING')
    ns={'json':json,'hashlib':hashlib,'re':re,'urllib':urllib}
    exec(compile(ast.Module(body=functions,type_ignores=[]),str(source),'exec'),ns)
    return ns['github_actions_read_receipt']


def load_consumer(root=ROOT):
    base=root/'sandbox/lf_contract_gate_test/transversal_assets'
    sys.path[:0]=[str(base/'sandbox_construction'),str(base/'capability_selector')]
    from native_evaluation_consumer import consume_ci_specialized_receipt
    return consume_ci_specialized_receipt


def digest(value):
    return hashlib.sha256(json.dumps(value,sort_keys=True,ensure_ascii=False,separators=(',',':'),allow_nan=False).encode()).hexdigest()


def cross_bind(pg, judge, rubric_sha):
    require(pg['status']=='PASS' and pg['rollback']=='PASS' and pg['residual_rows']==0 and pg['asset_scope']=='SYNTHETIC_CI','BLIND_PG17_SCOPE')
    require(judge['schema_version']=='LF_HARNESS_BLIND_ASSURANCE_V1' and judge['status']=='PASS'
            and judge['scope']=='SYNTHETIC_RASTER_TECHNICAL_ONLY' and judge['independence_attested'] is False
            and judge['semantic_verdict']=='UNVERIFIED' and judge['ledger_anchored'] is False,
            'BLIND_JUDGE_SCOPE')
    require(digest({k:v for k,v in judge.items() if k!='receipt_sha256'})==judge['receipt_sha256'],'BLIND_JUDGE_RECEIPT_HASH')
    require(judge['rubric_sha256']==rubric_sha,'BLIND_JUDGE_RUBRIC_HASH')
    producer=pg['receipts']; names={r['channel'] for r in producer}
    require(len(producer)==4 and names=={'MOBILE','WEB_B2B','SLIDE','SOCIAL'}
            and all(r['status']=='PASS' and r['asset_scope']=='SYNTHETIC_CI' for r in producer),'BLIND_CHANNEL_RECEIPTS')
    bindings=pg.get('blind_raster_bindings',{})
    require(set(bindings)==names and all(set(b)=={'source_sha256','blind_sha256','pixel_equivalent'}
            and b['pixel_equivalent'] is True and re.fullmatch(r'[0-9a-f]{64}',b['blind_sha256'])
            for b in bindings.values()),'BLIND_RASTER_BINDING_INVALID')
    require({r['channel']:r['sha256'] for r in producer}=={k:b['source_sha256'] for k,b in bindings.items()},
            'BLIND_ORIGINAL_HASH_CROSS_BIND')
    require({k:b['blind_sha256'] for k,b in bindings.items()}=={k:r['sha256'] for k,r in judge['channels'].items()},
            'BLIND_PNG_HASH_CROSS_BIND')
    require(all(all(v=='PASS' for v in r['checks'].values()) for r in judge['channels'].values()),'BLIND_CHECKS_FAILED')


def main():
    p=argparse.ArgumentParser();p.add_argument('out',type=Path);args=p.parse_args()
    repo=os.environ['GITHUB_REPOSITORY'];head=os.environ['SALY_CANDIDATE_HEAD'];run=int(os.environ['GITHUB_RUN_ID']);attempt=int(os.environ['GITHUB_RUN_ATTEMPT'])
    read=load_reader();consume=load_consumer()
    pairs=[('SALY P5 isolated PG17','LF_HARNESS_RECORDER_RECEIPT=','saly-pg17-receipt'),('SALY Harness blind raster judge','LF_HARNESS_BLIND_ASSURANCE_V1=','saly-blind-judge-receipt')]
    receipts=[]; consumed=[]
    for name,marker,prefix in pairs:
        receipt=read(gh_api,None,repository=repo,run_id=run,head_sha=head,job_name=name,marker=marker,
                     artifact_name=f'{prefix}-{attempt}-{head}',read_artifact=read_artifact)
        result=consume(receipt,repository=repo,head_sha=head,run_id=run,job_name=name,marker=marker)
        require(result['state']=='ISOLATED_CI_RECEIPT_VERIFIED' and result['effect_authority'] is False,'BLIND_HARNESS_CONSUME')
        receipts.append(receipt);consumed.append(result)
    rubric_sha=hashlib.sha256((ROOT/'sandbox_runs/saly_v04_final/blind_rubric_v1.json').read_bytes()).hexdigest()
    cross_bind(receipts[0]['payload'],receipts[1]['payload'],rubric_sha)
    result={'schema_version':'SALY_EVIDENCE_ANCHOR_PREFLIGHT_V1','status':'CI_RECEIPTS_CROSS_BOUND',
            'ledger_state':'NOT_ANCHORED_AUTHENTICATED_ADMISSION_REQUIRED','independent_assurance_state':'NOT_ATTESTED',
            'effect_authority':False,'fixture_only':True,'source_head_sha':head,'run_id':run,'run_attempt':attempt,
            'receipts':receipts,'consumed':consumed,'rubric_sha256':rubric_sha,
            'next_contract':'EVIDENCE_LEDGER_PROVIDER_BOUND_ADMISSION_THEN_INDEPENDENT_ASSURANCE'}
    result['sha256']=digest(result)
    args.out.write_text(json.dumps(result,ensure_ascii=False,sort_keys=True)+'\n')
    print('LF_HARNESS_EVIDENCE_ANCHOR_PREFLIGHT='+json.dumps({k:v for k,v in result.items() if k not in ('receipts','consumed')},sort_keys=True),flush=True)
    print('Ledger registration NOT EXECUTED; no runtime or semantic independent authority.',flush=True)


if __name__=='__main__':
    main()
