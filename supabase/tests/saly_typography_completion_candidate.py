"""Scoped candidate repairs. No token change, media permission or production authority."""
import copy,json,math,sys
from pathlib import Path
from saly_font_consumer_binding_candidate import HOME,VALIDATOR,pinned,home_spec
from saly_font_resource_candidate import ROOT,OTF,sha,browser_probe,official

# Explicit design decisions, NOT changes to token values or approved identity.
# Format: content path, weight, original/candidate size, line height (None=body rhythm).
HOME_FIELDS={
 'header': [('nav.0',600,15,None),('nav.1',400,15,None),('nav.2',400,15,None),('nav.3',400,15,None),('nav.4',400,15,None),('perfil',400,15,None)],
 'titular':[('texto',700,48,54)],
 'solicitud_principal':[('aviso',400,15,None),('titulo',600,26,34),('detalle',400,15,None)],
 'revisar_principal':[('etiqueta',600,18,None)],
 'solicitud_siguiente':[('titulo',600,16,None),('detalle',400,15,None)],
 'revisar_siguiente':[('etiqueta',600,16,None)],
 'aclaracion':[('texto',400,15,None)],
 'empresa':[('corporacion',600,15,None),('alcance',400,15,None)],
 'accesos':[('titulo',600,16,None),('acciones.0',600,20,None),('acciones.1',600,16,None),('acciones.2',600,16,None),('acciones.3',600,16,None),('apoyo_carga_masiva',400,15,None)],
 'recientes':[('titulo',600,15,None)]+[(f'filas.{i}.{j}',400,15,None) for i in range(2) for j in range(4)],
 'muestra':[('texto',400,13,None)]
}
def leaves(obj,path=''):
 if isinstance(obj,str):return {path:obj}
 if isinstance(obj,dict):return {k:v for field,val in obj.items() for k,v in leaves(val,f'{path}.{field}' if path else field).items()}
 if isinstance(obj,list):return {k:v for i,val in enumerate(obj) for k,v in leaves(val,f'{path}.{i}' if path else str(i)).items()}
 raise ValueError('Unexpected text field '+path)

def identity():
 snapshot,_=official.load();f=official.typography(snapshot)
 assert f['family']=='Inter' and f['approved_weights']==[400,600,700] and f['pending_weights']==[500]
 rows=snapshot['sources']['identity_approved']['value']
 body=next(r for r in rows if r['code'].endswith('.font.body.default'))['value']
 assert body=={'weight':400,'size_px':16,'line_height_px':24},body
 return f,body['line_height_px']/body['size_px']

def repair_p5(probe):
 f,_=identity();p=copy.deepcopy(probe)
 layers=p['art_response_unbound']['layers']
 changes={'label':400,'kicker':600}
 for l in layers:
  if l['id'] in changes:
   assert l['font_weight']==500;l['font_weight']=changes[l['id']]
 assert all(l['font_weight'] in [None,*f['approved_weights']] for l in layers)
 assert len([l for l in layers if l['font_weight'] is not None])==8
 # Only the two explicit weight fields may differ.
 for l in layers:
  if l['id'] in changes:
   old=next(x for x in probe['art_response_unbound']['layers'] if x['id']==l['id'])
   assert {k:v for k,v in l.items() if k!='font_weight'}=={k:v for k,v in old.items() if k!='font_weight'}
 return p

def complete_home():
 f,ratio=identity()
 record=json.loads(pinned(HOME,'8516c2fe5c25f92b18eab965a67d247d06c093d8'))
 source=home_spec()
 sys.path.insert(0,str((ROOT/VALIDATOR).parent))
 from validate_composer_payload_boundary import validate,build_composer_payload
 out=copy.deepcopy(record['output']);d=out['deliverable_created'];rows=[]
 assert {c['component_id'] for c in source['component_tree']}==set(HOME_FIELDS)
 for c in d['component_tree']:
  cid=c['component_id'];original=c['typography'];texts=leaves(c['content'])
  fields=HOME_FIELDS[cid]
  assert set(texts)=={x[0] for x in fields},(cid,set(texts),fields)
  decl=[]
  for path,w,size,lh in fields:
   assert w in f['approved_weights'] and size>0
   lh=lh if lh is not None else math.ceil(size*ratio)
   row={'component':cid,'field':path,'text':texts[path],'family':f['family'],'weight':w,'size_px':size,'line_height_px':lh,'sha256':OTF[w]}
   rows.append(row);decl.append(f'{path}: Inter {size}/{lh} {w}')
  if 'subrayado' in original:decl.append('etiqueta subrayada')
  c['typography']='; '.join(decl)
 out['composer_payload']=build_composer_payload(d)
 assert validate(out)==[],validate(out)
 assert all({k:v for k,v in a.items() if k!='typography'}=={k:v for k,v in b.items() if k!='typography'} for a,b in zip(source['component_tree'],out['composer_payload']['component_tree']))
 assert len(rows)==len({(r['component'],r['field']) for r in rows})
 return out['composer_payload'],rows

def verify_completed(bound,bindings,receipt,font_receipt,baseline):
 f,_=identity();resources={w:Path(bindings['fonts'][str(w)]['path']).read_bytes() for w in f['approved_weights']}
 assert set(bindings['fonts'])==set(map(str,f['approved_weights']))
 assert all(sha(b)==OTF[w] for w,b in resources.items())
 assert receipt['effect_authority'] is False and font_receipt['pins_match']
 samples={};p5=[]
 previous={x['id']:x for x in baseline['layers']};current={x['id']:x for x in receipt['layers']}
 for layer in bound['payload']['plan']['blueprint']['layer_specs']:
  w=layer['font_weight'];i=layer['id'];row=current[i]
  assert row['copy']==previous[i]['copy'] and row['box']==previous[i]['box'] and not row['clipped']
  if w is None:continue
  assert w in resources and row['font_ready'] and receipt['resources']['font:'+str(w)]['sha256']==OTF[w]
  samples[('P5',w)]=samples.get(('P5',w),'')+' '+row['copy']
  p5.append({'layer':i,'weight':w,'sha256':OTF[w]})
 assert len(p5)==8
 home,rows=complete_home()
 for row in rows:
  w=row['weight'];samples[('HOME',w)]=samples.get(('HOME',w),'')+' '+row['text']
 probes=browser_probe(resources,samples)
 assert {(x['lane'],x['weight']) for x in probes}==set(samples)
 return {'P5':{'layers':p5,'render_sha256':receipt['png_sha256'],'baseline_sha256':baseline['png_sha256'],'copy_and_boxes_preserved':True,'scene':'PLACEHOLDER_NOT_GENERATED'},'HOME':{'components':len(HOME_FIELDS),'text_fields':len(rows),'bindings':rows,'candidate_payload_sha256':sha(json.dumps(home,sort_keys=True).encode()),'scope':'EXACT_COMPOSER_BOUNDARY_AND_REAL_TEXT_FONT_PROBE_NOT_FULL_COMPOSITOR','variant_decision':'INTER_DISPLAY_TO_INTER_700_CANDIDATE_EXPLICIT','rhythm':'UNSPECIFIED_LINE_HEIGHT_DERIVED_FROM_16_24_BODY_RATIO'},'browser_font_readback':probes,'generation_authorized':False,'medium_permission':False,'effect_authority':False,'token_change':False}

if __name__=='__main__':
 home,rows=complete_home()
 print(json.dumps({'components':len(HOME_FIELDS),'fields':len(rows),'weights':sorted(set(r['weight'] for r in rows)),'effect_authority':False},ensure_ascii=False))
