"""Non-effect test projection of common policy. Existing medium selector remains authority.
No change to official token/metadata or policy registry. A synthetic ACTIVE policy only
checks the prospective contract shape; it is not an owner decision.
"""
import copy,hashlib,json,sys
from collections import Counter
from saly_identity_matrix_candidate import out
def sha(x):return hashlib.sha256(json.dumps(x,sort_keys=True,separators=(',',':'),ensure_ascii=False).encode()).hexdigest()
def normalize(raw):
 return [{'code':x['element_code'],'family':x['family'],'version_id':x['version_id'],'version':x['version_number'],'channel':x['selected_channel'],'audience':x['selected_audience'],'value':x['value_json']['value'],'metadata':x['metadata']} for x in raw]

def project(rows,medium,selection,error,request,record=None,pinned=None):
 """Visibility always comes from the bound R06 result. Scope is not granted by caller."""
 assert request['medium']==medium and request['project']=='SALY-001'
 matrix=out(rows); index={r['code']:r for r in matrix['rows']}
 selected={x['code'] for x in selection['selected']} if selection else set()
 omitted={x['code']:x['reason'] for x in selection['omitted']} if selection else {}
 assert selected|set(omitted)==set(index) if selection else error=='SALY_MEDIUM_UNKNOWN'
 # Prospective binding to existing lf_policy_versions / lf_operation_policy_bindings.
 # No record is active in the current catalog. Pinned policy must supersede exact source,
 # bind project/context/purpose and include explicit owner authority. Test pin is fixture only.
 policy=None
 if record is not None:
  payload=record['policy_payload']
  if (record['status']=='ACTIVE' and record['policy_sha']==pinned==sha(payload)
      and payload['project']==request['project'] and payload['medium']==medium
      and payload['channel']==request['channel'] and payload['audience']==request['audience']
      and payload['purpose']==request['purpose'] and payload['scope_digest']==sha(rows)
      and payload['owner_decision_ref']=='fixture://synthetic-owner-decision'
      and payload['superseded_authority']=='saly.creative_item_context_medium_v3'
      and record['source_ref']==payload['owner_decision_ref']):
   policy=payload
 result=[]
 for code,r in index.items():
  m=r['metadata'];role=m.get('token_role')
  if r['retired_path'] or r['explicit_alias_conflict']: state='RETIRED_OR_ALIAS_CONFLICT'
  elif m.get('usage_rule'):
   # Scope-conditioned usage rule is preserved; its constraints must be checked
   # against the eventual composition. Do NOT convert it into medium admission.
   state='CAMPAIGN_RULE_CONTEXT_MATCH_PENDING_COMPOSITION' if request['purpose']==m['usage_rule']['scope'] else 'CAMPAIGN_CONTEXT_MISMATCH'
  elif code in selected:state='EXISTING_MEDIUM_SELECTED'
  elif policy and role in policy['authorized_roles']:
   state='SYNTHETIC_POLICY_SCOPE_MATCH_ONLY'
  else:state=omitted.get(code,'MEDIUM_POLICY_MISSING')
  result.append({'code':code,'version_id':r['version_id'],'role':role,'state':state,'generation_authorized':False})
 return {'visible':len(result),'states':dict(Counter(r['state'] for r in result)),'rows':result,'generation_authorized':False,'policy_bound':policy is not None,'effect_authority':False}

