import copy, json, sqlite3
from pathlib import Path
from test_aprendizaje import AprendizajeTest
from lote_aprendizaje import LoteLocal
from catalogo import canon

class LoteTest(AprendizajeTest):
 def setUp(self):
  super().setUp();self.lp=Path(self.tmp.name)/'learning.sqlite';self.l=LoteLocal(self.lp)
 def tearDown(self):self.l.close();super().tearDown()
 def add(self,r,c=None,snap=None):return self.l.acumular('batch',r,[] if c is None else [c],snap or {})
 def test_batch_single(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);b=self.l.sellar('batch');self.assertEqual(len(b['candidatos']),1);self.assertEqual(b['invocaciones_oficiales'],0);self.assertFalse(b['autoridad_ejecucion'])
 def test_batch_no_errors(self):
  r=self.rec();self.l.abrir('batch',[r['run_id']]);self.add(r);self.assertEqual(self.l.sellar('batch')['estado'],'SIN_CANDIDATOS_EKB')
 def test_batch_incomplete(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id'],'second']);self.add(r,c);self.bad('LOTE_RUNS_INCOMPLETOS',lambda:self.l.sellar('batch'));self.assertIsNone(self.l.db.execute('SELECT sealed FROM fixture_learning_batch').fetchone()[0])
 def test_batch_reopen(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);b=self.l.sellar('batch');self.l.close();self.l=LoteLocal(self.lp);self.assertEqual(self.l.recuperar('batch'),b)
 def test_batch_idempotent(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);b=self.l.sellar('batch');self.assertEqual(self.add(r,c),'IDEMPOTENTE');self.assertEqual(self.l.sellar('batch'),b)
 def test_batch_run_conflict(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);c['motivo']='changed';self.bad('LOTE_ENTRADA_CONFLICTO',lambda:self.add(r,c))
 def test_batch_unknown_run(self):
  r,c=self.sample();self.l.abrir('batch',['other']);self.bad('LOTE_RUN_NO_AUTORIZADO',lambda:self.add(r,c))
 def test_batch_identity_conflict(self):
  self.l.abrir('batch',['a']);self.bad('LOTE_IDENTIDAD_CONFLICTO',lambda:self.l.abrir('batch',['b']))
 def test_batch_dedup_runs(self):
  r,c=self.sample();r2=self.rec('second');self.l.abrir('batch',[r['run_id'],'second']);self.add(r,c);self.add(r2,c);b=self.l.sellar('batch');self.assertEqual(len(b['candidatos']),1);self.assertEqual(len(b['candidatos'][0]['referencias']),2)
 def test_batch_different_codes(self):
  r,c=self.sample();r2=self.rec('second');self.l.abrir('batch',[r['run_id'],'second']);self.add(r,c);d=copy.deepcopy(c);d['payload']['codigo']='FIXTURE-OTHER-001';self.add(r2,d);self.assertEqual(len(self.l.sellar('batch')['candidatos']),2)
 def test_batch_payload_conflict(self):
  r,c=self.sample();r2=self.rec('second');self.l.abrir('batch',[r['run_id'],'second']);self.add(r,c);d=copy.deepcopy(c);d['payload']['prevencion']='different';self.add(r2,d);b=self.l.sellar('batch');self.assertFalse(b['candidatos']);self.assertEqual(b['pendientes'][0]['decision'],'VERIFICAR_CONFLICTO_PAYLOAD')
 def test_batch_risk(self):
  r,c=self.sample('REVIEW');c['tipo']='RIESGO';self.l.abrir('batch',[r['run_id']]);self.add(r,c);b=self.l.sellar('batch');self.assertEqual(b['estado'],'VERIFICACION_PENDIENTE');self.assertFalse(b['candidatos'])
 def test_batch_tamper(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);self.l.sellar('batch');self.l.db.execute("UPDATE fixture_learning_batch SET sealed='{}'");self.bad('LOTE_READBACK_DIFERENTE',lambda:self.l.recuperar('batch'))
 def test_batch_atomic_seal(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);self.l.db.execute("CREATE TRIGGER stop_seal BEFORE UPDATE ON fixture_learning_batch BEGIN SELECT RAISE(ABORT,'fixture failure'); END")
  with self.assertRaisesRegex(sqlite3.IntegrityError,'fixture failure'):self.l.sellar('batch')
  self.assertIsNone(self.l.db.execute('SELECT sealed FROM fixture_learning_batch').fetchone()[0]);self.l.db.execute('DROP TRIGGER stop_seal');self.assertEqual(len(self.l.sellar('batch')['candidatos']),1)
 def test_batch_readback_missing_entry(self):
  r,c=self.sample();self.l.abrir('batch',[r['run_id']]);self.add(r,c);self.l.sellar('batch');self.l.db.execute('DELETE FROM fixture_learning_entry');self.bad('LOTE_RUNS_INCOMPLETOS',lambda:self.l.recuperar('batch'))
for name in dir(AprendizajeTest):
 if name.startswith('test_'):setattr(LoteTest,name,None)
del AprendizajeTest
