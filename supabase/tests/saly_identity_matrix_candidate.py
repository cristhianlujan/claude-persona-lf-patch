"""Candidate read-only matrix projection. Not an authority or a resolver."""
import hashlib,json,re,sys
from pathlib import Path
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'scripts'))
import saly_p5_official_sources_v1 as official
import saly_p5_chat_delivery_v1 as c06
def pin(p,expected):
 b=(root/p).read_bytes()
 assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==expected,p
 return hashlib.sha256(b).hexdigest()
pins={
 'scripts/saly_p5_official_sources_v1.py':pin('scripts/saly_p5_official_sources_v1.py','ea7e0009a45b76a72b7541a2c729f633c1910066'),
 'scripts/saly_p5_chat_delivery_v1.py':pin('scripts/saly_p5_chat_delivery_v1.py','ab8ec9d6fcc99d84cb822cbde27edf696705e856')}
def out(rows):
 by={r['code']:r for r in rows}; assert len(by)==len(rows)
 result=[]
 for row in sorted(rows,key=lambda x:x['code']):
  r=dict(row); m=r['metadata']; val,path=official._resolve(r['code'],rows)
  r['resolved_value']=val;r['alias_path']=path
  r['retired_path']=[c for c in path if by[c]['metadata'].get('retired_from_selection') is True or by[c]['metadata'].get('effective_use_state')=='RETIRADO']
  r['explicit_alias_conflict']=any(by[c]['metadata'].get('alias_target_code') not in (None,path[i+1]) for i,c in enumerate(path[:-1]))
  if r['retired_path']: status='RETIRADO_DEPENDENCIA' if r['code'] not in r['retired_path'] else 'RETIRADO'
  elif r['explicit_alias_conflict']: status='ALIAS_CONFLICTO'
  elif m.get('usage_rule'): status='CAMPANA_RESTRINGIDA'
  else: status='VIGENTE'
  r['derivation_state']=status
  if r['family']=='COLOR':
   hx=val.get('hex') if isinstance(val,dict) else val
   assert isinstance(hx,str) and re.fullmatch('#[0-9a-fA-F]{6}',hx),r['code']
   r['hex']=hx.upper()
  r['operational_permission']=False
  result.append(r)
 # All physical palette entries retain every code, including aliases. No new black/white token.
 palette={}
 for r in result:
  if 'hex' in r: palette.setdefault(r['hex'],[]).append(r['code'])
 colors=sorted(palette)
 matrix=[{'fg':a,'bg':b,'ratio':c06.contraste_rgb(c06.rgb_hex(a),c06.rgb_hex(b))} for a in colors for b in colors]
 for z in matrix:
  z['aa_normal']=z['ratio']>=4.5;z['aa_large_or_nontext']=z['ratio']>=3
  z['permission']=False
 return {'scope':'READ_ONLY_DERIVATION_NOT_CONSUMER_QUALIFICATION','pins':pins,'rows':result,'palette':palette,'contrast':matrix,'font_pins':[{'family':f,'weight':w,'sha256':h,'bytes_verified':False} for (f,w),h in c06.ASSETS.items()]}
if __name__=='__main__':
 raw=json.load(sys.stdin)
 rows=[{'code':x['element_code'],'family':x['family'],'version_id':x['version_id'],'version':x['version_number'],'channel':x['selected_channel'],'audience':x['selected_audience'],'value':x['value_json']['value'],'metadata':x['metadata']} if 'element_code' in x else x for x in raw]
 data=out(rows)
 if '--verify' in sys.argv:
  assert len(data['rows'])==57
  assert official._digest([{k:r[k] for k in ('code','family','version','channel','value')} for r in sorted(rows,key=lambda r:r['code'])])=='4ca091f57c36b6dd3b0a01150c182124'
  assert len([r for r in data['rows'] if r['family']=='COLOR'])==34
  assert sum(r['metadata'].get('retired_from_selection') is True for r in rows)==2
  assert sum(r['metadata'].get('usage_rule') is not None for r in rows)==2
  assert all(not r['operational_permission'] for r in data['rows'])
  pairs={(x['fg'],x['bg']):x for x in data['contrast']}
  assert len(pairs)==len(data['palette'])**2
  for (a,b),v in pairs.items():
   assert v['ratio']==pairs[b,a]['ratio'] and 1<=v['ratio']<=21 and (a!=b or v['ratio']==1)
   assert not v['permission']
  assert not pairs['#FFFFFF','#00C853']['aa_normal'] and pairs['#FFFFFF','#008200']['aa_normal']
  assert data==out(list(reversed(rows)))
  import copy
  probe={'code':'fixture.future.color','family':'COLOR','version_id':987654,'version':1,'channel':'GLOBAL','audience':'ALL','value':'#123456','metadata':{}}
  next_data=out(rows+[probe])
  assert len(next_data['rows'])==len(rows)+1 and len(next_data['palette'])==len(data['palette'])+1
  assert all(not x['operational_permission'] for x in next_data['rows'])
  assert out(rows)==data
  bad=copy.deepcopy(rows)
  next(x for x in bad if x['code'].endswith('semantic.color.text.primary'))['value']='{missing.identity.ref}'
  try: out(bad)
  except ValueError as exc: assert 'OFFICIAL_IDENTITY_REF' in str(exc)
  else: raise AssertionError('missing reference accepted')
  assert next(r for r in data['rows'] if r['code'].endswith('semantic.color.module.plus.icon'))['derivation_state']=='RETIRADO_DEPENDENCIA'
 print(json.dumps(data,ensure_ascii=False,sort_keys=True))
