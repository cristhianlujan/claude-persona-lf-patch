import unittest,copy
from catalogo import digest
from enforcement import consumir,consumir_readback,preparar_consumo
from puerta_v2_6 import registrar,BancoV26
import test_puerta_v2_6 as previous

class Enforcement(unittest.TestCase):
 def setUp(self):
  self.f=previous.Puerta();self.f.setUp();self.p=self.f.ready['package'];self.ids=sorted(self.p['bindings']);self.required=self.p['bindings'][self.ids[0]]['criterio_id'];self.other=self.ids[1];self.identity={'execution_id':'fixture:4666','operation_code':'FIXTURE','step_id':'fixture_consumer','action':'fixture_approval'}
 def resolve(self,mode='ACTIVE_ENFORCEMENT',criteria=None):
  required=([self.required] if mode=='ACTIVE_ENFORCEMENT' else []) if criteria is None else criteria
  observed=sorted({x['criterio_id'] for x in self.p['bindings'].values()}-set(required)) if mode!='NOT_APPLICABLE' else []
  return lambda s:{'scope_hash':s['scope_hash'],'source_ref':'fixture:policy','source_revision':'fixture:v1','mode':mode,'required_criteria':required,'observed_criteria':observed,'reason':'fixture, no authority'}
 def rec(self,overrides=None,partial=False):
  if partial:return self.f.rec(self.f.ready['receipt'])
  p=self.p;claims={o['id']:[] for o in p['plan']['activas']};ev={};items=[];a=p['selection']['selecciones'][0];j=self.f.cat['candidatos'][0]
  for o in p['plan']['activas']:
   oid=o['id'];v=(overrides or {}).get(oid,'PASS');refs=[]
   if v in ('PASS','FAIL'):
    for typ in o['evidencia_requerida']:
     ref=oid+':'+typ;h=digest(ref);ev[ref]={'hash':h,'tipo':typ,'candidato_hash':p['selection']['candidato_hash'],'negocio':self.f.ctx['negocio'],'obligaciones':[oid]};refs.append({'ref':ref,'hash':h})
   items.append({'obligacion_id':oid,'dimension':p['bindings'][oid] and next(c['dimension'] for c in a['cobertura'] if c['obligacion_id']==oid),'veredicto':v,'motivo':'fixture deterministic, not real evidence','evidencias':refs,'claims':[]})
  judge={'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':a['codigo'],'version':a['version'],'descriptor_hash':a['descriptor_hash'],'candidato_hash':p['selection']['candidato_hash'],'resultados':items}
  runs=[{'execution_id':'fixture:datos','selection_hash':p['selection']['receipt_hash'],'source_hash':j['fuente_hash'],'verified':True,'raw':judge,'raw_hash':digest(judge),'evidence_snapshot_hash':digest(ev),'claims_snapshot_hash':digest(claims),'projection_hash':p['proyeccion'][0]['projection_hash']}]
  from piloto_completo_4666 import stage,SOURCE,raw
  return registrar('fixture:4666',self.f.ctx,stage,self.f.cat,self.f.j,self.f.rawj,SOURCE,self.f.anchors,self.f.gate,raw,self.f.ready['receipt'],runs,ev,claims)
 def consume(self,r,resolver=None,ctx=None,identity=None):return consumir(ctx or self.f.ctx,self.f.cat,identity or self.identity,r,resolver or self.resolve())
 def test_mandatory_pass(self):
  r=self.consume(self.rec());self.assertEqual(r['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA');self.assertFalse(r['effect_authority'])
 def test_mandatory_fail(self):
  r=self.consume(self.rec({self.ids[0]:'FAIL'}));self.assertEqual(r['decision'],'BLOQUEO_ACCION');self.assertTrue(r['diagnostic_allowed']);self.assertEqual(r['content_state'],'FAILED')
 def test_mandatory_review(self):self.assertEqual(self.consume(self.rec({self.ids[0]:'REVIEW'}))['decision'],'BLOQUEO_ACCION')
 def test_mandatory_blocked(self):self.assertEqual(self.consume(self.rec({self.ids[0]:'BLOCKED'}))['decision'],'BLOQUEO_ACCION')
 def test_advisory_fail_not_converted_to_pass(self):
  r=self.consume(self.rec({self.other:'FAIL'}));self.assertEqual(r['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA');self.assertEqual(r['content_state'],'FAILED');self.assertEqual(r['observed_results'][0]['verdict'],'FAIL')
 def test_observe_only(self):
  r=self.consume(self.rec({self.ids[0]:'FAIL'}),self.resolve('OBSERVE_ONLY'));self.assertEqual(r['decision'],'SOLO_OBSERVACION');self.assertEqual(r['content_state'],'FAILED')
 def test_no_binding(self):self.assertEqual(self.consume(self.rec(),lambda s:None)['decision'],'SIN_AUTORIDAD_VERIFICADA')
 def test_no_record_required(self):self.assertEqual(self.consume(None)['decision'],'PENDIENTE_EVALUACION')
 def test_no_record_explicit_na(self):self.assertEqual(self.consume(None,self.resolve('NOT_APPLICABLE'))['decision'],'PUERTA_NO_APLICABLE')
 def test_no_record_unknown(self):self.assertEqual(self.consume(None,lambda s:None)['decision'],'SIN_AUTORIDAD_VERIFICADA')
 def test_incomplete_judgment(self):self.assertEqual(self.consume(self.rec(partial=True))['decision'],'PENDIENTE_EVALUACION')
 def test_hidden_required_criterion(self):
  available={x['id'] for x in self.f.gate['criterion_request']['rubrica']};missing=sorted(available-{v['criterio_id'] for v in self.p['bindings'].values()})[0];self.assertEqual(self.consume(self.rec(),self.resolve(criteria=[missing]))['decision'],'SELECCION_INCOMPATIBLE')
 def test_wrong_scope(self):
  def bad(s):return {**self.resolve()(s),'scope_hash':'bad'}
  with self.assertRaisesRegex(ValueError,'^ENF_BINDING_SCOPE$'):self.consume(self.rec(),bad)
 def test_binding_empty_enforcement(self):
  with self.assertRaisesRegex(ValueError,'^ENF_BINDING_OBLIGATORIEDAD$'):self.consume(self.rec(),self.resolve(criteria=[]))
 def test_binding_cannot_demote_required(self):
  with self.assertRaisesRegex(ValueError,'^ENF_BINDING_OBLIGATORIEDAD$'):self.consume(self.rec(),self.resolve('OBSERVE_ONLY',[self.required]))
 def test_bad_current_candidate(self):
  c=copy.deepcopy(self.f.ctx);c['candidato']['tampered']=True
  with self.assertRaisesRegex(ValueError,'^ENF_CANDIDATO_O_CATALOGO_OBSOLETO$'):self.consume(self.rec(),ctx=c)
 def test_wrong_run(self):
  with self.assertRaisesRegex(ValueError,'^ENF_RUN_IDENTIDAD$'):self.consume(self.rec(),identity={**self.identity,'execution_id':'another'})
 def test_legacy_bypass(self):
  with self.assertRaisesRegex(ValueError,'^PUERTA_REGISTRO_OBLIGATORIO$'):self.consume(self.rec()['registro'])
 def test_readback_children(self):
  b=BancoV26(':memory:')
  try:
   b.registrar(self.rec());self.assertEqual(consumir_readback(b,self.f.ctx,self.f.cat,self.identity,self.resolve())['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA');b.db.execute('DELETE FROM fixture_child')
   with self.assertRaisesRegex(ValueError,'^REGISTRO_READBACK_HIJOS$'):consumir_readback(b,self.f.ctx,self.f.cat,self.identity,self.resolve())
  finally:b.close()

 def test_no_silent_advisory(self):
  def bad(s):return {**self.resolve()(s),'observed_criteria':[]}
  r=self.consume(self.rec(),bad);self.assertEqual(r['decision'],'SIN_AUTORIDAD_VERIFICADA');self.assertEqual(r['reasons'],['BINDING_COBERTURA_INCOMPLETA']);self.assertTrue(r['unbound_results'])
 def test_policy_partition_overlap(self):
  def bad(s):return {**self.resolve()(s),'observed_criteria':[self.required]}
  with self.assertRaisesRegex(ValueError,'^ENF_BINDING_PARTICION$'):self.consume(self.rec(),bad)
