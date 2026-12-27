"""Consumer-bound readback, never an authorization of the final composition."""
import hashlib,json,re,sys
from pathlib import Path
from saly_font_resource_candidate import ROOT,OTF,sha,browser_probe
HOME='skills/profile_creator/operational_cases/ui_architect/runs/RUN-SALY-HOME-COMPOSITION-INTENT-001-CANDIDATE-20261224.json'
VALIDATOR='profiles/ui_architect/validators/validate_composer_payload_boundary.py'
def pinned(path,digest):
 raw=(ROOT/path).read_bytes()
 assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()==digest,path
 return raw
def home_spec():
 record=json.loads(pinned(HOME,'8516c2fe5c25f92b18eab965a67d247d06c093d8'))
 pinned(VALIDATOR,'51683d3a7ba3d4aca86d6667d8951e32205461c3')
 sys.path.insert(0,str((ROOT/VALIDATOR).parent))
 from validate_composer_payload_boundary import validate,build_composer_payload
 out=record['output'];assert record['attestation']=='NONE'
 assert validate(out)==[],validate(out)
 p=build_composer_payload(out['deliverable_created']);assert p==out['composer_payload']
 return p
def home_requirements(p):
 eligible=[];blocked=[]
 for c in p['component_tree']:
  t=c['typography'];i=c['component_id']
  m=re.fullmatch(r'Inter (\d+) (400|600|700)(?: subrayado)?',t)
  if m:
   assert set(c['content'])=={'etiqueta'}
   eligible.append({'component':i,'weight':int(m[2]),'text':c['content']['etiqueta']})
  else:
   reasons=[]
   if t.startswith('Inter Display'):reasons.append('VARIANT_NOT_ATTESTED')
   if re.search(r'\b500\b',t):reasons.append('WEIGHT_PENDING')
   if not t.startswith('Inter '):reasons.append('FAMILY_NOT_EXPLICIT')
   if not re.search(r'\b(400|500|600|700)\b',t) or ';' in t or ', ' in t and not t.startswith('Inter Display'):
    reasons.append('INCOMPLETE_COMPONENT_FONT_CONTRACT')
   assert reasons,(i,t)
   blocked.append({'component':i,'reasons':reasons})
 assert len(eligible)==2 and len(blocked)==9
 return eligible,blocked
def verify_consumers(bound,bindings,receipt,font_receipt):
 assert font_receipt['pins_match'] and receipt['effect_authority'] is False
 resources={w:Path(bindings['fonts'][str(w)]['path']).read_bytes() for w in [400,600,700]}
 assert all(sha(b)==OTF[w] for w,b in resources.items())
 layers=bound['payload']['plan']['blueprint']['layer_specs']
 rendered={l['id']:l for l in receipt['layers']};samples={};p5=[];p5blocked=[]
 for layer in layers:
  w=layer['font_weight'];i=layer['id']
  if w is None:continue
  row=rendered[i];assert row['font_ready'] and row['copy']
  if w not in resources:
   p5blocked.append({'component':i,'weight':w,'reason':'WEIGHT_NOT_APPROVED'})
   continue
  assert receipt['resources']['font:'+str(w)]['sha256']==OTF[w]
  p5.append({'component':i,'weight':w,'sha256':OTF[w]})
  samples[('P5',w)]=samples.get(('P5',w),'')+' '+row['copy']
 assert p5 and p5blocked
 home=home_spec();eligible,blocked=home_requirements(home)
 for row in eligible:
  w=row['weight'];row['sha256']=OTF[w];samples[('HOME',w)]=samples.get(('HOME',w),'')+' '+row['text']
 probes=browser_probe(resources,samples)
 assert {(r['lane'],r['weight']) for r in probes}==set(samples)
 return {'producer':'EXISTING_V3_CI_OTF','producer_sha256':sha(json.dumps(font_receipt,sort_keys=True).encode()),'P5':{'render_receipt':receipt['png_sha256'],'bound_layers':p5,'blocked_layers':p5blocked,'scope':'HISTORICAL_RENDER_TECHNICAL_ONLY'},'HOME':{'source_blob':'8516c2fe5c25f92b18eab965a67d247d06c093d8','composer_projection_valid':True,'composer_payload_sha256':sha(json.dumps(home,sort_keys=True).encode()),'bound_components':eligible,'blocked_components':blocked,'scope':'ACTUAL_COMPONENT_TEXT_TECHNICAL_PROBE_NOT_FULL_COMPOSER'},'browser_font_readback':probes,'generation_authorized':False,'effect_authority':False}
if __name__=='__main__':
 eligible,blocked=home_requirements(home_spec())
 print(json.dumps({'eligible':eligible,'blocked':blocked},ensure_ascii=False))