def run(packet):
 rows=normalize(packet['rows']); original=sha(rows)
 req=packet['request']; lane=packet['lane']; medium=req['medium']
 base=project(rows,medium,packet['selection'],packet['error'],req)
 assert base['visible']==57 and not base['policy_bound'] and not base['generation_authorized']
 # A future policy is explicit, contextual and immutable by digest. Positive probes are
 # synthetic and never escape this test. Role-based extension does not edit tokens.
 proposed={'project':req['project'],'medium':medium,'channel':req['channel'],'audience':req['audience'],'purpose':req['purpose'],'scope_digest':original,'authorized_roles':['MARCA','TIPOGRAFIA_FAMILIA','TEXTO','SUPERFICIE_BASE'], 'owner_decision_ref':'fixture://synthetic-owner-decision','superseded_authority':'saly.creative_item_context_medium_v3'}
 record={'policy_code':'FIXTURE_SALY_IDENTITY_APPLICABILITY','policy_version':'0.1.0','policy_payload':proposed,'policy_sha':sha(proposed),'status':'ACTIVE','source_ref':proposed['owner_decision_ref']}
 def check(r=record,pin=record['policy_sha'],q=req):
  return project(rows,medium,packet['selection'],packet['error'],q,r,pin)
 good=check(); assert good['policy_bound'] and good['states']['SYNTHETIC_POLICY_SCOPE_MATCH_ONLY']>0
 assert all(not r['generation_authorized'] for r in good['rows'])
 assert good['states']['RETIRED_OR_ALIAS_CONFLICT']==3
 for bad,pin,q in [(dict(record,status='DRAFT'),record['policy_sha'],req),(record,'wrong',req),(record,record['policy_sha'],dict(req,audience='OTHER')),(record,record['policy_sha'],dict(req,purpose='OTHER')),(dict(record,source_ref='wrong'),record['policy_sha'],req)]:
  assert not check(bad,pin,q)['policy_bound']
 tampered=copy.deepcopy(record);tampered['policy_payload']['authorized_roles'].append('CTA');assert not check(tampered)['policy_bound']
 if lane=='P5':
  assert base['states']['CAMPAIGN_CONTEXT_MISMATCH']==2
  campaign=project(rows,medium,packet['selection'],packet['error'],dict(req,purpose='PUBLICIDAD_CAMPANA'))
  assert campaign['states']['CAMPAIGN_RULE_CONTEXT_MATCH_PENDING_COMPOSITION']==2
 else:
  assert base['states']['MEDIUM_POLICY_MISSING']==52
 # Reconciliation is calculated from the real R06 rows, not from a second token catalog.
 # Separate confirmed applicability, historical proposals, and a medium that is not yet recognized.
 by_code={r['code']:r for r in rows}
 scope_review=[]
 for b in base['rows']:
  m=by_code[b['code']]['metadata']
  common=b['role'] in proposed['authorized_roles']
  if b['state'] in ('RETIRED_OR_ALIAS_CONFLICT','CAMPAIGN_CONTEXT_MISMATCH','CAMPAIGN_RULE_CONTEXT_MATCH_PENDING_COMPOSITION'):
   decision='PRESERVE_RESTRICTION'
  elif b['state']=='EXISTING_MEDIUM_SELECTED':
   decision='EXISTING_MEDIUM_AUTHORITY'
  elif common and medium in m.get('applies_to_proposed',[]):
   decision='PROPOSED_MEDIUM_AWAIT_OWNER'
  elif common and packet['error']=='SALY_MEDIUM_UNKNOWN':
   decision='NEW_MEDIUM_RECONCILIATION_AWAIT_OWNER'
  else:decision='SPECIALIZATION_OR_MEDIUM_RESTRICTION'
  scope_review.append({'code':b['code'],'version_id':b['version_id'],'role':b['role'],'decision':decision,'generation_authorized':False})
 counts=dict(Counter(x['decision'] for x in scope_review))
 assert counts==({'PROPOSED_MEDIUM_AWAIT_OWNER':9,'PRESERVE_RESTRICTION':5,'SPECIALIZATION_OR_MEDIUM_RESTRICTION':43} if lane=='P5' else {'NEW_MEDIUM_RECONCILIATION_AWAIT_OWNER':9,'PRESERVE_RESTRICTION':5,'SPECIALIZATION_OR_MEDIUM_RESTRICTION':43}),counts
 assert sha(rows)==original
 return {'scope_reconciliation':counts,'scope_review':scope_review,'lane':lane,'visible':57,'current_states':base['states'],'synthetic_states':good['states'],'negative_cases':6,'production_write':False,'generation_authorized':False,'token_digest_unchanged':True,'policy_active':False}
if __name__=='__main__':print(json.dumps(run(json.load(sys.stdin)),sort_keys=True))
