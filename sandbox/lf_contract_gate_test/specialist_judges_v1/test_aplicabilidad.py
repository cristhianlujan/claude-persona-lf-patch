import copy,json,unittest
from catalogo import digest
from aplicabilidad import preparar_etapas,planificar
from selector import Rechazo as StageError
from selector_v2 import preparar,validar,paquetes_jueces,Rechazo
from consolidacion_v2 import consolidar
import test_selector

class AplicabilidadTest(unittest.TestCase):
 def setUp(self):
  s=test_selector.SelectorTest();s.setUp();self.cat=s.c;self.s=s
  self.ctx={'negocio':'QA_LF','candidato':s.obj,'alcance_ref':'fixture:scope','etapas':[{'id':i,'descripcion':i,'estado':state,'fuente_ref':'fixture:scope'} for i,state in [('DISENO','REQUERIDA'),('CONSTRUCCION','PERMITIDA'),('INTEGRACION','POSTERIOR'),('OPERACION','POSTERIOR')]],'obligaciones':[]}
  for id,phase,required,app,ev in [('D','DISENO',True,'APLICA',['DDL']),('P','CONSTRUCCION',False,'APLICA',['Pruebas']),('I','INTEGRACION',False,'APLICA',['Contrato']),('O','OPERACION',False,'APLICA',['Carga']),('N','DISENO',False,'NO_APLICA',['DDL'])]:
   self.ctx['obligaciones'].append({'id':id,'descripcion':'Obligacion '+id,'fuente_ref':'fixture:criterios','etapas':[phase],'exigible_ahora':required,'aplicabilidad':app,'motivo':'fixture de autoridad','activador':'inicio '+phase,'evidencia_requerida':ev})
 def raw(self,phases=None):return json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':preparar_etapas(self.ctx)['request_hash'],'etapas':['DISENO'] if phases is None else phases,'motivo':'alcance de prueba'})
 def plan(self,phases=None):return planificar(self.ctx,self.raw(phases))
 def bad(self,code,fn,exc=StageError):
  with self.assertRaisesRegex(exc,'^'+code+'$'):fn()
 def active(self,p):return [o['id'] for o in p['activas']]
 def test_one_stage(self):
  p=self.plan();self.assertEqual(self.active(p),['D']);self.assertEqual([o['id'] for o in p['diferidas']],['I','O','P']);self.assertEqual([o['id'] for o in p['excluidas']],['N'])
 def test_two_stages(self):self.assertEqual(self.active(self.plan(['DISENO','CONSTRUCCION'])),['D','P'])
 def test_all(self):
  for s in self.ctx['etapas']:s['estado']='PERMITIDA'
  p=self.plan(['DISENO','CONSTRUCCION','INTEGRACION','OPERACION']);self.assertEqual(self.active(p),['D','I','O','P']);self.assertEqual(p['diferidas'],[])
 def test_required_stage_missing(self):self.bad('ETAPA_REQUERIDA_OMITIDA',lambda:self.plan(['CONSTRUCCION']))
 def test_current_duty_not_skipped(self):
  self.ctx['obligaciones'][1]['exigible_ahora']=True;self.bad('OBLIGACION_ACTUAL_OMITIDA',self.plan)
 def test_future_stage_forbidden(self):self.bad('ETAPA_NO_AUTORIZADA',lambda:self.plan(['DISENO','OPERACION']))
 def test_invented_stage(self):self.bad('ETAPA_NO_AUTORIZADA',lambda:self.plan(['DISENO','X']))
 def test_duplicate_stage(self):self.bad('ETAPAS_SELECCION_VACIA_O_DUPLICADA',lambda:self.plan(['DISENO','DISENO']))
 def test_empty(self):self.bad('ETAPAS_SELECCION_VACIA_O_DUPLICADA',lambda:self.plan([]))
 def test_unknown_blocks_before_judges(self):
  self.ctx['obligaciones'][0]['aplicabilidad']='INCIERTA';self.assertEqual(self.plan()['estado'],'BLOQUEADO');self.bad('APLICABILIDAD_PENDIENTE',lambda:preparar(self.ctx,self.raw(),self.cat),Rechazo)
 def test_future_unknown_kept(self):
  self.ctx['obligaciones'][2]['aplicabilidad']='INCIERTA';p=self.plan();self.assertEqual(p['estado'],'LISTO_PARA_SELECCION');self.assertEqual(p['diferidas'][0]['aplicabilidad'],'INCIERTA')
 def test_required_na_invalid(self):self.ctx['obligaciones'][0]['aplicabilidad']='NO_APLICA';self.bad('OBLIGACION_EXCLUSION_INCOMPATIBLE',self.plan)
 def test_missing_activator(self):self.ctx['obligaciones'][2]['activador']='';self.bad('OBLIGACION_DATOS_V2',self.plan)
 def test_duplicate_obligation(self):self.ctx['obligaciones'].append(copy.deepcopy(self.ctx['obligaciones'][0]));self.bad('OBLIGACION_IDENTIDAD_V2',self.plan)
 def test_stage_raw_stale(self):
  raw=self.raw();self.ctx['alcance_ref']='fixture:changed';self.bad('ETAPAS_RESULTADO',lambda:planificar(self.ctx,raw))
 def test_plan_copy(self):
  old=copy.deepcopy(self.ctx);p=self.plan();p['activas'][0]['etapas'].clear();self.assertEqual(self.ctx,old)
 def test_shared_obligation_once(self):
  self.ctx['obligaciones'][0]['etapas'].append('CONSTRUCCION');self.assertEqual(self.active(self.plan(['DISENO','CONSTRUCCION'])),['D','P'])
 def test_empty_active_blocks(self):
  self.ctx['obligaciones'][0]['exigible_ahora']=False;self.ctx['obligaciones'][0]['aplicabilidad']='NO_APLICA';self.assertEqual(self.plan()['estado'],'BLOQUEADO')
 def selection(self,phases=None):
  stages=self.raw(phases);req=preparar(self.ctx,stages,self.cat);raw=copy.deepcopy(self.s.raw);raw.update(schema_version='LF_JUDGE_SELECTION_RESULT_V2',request_hash=req['request_hash']);raw['asignaciones']=[a for a in raw['asignaciones'] if a['cobertura'][0]['obligacion_id'] in {o['id'] for o in req['obligaciones']}];return stages,req,raw
 def test_projection(self):
  stages,req,raw=self.selection();self.assertEqual([o['id'] for o in req['obligaciones']],['D']);pk=paquetes_jueces(req,json.dumps(raw),self.ctx,stages,self.cat);self.assertEqual(len(pk),1);self.assertEqual([o['criterio']['id'] for o in pk[0]['obligaciones']],['D']);self.assertEqual(pk[0]['obligaciones'][0]['criterio']['evidencia_requerida'],['DDL'])
 def test_selection_cannot_reintroduce_deferred(self):
  stages,req,raw=self.selection();raw['asignaciones'].append(copy.deepcopy(self.s.raw['asignaciones'][1]));self.bad('OBLIGACION_NO_AUTORIZADA_O_DUPLICADA',lambda:validar(req,json.dumps(raw),self.ctx,stages,self.cat),Rechazo)
 def test_scope_change_invalidates_selection(self):
  stages,req,raw=self.selection();self.ctx['obligaciones'][2]['activador']='nuevo hito';self.bad('CONTEXTO_DESACTUALIZADO',lambda:validar(req,json.dumps(raw),self.ctx,self.raw(),self.cat),Rechazo)
 def run_case(self,verdict='PASS',evidence=True,missing=False,phases=None):
  stages,req,raw=self.selection(phases);sel=validar(req,json.dumps(raw),self.ctx,stages,self.cat);ev={};claims={o['id']:[] for o in req['obligaciones']};runs=[]
  for a in sel['selecciones']:
   oid=a['cobertura'][0]['obligacion_id'];o=next(o for o in self.ctx['obligaciones'] if o['id']==oid);ev[oid]={'tipo':o['evidencia_requerida'][0],'hash':'a'*64,'negocio':self.ctx['negocio'],'candidato_hash':sel['candidato_hash'],'obligaciones':[oid]}
  for a in sel['selecciones']:
   b=a['cobertura'][0];oid=b['obligacion_id'];j={'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':a['codigo'],'version':a['version'],'descriptor_hash':a['descriptor_hash'],'candidato_hash':sel['candidato_hash'],'resultados':[{'obligacion_id':oid,'dimension':b['dimension'],'veredicto':verdict,'motivo':'fixture de prueba','evidencias':[{'ref':oid,'hash':ev[oid]['hash']}] if evidence else [],'claims':[]}]};definition=next(j for j in self.cat['candidatos'] if j['codigo']==a['codigo']);runs.append({'execution_id':'fixture:'+oid,'selection_hash':sel['receipt_hash'],'source_hash':definition['fuente_hash'],'verified':True,'raw':j,'raw_hash':digest(j),'evidence_snapshot_hash':digest(ev),'claims_snapshot_hash':digest(claims)})
  if missing:runs.pop()
  return consolidar(req,json.dumps(raw),self.ctx,stages,self.cat,runs,ev,claims)
 def test_pass_partial_not_global(self):
  r=self.run_case();self.assertEqual(r['estado'],'PASSED');self.assertEqual(r['alcance_veredicto'],'SOLO_ETAPAS_SELECCIONADAS');self.assertEqual(len(r['diferidas']),3);self.assertFalse(r['autoridad_ejecucion'])
 def test_two_pass(self):self.assertEqual(self.run_case(phases=['DISENO','CONSTRUCCION'])['conteos']['PASS'],2)
 def test_fail_current(self):self.assertEqual(self.run_case('FAIL')['estado'],'FAILED')
 def test_missing_current_judge(self):self.assertEqual(self.run_case(missing=True)['estado'],'BLOCKED')
 def test_blocked_current(self):self.assertEqual(self.run_case('BLOCKED',False)['estado'],'BLOCKED')
 def test_no_evidence_current(self):self.bad('VEREDICTO_SIN_EVIDENCIA',lambda:self.run_case(evidence=False),Rechazo)
 def test_wrong_evidence_current(self):
  # evidence for this criterion must be its declared type (not all descriptor-wide types)
  self.ctx['obligaciones'][0]['evidencia_requerida']=['DDL','Pruebas'];self.bad('PASS_EVIDENCIA_INCOMPLETA',self.run_case,Rechazo)

if __name__=='__main__':unittest.main(verbosity=2)
