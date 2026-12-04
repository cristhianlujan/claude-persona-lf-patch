import copy,tempfile,unittest
from pathlib import Path
from catalogo import digest
from pilotos_reales import run,CAT,SOURCES,C
from persistencia import preparar_registro,verificar_record,comprobar_actualidad,compatibilidad_writer,BancoLocal

class PersistenciaTest(unittest.TestCase):
 @classmethod
 def setUpClass(cls): cls.p=run(5064)
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.path=Path(self.tmp.name)/'fixture.sqlite';self.db=BancoLocal(self.path)
  self.p=copy.deepcopy(self.__class__.p);self.cat=copy.deepcopy(CAT);self.ev={};self.claims={};self.runs=[]
  for a in self.p['selection']['selecciones']:
   items=[]
   for b in a['cobertura']:
    oid=b['obligacion_id'];o=next(x for x in self.p['plan']['activas'] if x['id']==oid);refs=[]
    for kind in o['evidencia_requerida']:
     ref=f'fixture:{oid}:{kind}';h=digest(ref);self.ev[ref]={'hash':h,'tipo':kind,'negocio':self.p['contexto']['negocio'],'candidato_hash':self.p['selection']['candidato_hash'],'obligaciones':[oid]};refs.append({'ref':ref,'hash':h})
    self.claims[oid]=[];items.append({'obligacion_id':oid,'dimension':b['dimension'],'veredicto':'PASS','motivo':'SIMULACION EXCLUSIVAMENTE','evidencias':refs,'claims':[]})
   j={'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':a['codigo'],'version':a['version'],'descriptor_hash':a['descriptor_hash'],'candidato_hash':self.p['selection']['candidato_hash'],'resultados':items};self.runs.append({'execution_id':'fixture:'+a['codigo'],'selection_hash':self.p['selection']['receipt_hash'],'source_hash':self.cat['candidatos'][0]['fuente_hash'],'verified':True,'raw':j,'raw_hash':digest(j),'evidence_snapshot_hash':digest(self.ev),'claims_snapshot_hash':digest(self.claims),'projection_hash':self.p['proyeccion'][0]['projection_hash']})
 def tearDown(self):self.db.close();self.tmp.cleanup()
 def rec(self,key='fixture:run'):return preparar_registro(key,self.p['contexto'],self.p['raw_etapas'],self.cat,self.p['selection_request'],self.p['raw_selection'],SOURCES,self.p['bindings'],self.runs,self.ev,self.claims)
 def bad(self,code,fn):
  with self.assertRaisesRegex(ValueError,'^'+code+'$'):fn()
 def verdict(self,v):self.runs[0]['raw']['resultados'][0]['veredicto']=v;self.runs[0]['raw_hash']=digest(self.runs[0]['raw'])
 def test_roundtrip(self):
  r=self.rec();self.assertEqual(self.db.registrar(r)['estado'],'REGISTRADO_LOCAL');self.db.close();self.db=BancoLocal(self.path);self.assertEqual(self.db.recuperar(r['run_id']),r)
 def test_idempotent(self):r=self.rec();self.db.registrar(r);self.assertEqual(self.db.registrar(r)['estado'],'IDEMPOTENTE')
 def test_conflict(self):r=self.rec();self.db.registrar(r);self.verdict('REVIEW');self.bad('REGISTRO_IDENTIDAD_CONFLICTO',lambda:self.db.registrar(self.rec()));self.assertEqual(self.db.recuperar(r['run_id']),r)
 def test_projection(self):self.runs[0]['projection_hash']='x';self.bad('REGISTRO_PROYECCION_NO_VINCULADA',self.rec)
 def test_hash_tamper(self):r=self.rec();r['consolidado']['estado']='FAILED';self.bad('REGISTRO_HASH',lambda:verificar_record(r))
 def test_rehashed_tamper(self):r=self.rec();r['consolidado']['estado']='FAILED';r['record_hash']=digest({k:v for k,v in r.items() if k!='record_hash'});self.bad('REGISTRO_REPLAY_DIFERENTE',lambda:verificar_record(r))
 def test_child_missing(self):r=self.rec();self.db.registrar(r);self.db.db.execute('DELETE FROM fixture_child WHERE run_id=?',(r['run_id'],));self.bad('REGISTRO_READBACK_HIJOS',lambda:self.db.recuperar(r['run_id']))
 def test_child_tamper(self):r=self.rec();self.db.registrar(r);self.db.db.execute("UPDATE fixture_child SET body='{}'");self.bad('REGISTRO_READBACK_HIJOS',lambda:self.db.recuperar(r['run_id']))
 def test_atomic(self):
  self.db.db.execute("CREATE TRIGGER fixture_fail BEFORE INSERT ON fixture_child BEGIN SELECT RAISE(ABORT,'fixture error'); END;")
  import sqlite3
  with self.assertRaisesRegex(sqlite3.IntegrityError,'fixture error'):self.db.registrar(self.rec())
  self.assertEqual(self.db.db.execute('SELECT count(*) FROM fixture_record').fetchone()[0],0)
 def test_review_preserved(self):self.verdict('REVIEW');r=self.rec();self.db.registrar(r);self.assertEqual(self.db.recuperar(r['run_id'])['consolidado']['estado'],'REVIEW_REQUIRED');self.assertIn('REVIEW_NO_ADMITIDO_POR_WRITER_V1',compatibilidad_writer(r)['motivos'])
 def test_missing_judge_preserved(self):self.runs=[];r=self.rec();self.db.registrar(r);self.assertEqual(self.db.recuperar(r['run_id'])['consolidado']['estado'],'BLOCKED');self.assertIn('COBERTURA_INCOMPLETA',compatibilidad_writer(r)['motivos'])
 def test_scoped_pass(self):r=self.rec();self.assertEqual(r['consolidado']['estado'],'PASSED');self.assertIn('VEREDICTO_ACOTADO_REQUIERE_FINALIZADOR_COMPATIBLE',compatibilidad_writer(r)['motivos']);self.assertFalse(compatibilidad_writer(r)['invocar'])
 def test_stale_context(self):r=self.rec();ctx=copy.deepcopy(r['contexto']);ctx['candidato']['head']='cambio';self.assertEqual(comprobar_actualidad(r,ctx,self.cat)['estado'],'HISTORICO_DESACTUALIZADO')
 def test_stale_catalog(self):r=self.rec();cat=copy.deepcopy(self.cat);cat['candidatos'].clear();self.assertEqual(comprobar_actualidad(r,r['contexto'],cat)['estado'],'HISTORICO_DESACTUALIZADO')
 def test_current_snapshot(self):r=self.rec();self.assertEqual(comprobar_actualidad(r,r['contexto'],self.cat)['estado'],'COINCIDE_CON_SNAPSHOT_SUMINISTRADO')
 def test_missing_record(self):self.bad('REGISTRO_NO_ENCONTRADO',lambda:self.db.recuperar('unknown'))
if __name__=='__main__':unittest.main()
