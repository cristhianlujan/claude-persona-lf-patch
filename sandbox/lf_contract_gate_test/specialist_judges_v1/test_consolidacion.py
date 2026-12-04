import copy,json,unittest
from catalogo import digest
from selector import Rechazo
from consolidacion import consolidar
import test_selector

class ConsolidacionTest(unittest.TestCase):
 def setUp(self):
  self.s=test_selector.SelectorTest();self.s.setUp();self.raw=json.dumps(self.s.raw);self.sel=self.s.run_valid();self.ev={'ddl':{'hash':'a'*64,'tipo':'DDL'},'prueba':{'hash':'b'*64,'tipo':'Pruebas'}};self.claims={'D':['C'],'P':['C']};self.runs=[]
  for ev in self.ev.values(): ev.update({'negocio':'QA_LF','candidato_hash':self.sel['candidato_hash'],'obligaciones':['D','P']})
  for a in self.sel['selecciones']:
   j={'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':a['codigo'],'version':a['version'],'descriptor_hash':a['descriptor_hash'],'candidato_hash':self.sel['candidato_hash'],'resultados':[{'obligacion_id':o['obligacion_id'],'dimension':o['dimension'],'veredicto':'PASS','motivo':'Prueba ficticia','evidencias':[{'ref':k,'hash':v['hash']} for k,v in self.ev.items()],'claims':[{'id':'C','valor':True}]} for o in a['cobertura']]}
   self.runs.append({'execution_id':'fixture:'+a['codigo'],'selection_hash':self.sel['receipt_hash'],'source_hash':'a'*64,'verified':True,'raw':j,'raw_hash':digest(j),'evidence_snapshot_hash':digest(self.ev),'claims_snapshot_hash':digest(self.claims)})
 def run_c(self,**kw):return consolidar(self.s.req,self.raw,kw.get('business','QA_LF'),kw.get('obj',self.s.obj),self.s.obs,self.s.c,self.runs,self.ev,self.claims)
 def refresh(self,i=0):self.runs[i]['raw_hash']=digest(self.runs[i]['raw'])
 def item(self,i=0):return self.runs[i]['raw']['resultados'][0]
 def bad(self,code,**kw):
  with self.assertRaisesRegex(Rechazo,'^'+code+'$'):self.run_c(**kw)
 def test_pass(self):r=self.run_c();self.assertEqual(r['estado'],'PASSED');self.assertFalse(r['autoridad_ejecucion']);self.assertEqual(r['conteos']['PASS'],2)
 def test_fail(self):self.item()['veredicto']='FAIL';self.refresh();self.assertEqual(self.run_c()['estado'],'FAILED')
 def test_review(self):self.item()['veredicto']='REVIEW';self.refresh();self.assertEqual(self.run_c()['estado'],'REVIEW_REQUIRED')
 def test_blocked(self):self.item()['veredicto']='BLOCKED';self.item()['evidencias']=[];self.item()['claims']=[];self.refresh();self.assertEqual(self.run_c()['estado'],'BLOCKED')
 def test_missing(self):self.runs.pop();self.assertEqual(self.run_c()['estado'],'BLOCKED')
 def test_no_children(self):self.runs=[];self.assertEqual(self.run_c()['estado'],'BLOCKED')
 def test_fail_and_missing(self):self.runs.pop();self.item()['veredicto']='FAIL';self.refresh();r=self.run_c();self.assertEqual(r['estado'],'FAILED');self.assertEqual(len(r['jueces_pendientes']),1)
 def test_conflict(self):self.item()['claims'][0]['valor']=False;self.refresh();r=self.run_c();self.assertEqual(r['estado'],'REVIEW_REQUIRED');self.assertEqual(len(r['conflictos']),1)
 def test_unverified(self):self.runs[0]['verified']=False;self.bad('EJECUCION_NO_VERIFICADA_O_DUPLICADA')
 def test_duplicate_run(self):self.runs.append(copy.deepcopy(self.runs[0]));self.bad('EJECUCION_NO_VERIFICADA_O_DUPLICADA')
 def test_duplicate_judge(self):d=copy.deepcopy(self.runs[0]);d['execution_id']='other';self.runs.append(d);self.bad('JUICIO_DUPLICADO')
 def test_raw_hash(self):self.item()['motivo']='changed';self.bad('EJECUCION_HASH')
 def test_selection_hash(self):self.runs[0]['selection_hash']='wrong';self.bad('EJECUCION_HASH')
 def test_source_hash(self):self.runs[0]['source_hash']='wrong';self.bad('JUICIO_IDENTIDAD')
 def test_evidence_hash(self):self.item()['evidencias'][0]['hash']='wrong';self.refresh();self.bad('EVIDENCIA_NO_VERIFICADA')
 def test_evidence_missing_type(self):self.item()['evidencias'].pop();self.refresh();self.bad('PASS_EVIDENCIA_INCOMPLETA')
 def test_no_evidence(self):self.item()['evidencias']=[];self.refresh();self.bad('VEREDICTO_SIN_EVIDENCIA')
 def test_unassigned(self):self.runs[0]['raw']['codigo']='X';self.refresh();self.bad('JUEZ_NO_SELECCIONADO')
 def test_missing_obligation(self):self.runs[0]['raw']['resultados']=[];self.refresh();self.bad('JUICIO_COBERTURA_INCOMPLETA')
 def test_wrong_obligation(self):self.item()['obligacion_id']='X';self.refresh();self.bad('VEREDICTO_COBERTURA')
 def test_claim_invented(self):self.item()['claims'][0]['id']='X';self.refresh();self.bad('CLAIM_NO_AUTORIZADO')
 def test_claim_missing(self):self.item()['claims']=[];self.refresh();self.bad('CLAIM_OMITIDO')
 def test_changed_candidate(self):self.bad('CONTEXTO_DESACTUALIZADO',obj={'changed':True})
 def test_wrong_business(self):self.bad('CONTEXTO_DESACTUALIZADO',business='QA_SALY')
 def test_evidence_snapshot_change(self):self.ev['ddl']['tipo']='otro';self.bad('EJECUCION_HASH')
 def test_claim_snapshot_change(self):self.claims['P']=[];self.bad('EJECUCION_HASH')
 def test_evidence_other_business(self):
  self.ev['ddl']['negocio']='QA_SALY'
  for r in self.runs:r['evidence_snapshot_hash']=digest(self.ev)
  self.bad('EVIDENCIA_NO_VERIFICADA')
 def test_evidence_other_obligation(self):
  self.ev['ddl']['obligaciones']=['P']
  for r in self.runs:r['evidence_snapshot_hash']=digest(self.ev)
  self.bad('EVIDENCIA_NO_VERIFICADA')
 def test_order(self):a=self.run_c();self.runs.reverse();self.assertEqual(a,self.run_c())
 def test_deepcopy(self):a=copy.deepcopy(self.runs);self.run_c()['resultados'][0]['claims'].clear();self.assertEqual(a,self.runs)
if __name__=='__main__':unittest.main()
