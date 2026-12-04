import unittest, copy
from test_persistencia import PersistenciaTest
from aprendizaje import plan_aprendizaje
class AprendizajeTest(PersistenciaTest):
 def sample(self, verdict='FAIL'):
  self.verdict(verdict);r=self.rec();x=next(x for x in r['consolidado']['resultados'] if x['veredicto']!='PASS')
  p={k:'fixture' for k in ('categoria','titulo','descripcion','causa_raiz','prevencion','validacion','lifecycle_phase','source_context','evidencia')};p.update(codigo='FIXTURE-ERROR-001',severidad='High',consumer_role=['JUEZ_DATOS'],root_cause_family='R2_NO_VE',detectability='SILENT',source_ref=x['evidencias'][0]['ref'])
  c=dict(juez=x['juez'],obligacion_id=x['obligacion_id'],tipo='ERROR_CONFIRMADO',motivo='fixture',relevante=True,payload=p,coincidencia='NUEVO',fundamento_coincidencia='fixture');return r,c
 def test_learning_new(self):
  r,c=self.sample();p=plan_aprendizaje(r,[c],{});self.assertEqual(p['hallazgos'][0]['decision'],'CANDIDATO_NUEVO');self.assertFalse(p['autoridad_ejecucion'])
 def test_learning_repeat(self):
  r,c=self.sample();c['coincidencia']='RECURRENCIA';self.assertEqual(plan_aprendizaje(r,[c],{c['payload']['codigo']:{}})['hallazgos'][0]['decision'],'CANDIDATO_RECURRENCIA')
 def test_learning_risk(self):
  r,c=self.sample('REVIEW');c['tipo']='RIESGO';p=plan_aprendizaje(r,[c],{});self.assertEqual(p['hallazgos'][0]['decision'],'VERIFICAR_HALLAZGO');self.assertEqual(p['cierre_aprendizaje'],'VERIFICACION_PENDIENTE')
 def test_learning_small(self):
  r,c=self.sample();c['relevante']=False;self.assertEqual(plan_aprendizaje(r,[c],{})['hallazgos'][0]['decision'],'SOLO_JUICIO')
 def test_learning_missing(self):
  r,c=self.sample();self.bad('EKB_CLASIFICACION_INCOMPLETA',lambda:plan_aprendizaje(r,[],{}))
 def test_learning_blocked(self):
  r,c=self.sample('BLOCKED');self.bad('EKB_ERROR_NO_SUSTENTADO',lambda:plan_aprendizaje(r,[c],{}))
 def test_learning_unbound(self):
  r,c=self.sample();c['payload']['source_ref']='inventado';self.bad('EKB_EVIDENCIA_NO_VINCULADA',lambda:plan_aprendizaje(r,[c],{}))
 def test_learning_duplicate(self):
  r,c=self.sample();self.bad('EKB_HALLAZGO_NO_VINCULADO',lambda:plan_aprendizaje(r,[c,c],{}))
 def test_learning_known_as_new(self):
  r,c=self.sample();self.bad('EKB_COINCIDENCIA_CATALOGO',lambda:plan_aprendizaje(r,[c],{c['payload']['codigo']:{}}))
 def test_learning_unknown_match(self):
  r,c=self.sample();c['coincidencia']='INCIERTO';self.assertEqual(plan_aprendizaje(r,[c],{})['hallazgos'][0]['decision'],'VERIFICAR_DUPLICIDAD')
 def test_learning_bad_payload(self):
  r,c=self.sample();c['payload'].pop('prevencion');self.bad('EKB_PAYLOAD_INCOMPLETO',lambda:plan_aprendizaje(r,[c],{}))
 def test_learning_no_findings(self):self.assertEqual(plan_aprendizaje(self.rec(),[],{})['cierre_aprendizaje'],'SIN_CANDIDATOS_EKB')
# Do not duplicate inherited regression tests in this suite.
for name in dir(PersistenciaTest):
 if name.startswith('test_'):setattr(AprendizajeTest,name,None)
# unittest ignores noncallable methods, and import below is removed from module globals.
del PersistenciaTest
