"""Caso de datos con dos consultas y una sola autoría del padre simulado."""
import json, sys, runpy, subprocess
from copy import deepcopy
from jsonschema import Draft202012Validator
import lf_profile_chain_native_reviews as core
from lf_profile_chain_packs import sha, encode, load
code='DATA_IMPACT_REVIEW'
payload=json.load(sys.stdin)
second=core.prepare(code)['input']
req=second['request']
req['review_id']='REPORTE-CARGAS-POR-CANTIDAD'
req['queries'][0]['measures'][0].update(name='total_cargas',function='COUNT',column='load_id')
second['result']=runpy.run_path(str(core.DATA_SKILL/'runtime/review.py'))['execute'](req)
for s,v in [('input',req),('output',second['result'])]:
 Draft202012Validator(load(core.DATA_SKILL/f'schemas/{s}.schema.json')).validate(v)
if payload.get('prepare'):
 print(encode(second));sys.exit()
runs=payload['runs']
assert len(runs)==2 and runs[1]['output']['result']==second['result']
d=load(core.DATA/'examples/good_output.json')
ref1,ref2=['supabase://public.lf_skill_invocation_v1/'+r['skill_run_id'] for r in runs]
sources=core.data_review(d,ref1,runs[0]['output'])
out=runs[1]['output']
result=out['result']
sources[ref2]=core.evidence(result)
firstrow,=(f for f in d['findings'] if f['kind']=='DOUBLE_COUNT')
otherrow=deepcopy(firstrow)
item,=(x for x in result['findings'] if x['kind']=='DOUBLE_COUNT')
assert item['id']==firstrow['skill_finding_refs'][0]=='DIR-02' and item['statement']!=firstrow['statement']
for row in d['findings']:
 numbers=[1] if row is firstrow else [1,2]
 row['skill_finding_refs']=[f'{n}:{ref}' for n in numbers for ref in row['skill_finding_refs']]
otherrow.update(id='F5',statement=item['statement'],source_refs=[x if x!=ref1 else ref2 for x in otherrow['source_refs']],
  example='Una carga con tres errores suma tres cargas en lugar de una.',skill_finding_refs=['2:'+item['id']])
d['findings'].append(otherrow)
d['skill_runs'].append({**d['skill_runs'][0],'receipt_ref':ref2,'result_status':result['status'],'used_for':'Verificar si la unión duplica el número de cargas.'})
first=next(m for m in d['evidence_map'] if m['source_ref']==ref1)
d['evidence_map'].append({**first,'source_ref':ref2,'quote':item['statement'],'revision':out['runtime_blob_sha'],'supports':[r['id'] for r in result['findings']]+['F5']})
def check(candidate):
 envelope={'candidate':candidate,'evidence_manifest':{'raw_output_sha256':sha(encode(candidate)),'resolved_source_refs':sources}}
 proc=subprocess.run([sys.executable,'-B',str(core.DATA/'validators/runtime_output.py')],input=encode(envelope),capture_output=True,text=True,timeout=8)
 return json.loads(proc.stdout)
good=check(d)
assert good['valid'],good
twin=deepcopy(d)
twin['skill_runs'].reverse()
for f in twin['findings']:
 f['skill_finding_refs']=[str(3-int(ref[0]))+ref[1:] for ref in f['skill_finding_refs']]
assert check(twin)['valid']
swapped=deepcopy(d)
swapped['findings'][1]['skill_finding_refs'],swapped['findings'][-1]['skill_finding_refs']=swapped['findings'][-1]['skill_finding_refs'],swapped['findings'][1]['skill_finding_refs']
print(encode(dict(candidate=d,reverse=twin,swapped=swapped,pack=good,swappedPack=check(swapped))))
