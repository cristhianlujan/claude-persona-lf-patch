"""Fixtures exercise the actual shared V2.7 implementation, not a second engine.
No test below claims a native semantic judgment or live DB authority.
"""
import hashlib,json,unittest,copy
from pathlib import Path
from catalogo import catalogo,digest
from aplicabilidad import preparar_etapas
from selector_v2 import preparar as seleccionar
from proyeccion import indexar
from puerta_v2_6 import preparar,habilitar,registrar,verificar,BancoV26
from enforcement import consumir,consumir_readback

BASE=Path(__file__).parent
CODE='JUDGE_CONTRATO_SKILL_LF'
SOURCE=(BASE/'fuentes/rubrica_skill_creator_v1.md').read_bytes()
POLICY=json.loads((BASE/'skill_creator_consumer_candidate.json').read_text())
ROWS=indexar(SOURCE,CODE)
STEP='pre_write_execution_binding_gate'
RUN='fixture:sc17'
TYPES={r['id']:r['required_evidence'] for r in POLICY['criteria']}
REQUIRED={r['id'] for r in POLICY['criteria'] if r['consumer_step']==STEP}

class SkillJudge(unittest.TestCase):
 def setUp(self):
  self.ctx={'negocio':'LF','candidato':{'code':'UI_VISIBLE_TEXT_CHECK','manifest_hash':'a'*64},'alcance_ref':'fixture:sc17','etapas':[{'id':'CONSTRUCCION','descripcion':'Candidato','estado':'REQUERIDA','fuente_ref':'fixture:scope'}],'obligaciones':[{'id':i,'descripcion':ROWS[i]['criterio'],'fuente_ref':'fixture:scope','etapas':['CONSTRUCCION'],'exigible_ahora':True,'aplicabilidad':'APLICA','motivo':'Fixture de política candidata','activador':'Antes de escritura','evidencia_requerida':TYPES[i]} for i in sorted(REQUIRED)]}
  self.anchors={i:[i] for i in REQUIRED}
  self.stage=json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':preparar_etapas(self.ctx)['request_hash'],'etapas':['CONSTRUCCION'],'motivo':'fixture'})
  h=hashlib.sha256(SOURCE).hexdigest();ref='fixture:rubric:sha256:'+h
  d={'schema_version':'LF_JUDGE_DESCRIPTOR_V1','proposito':'Evaluar construcción de skills','especialidad':'SKILLS','activacion':['Construcción de skill'],'exclusion':['Promoción'],'dimensiones':sorted({r['dimension'] for r in ROWS.values()}),'evidencia_requerida':['Evidencia material']}
  self.cat=catalogo([{'codigo':CODE,'version':1,'tipo':'ESPECIALIZADO','estado':'VIGENTE','descriptor':d,'descriptor_hash':digest(d),'fuente_ref':ref,'fuente_revision':'fixture:sc17','fuente_hash':h}],{ref:{'revision':'fixture:sc17','hash':h,'vigente':True,'contrato_disponible':True}})
  self.j=seleccionar(self.ctx,self.stage,self.cat);j=self.cat['candidatos'][0]
  self.rawj=json.dumps({'schema_version':'LF_JUDGE_SELECTION_RESULT_V2','request_hash':self.j['request_hash'],'asignaciones':[{'codigo':CODE,'version':1,'descriptor_hash':j['descriptor_hash'],'cobertura':[{'obligacion_id':i,'dimension':ROWS[i]['dimension'],'senal':'Construcción de skill','motivo':'fixture de asignación'} for i in sorted(REQUIRED)]}],'sin_cobertura':[]})
  self.g=preparar(self.ctx,self.stage,self.cat,self.j,self.rawj,SOURCE,self.anchors)
  self.dec={'schema_version':'LF_JUDGE_FULL_RUBRIC_RESULT_CANDIDATE_V2_5','request_hash':self.g['criterion_request']['request_hash'],'decisiones':[{'criterio':i,'facetas':[{'id':'ACTUAL','estado':'APLICA' if i in REQUIRED else 'NO_APLICA','etapa':'CONSTRUCCION','faceta':ROWS[i]['criterio'],'motivo':'Fixture prewrite; postwrite is a separate gate','activador':'Antes de escritura','evidencia_requerida':TYPES[i] if i in REQUIRED else []}]} for i in ROWS]}
  self.identity={'execution_id':RUN,'operation_code':'CREACION_SKILL_LF','step_id':STEP,'action':'github_write'}
 def ready(self):
  return habilitar(self.ctx,self.stage,self.cat,self.j,self.rawj,SOURCE,self.anchors,self.g,json.dumps(self.dec))
 def resolve(self,s):
  return {'scope_hash':s['scope_hash'],'source_ref':'fixture:policy','source_revision':'fixture:sc17','mode':'ACTIVE_ENFORCEMENT','required_criteria':sorted(REQUIRED),'observed_criteria':[],'reason':'fixture, no live authority'}
 def rec(self,defect=None,omit_evidence=False,omit_result=False,no_runs=False):
  ready=self.ready();p=ready['package'];a=p['selection']['selecciones'][0];j=self.cat['candidatos'][0]
  claims={o['id']:[] for o in p['plan']['activas']};ev={};items=[]
  for o in p['plan']['activas']:
   oid=o['id'];cid=p['bindings'][oid]['criterio_id'];refs=[]
   if omit_result and cid=='SKL-R01.01':continue
   verdict='FAIL' if cid==defect else 'PASS'
   for typ in o['evidencia_requerida']:
    if omit_evidence and cid=='SKL-R01.01' and typ=='DISCOVERY_SNAPSHOT':continue
    ref=oid+':'+typ;h=digest(ref)
    ev[ref]={'hash':h,'tipo':typ,'candidato_hash':p['selection']['candidato_hash'],'negocio':'LF','obligaciones':[oid]};refs.append({'ref':ref,'hash':h})
   items.append({'obligacion_id':oid,'dimension':ROWS[cid]['dimension'],'veredicto':verdict,'motivo':'Fixture: omission of P0 OCR component' if verdict=='FAIL' else 'Fixture synthetic positive, not a semantic proof','evidencias':refs,'claims':[]})
  raw={'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':CODE,'version':1,'descriptor_hash':j['descriptor_hash'],'candidato_hash':p['selection']['candidato_hash'],'resultados':items}
  runs=[] if no_runs else [{'execution_id':'fixture:skill-judge','selection_hash':p['selection']['receipt_hash'],'source_hash':j['fuente_hash'],'verified':True,'raw':raw,'raw_hash':digest(raw),'evidence_snapshot_hash':digest(ev),'claims_snapshot_hash':digest(claims),'projection_hash':p['proyeccion'][0]['projection_hash']}]
  return registrar(RUN,self.ctx,self.stage,self.cat,self.j,self.rawj,SOURCE,self.anchors,self.g,json.dumps(self.dec),ready['receipt'],runs,ev,claims)
 def consume(self,r):
  return consumir(self.ctx,self.cat,self.identity,r,self.resolve)
 def test_full_rubric(self):
  self.assertEqual(len(ROWS),12);self.assertEqual(set(ROWS),set(TYPES));self.assertEqual(len(self.ready()['package']['plan']['activas']),10)
 def test_clean_candidate(self):
  r=self.consume(self.rec());self.assertEqual(r['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA');self.assertFalse(r['effect_authority'])
 def test_reuse_defect_blocks(self):
  r=self.consume(self.rec(defect='SKL-R01.01'));self.assertEqual(r['content_state'],'FAILED');self.assertEqual(r['decision'],'BLOQUEO_ACCION')
 def test_missing_material_evidence(self):
  with self.assertRaisesRegex(ValueError,'^PASS_EVIDENCIA_INCOMPLETA$'):self.rec(omit_evidence=True)
 def test_missing_result(self):
  with self.assertRaisesRegex(ValueError,'^JUICIO_COBERTURA_INCOMPLETA$'):self.rec(omit_result=True)
 def test_no_judgment(self):
  self.assertEqual(self.consume(self.rec(no_runs=True))['decision'],'PENDIENTE_EVALUACION')
 def test_hide_mandatory_reuse(self):
  r=next(x for x in self.dec['decisiones'] if x['criterio']=='SKL-R01.01')
  r['facetas'][0].update(estado='NO_APLICA',evidencia_requerida=[])
  with self.assertRaisesRegex(ValueError,'^COMPLETA_DEBER_ACTUAL_OCULTO$'):self.ready()
 def test_wrong_specialty(self):
  with self.assertRaisesRegex(ValueError,'^RUBRICA_VACIA$'):indexar(SOURCE)
 def test_persisted_readback(self):
  r=self.rec();self.assertEqual(verificar(r),r)
  b=BancoV26(':memory:')
  try:
   b.registrar(r);self.assertEqual(consumir_readback(b,self.ctx,self.cat,self.identity,self.resolve)['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA')
  finally:b.close()
if __name__=='__main__':unittest.main()
