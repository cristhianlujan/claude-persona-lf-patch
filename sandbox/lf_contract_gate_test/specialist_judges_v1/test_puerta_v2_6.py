import copy,json,unittest
from catalogo import digest
from piloto_completo_4666 import ctx,stage,CAT,SOURCE,anchors,raw,raw_assign
from selector_v2 import preparar as preparar_jueces
from puerta_v2_6 import preparar,habilitar,registrar,verificar,registro_para_aprendizaje

class Puerta(unittest.TestCase):
 def setUp(self):
  self.ctx=copy.deepcopy(ctx);self.cat=copy.deepcopy(CAT);self.anchors=copy.deepcopy(anchors)
  self.j=preparar_jueces(self.ctx,stage,self.cat);j=self.cat['candidatos'][0]
  dims={'ALCANCE':'Impacto y migración','COLISION':'Integridad','DOMINIO':'Integridad','PADRE':'Integridad','REPLAY':'Impacto y migración'}
  self.d={'schema_version':'LF_JUDGE_SELECTION_RESULT_V2','request_hash':self.j['request_hash'],'asignaciones':[{'codigo':j['codigo'],'version':j['version'],'descriptor_hash':j['descriptor_hash'],'cobertura':[{'obligacion_id':o['id'],'dimension':dims[o['id']],'senal':'Migración','motivo':'Fixture de asignación de alcance, no evaluación semántica independiente'} for o in self.j['obligaciones']]}],'sin_cobertura':[]}
  self.rawj=json.dumps(self.d);self.gate=self.prep();self.ready=self.enable()
 def prep(self):return preparar(self.ctx,stage,self.cat,self.j,self.rawj,SOURCE,self.anchors)
 def enable(self):return habilitar(self.ctx,stage,self.cat,self.j,self.rawj,SOURCE,self.anchors,self.gate,raw)
 def rec(self,receipt=None,complete=False):
  p=self.ready['package']; claims={o['id']:[] for o in p['plan']['activas']};runs=[]
  if complete:
   a=p['selection']['selecciones'][0];j=self.cat['candidatos'][0]
   judge={'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':a['codigo'],'version':a['version'],'descriptor_hash':a['descriptor_hash'],'candidato_hash':p['selection']['candidato_hash'],'resultados':[{'obligacion_id':b['obligacion_id'],'dimension':b['dimension'],'veredicto':'BLOCKED','motivo':'Fixture sin evidencia, no juicio real','evidencias':[],'claims':[]} for b in a['cobertura']]}
   runs=[{'execution_id':'fixture:datos','selection_hash':p['selection']['receipt_hash'],'source_hash':j['fuente_hash'],'verified':True,'raw':judge,'raw_hash':digest(judge),'evidence_snapshot_hash':digest({}),'claims_snapshot_hash':digest(claims),'projection_hash':p['proyeccion'][0]['projection_hash']}]
  return registrar('fixture:4666',self.ctx,stage,self.cat,self.j,self.rawj,SOURCE,self.anchors,self.gate,raw,receipt,runs,{},claims)
 def test_01_full_sequence(self):
  self.assertEqual(len(self.gate['criterion_request']['rubrica']),52);self.assertEqual(len(self.ready['package']['plan']['activas']),23)
 def test_02_wrong_judge(self):
  self.d['asignaciones'][0]['codigo']='OTRO';self.rawj=json.dumps(self.d)
  with self.assertRaisesRegex(ValueError,'^JUEZ_NO_ELEGIBLE$'):self.prep()
 def test_03_no_coverage(self):
  self.d['sin_cobertura']=[{'obligacion_id':b['obligacion_id'],'motivo':'fixture'} for b in self.d['asignaciones'][0]['cobertura']];self.d['asignaciones']=[];self.rawj=json.dumps(self.d)
  with self.assertRaisesRegex(ValueError,'^PUERTA_COBERTURA_JUECES_PENDIENTE$'):self.prep()
 def test_04_stale_gate(self):
  self.gate['gate_hash']='0'*64
  with self.assertRaisesRegex(ValueError,'^PUERTA_SELECCION_OBSOLETA$'):self.enable()
 def test_05_missing_receipt(self):
  with self.assertRaisesRegex(ValueError,'^PUERTA_RECIBO_OBLIGATORIO$'):self.rec()
 def test_06_legacy_rejected(self):
  r=self.rec(self.ready['receipt'])
  with self.assertRaisesRegex(ValueError,'^PUERTA_REGISTRO_OBLIGATORIO$'):verificar(r['registro'])
 def test_07_replay(self):
  r=self.rec(self.ready['receipt']);self.assertEqual(verificar(r),r);self.assertEqual(r['registro']['consolidado']['estado'],'BLOCKED');self.assertEqual(registro_para_aprendizaje(r),r['registro'])
 def test_08_rehashed_bypass(self):
  r=self.rec(self.ready['receipt']);r['base']['recibo']['receipt_hash']='x';r['record_hash']=digest({k:v for k,v in r.items() if k!='record_hash'})
  with self.assertRaisesRegex(ValueError,'^PUERTA_RECIBO_OBLIGATORIO$'):verificar(r)
 def test_09_reject_learning_legacy(self):
  r=self.rec(self.ready['receipt'])
  with self.assertRaisesRegex(ValueError,'^PUERTA_REGISTRO_OBLIGATORIO$'):registro_para_aprendizaje(r['registro'])
 def test_10_persist_roundtrip(self):
  from puerta_v2_6 import BancoV26
  from tempfile import TemporaryDirectory
  from pathlib import Path
  r=self.rec(self.ready['receipt'])
  with TemporaryDirectory() as tmp:
   path=Path(tmp)/'fixture.sqlite';b=BancoV26(path)
   self.assertEqual(b.registrar(r)['estado'],'REGISTRADO_LOCAL');b.close();b=BancoV26(path)
   self.assertEqual(b.recuperar(r['run_id']),r);self.assertEqual(b.registrar(r)['estado'],'IDEMPOTENTE');b.close()
 def test_11_persist_reject_legacy(self):
  from puerta_v2_6 import BancoV26
  b=BancoV26(':memory:');r=self.rec(self.ready['receipt'])
  try:
   with self.assertRaisesRegex(ValueError,'^PUERTA_REGISTRO_OBLIGATORIO$'):b.registrar(r['registro'])
  finally:b.close()
 def test_12_learning_binding(self):
  from puerta_v2_6 import preparar_lote
  from lote_aprendizaje import manifestar
  r=self.rec(self.ready['receipt'],complete=True);m=manifestar('fixture-batch',[r['run_id']]);classes=[{'juez':x['juez'],'obligacion_id':x['obligacion_id'],'tipo':'RIESGO','motivo':'Fixture pendiente de evidencia','relevante':True} for x in r['registro']['consolidado']['resultados']];e={r['run_id']:{'record':r,'clasificaciones':classes,'ekb_snapshot':{}}}
  p=preparar_lote(m,e);self.assertEqual(p['registros'][r['run_id']],r['record_hash']);self.assertEqual(p['lote']['candidatos'],[])
  e[r['run_id']]['record']=r['registro']
  with self.assertRaisesRegex(ValueError,'^PUERTA_REGISTRO_OBLIGATORIO$'):preparar_lote(m,e)
 def test_13_no_second_semantic_assignment(self):
  d=json.loads(self.ready['raw_asignacion_derivada']);self.assertEqual(len(d['asignaciones']),1);self.assertEqual(len(d['asignaciones'][0]['cobertura']),23);self.assertEqual(d['asignaciones'][0]['codigo'],'JUEZ_DATOS')

 def test_14_no_empty_judge_learning_closure(self):
  from puerta_v2_6 import preparar_lote
  from lote_aprendizaje import manifestar
  r=self.rec(self.ready['receipt']);m=manifestar('fixture-batch',[r['run_id']]);e={r['run_id']:{'record':r,'clasificaciones':[],'ekb_snapshot':{}}}
  with self.assertRaisesRegex(ValueError,'^PUERTA_LOTE_JUICIOS_PENDIENTES$'):preparar_lote(m,e)
