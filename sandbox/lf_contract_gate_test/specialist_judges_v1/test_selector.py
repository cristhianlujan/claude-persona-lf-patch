import copy,json,unittest
from catalogo import catalogo,digest
from selector import preparar,validar,Rechazo
from test_catalogo import R,F

class SelectorTest(unittest.TestCase):
 def setUp(self):
  a=copy.deepcopy(R); b=copy.deepcopy(R); b['codigo']='QA_PROCESOS'; b['descriptor']['especialidad']='PROCESOS'; b['descriptor']['activacion']=['Flujo']; b['descriptor']['dimensiones']=['Secuencia']; b['descriptor_hash']=digest(b['descriptor']); b['fuente_ref']='fixture:procesos'; self.f={**F,'fixture:procesos':copy.deepcopy(F['fixture:datos'])}; self.rows=[a,b]; self.c=catalogo(self.rows,self.f); self.obj={'ref':'fixture:solucion','cambio':'DDL y flujo'}; self.obs=[{'id':'D','descripcion':'Evaluar RLS','fuente_ref':'fixture:req'},{'id':'P','descripcion':'Evaluar secuencia','fuente_ref':'fixture:req'}]; self.req=preparar('QA_LF',self.obj,self.obs,self.c); self.raw={'schema_version':'LF_JUDGE_SELECTION_RESULT_V1','request_hash':self.req['request_hash'],'asignaciones':[{'codigo':j['codigo'],'version':j['version'],'descriptor_hash':j['descriptor_hash'],'cobertura':[{'obligacion_id':o,'dimension':d,'senal':s,'motivo':'Coincide con obligación'}]} for j,o,d,s in [(a,'D','Seguridad','RLS'),(b,'P','Secuencia','Flujo')]],'sin_cobertura':[]}
 def run_valid(self,raw=None,**kw):
  return validar(self.req,json.dumps(self.raw) if raw is None else raw,kw.get('business','QA_LF'),kw.get('obj',self.obj),kw.get('obs',self.obs),kw.get('cat',self.c))
 def fail(self,code,**kw):
  with self.assertRaisesRegex(Rechazo,'^'+code+'$'): self.run_valid(**kw)
 def test_multiple(self):
  r=self.run_valid(); self.assertEqual(len(r['selecciones']),2); self.assertFalse(r['autoridad_ejecucion']); self.assertFalse(r['juicio_realizado'])
 def test_one(self):
  self.obs=self.obs[:1];self.req=preparar('QA_LF',self.obj,self.obs,self.c);self.raw['request_hash']=self.req['request_hash'];self.raw['asignaciones'].pop();self.assertEqual(len(self.run_valid()['selecciones']),1)
 def test_no_coverage(self):
  self.raw['asignaciones'].pop();self.raw['sin_cobertura']=[{'obligacion_id':'P','motivo':'No disponible'}];self.assertEqual(self.run_valid()['estado'],'COBERTURA_PENDIENTE')
 def test_unknown(self): self.raw['asignaciones'][0]['codigo']='INVENTADO';self.fail('JUEZ_NO_ELEGIBLE')
 def test_version(self): self.raw['asignaciones'][0]['version']=2;self.fail('JUEZ_VERSION')
 def test_bool_version(self): self.raw['asignaciones'][0]['version']=True;self.fail('JUEZ_VERSION')
 def test_wrong_descriptor(self): self.raw['asignaciones'][0]['descriptor_hash']='x';self.fail('JUEZ_VERSION')
 def test_duplicate_judge(self): self.raw['asignaciones'].append(copy.deepcopy(self.raw['asignaciones'][0]));self.fail('JUEZ_DUPLICADO')
 def test_duplicate_obligation(self): self.raw['asignaciones'][1]['cobertura'][0]['obligacion_id']='D';self.fail('OBLIGACION_NO_AUTORIZADA_O_DUPLICADA')
 def test_invented_obligation(self): self.raw['asignaciones'][0]['cobertura'][0]['obligacion_id']='X';self.fail('OBLIGACION_NO_AUTORIZADA_O_DUPLICADA')
 def test_missing(self): self.raw['asignaciones'].pop();self.fail('COBERTURA_OMITIDA')
 def test_signal(self): self.raw['asignaciones'][0]['cobertura'][0]['senal']='inventada';self.fail('SENAL_DIMENSION_NO_DECLARADA')
 def test_dimension(self): self.raw['asignaciones'][0]['cobertura'][0]['dimension']='inventada';self.fail('SENAL_DIMENSION_NO_DECLARADA')
 def test_empty_reason(self): self.raw['asignaciones'][0]['cobertura'][0]['motivo']=' ';self.fail('COBERTURA_CONTRATO')
 def test_business(self): self.fail('CONTEXTO_DESACTUALIZADO',business='QA_SALY')
 def test_candidate(self): self.fail('CONTEXTO_DESACTUALIZADO',obj={'ref':'changed'})
 def test_obligations(self): self.fail('CONTEXTO_DESACTUALIZADO',obs=self.obs[:1])
 def test_catalog_change(self): self.fail('CONTEXTO_DESACTUALIZADO',cat=catalogo(self.rows[:1],self.f))
 def test_catalog_tamper(self):
  c=copy.deepcopy(self.c);c['candidatos'].pop();self.fail('CATALOGO_HASH',cat=c)
 def test_bad_json(self): self.fail('JSON_INVALIDO',raw='{')
 def test_duplicate_key(self): self.fail('JSON_CLAVE_DUPLICADA',raw='{"a":1,"a":2}')
 def test_injected_pass(self): self.raw['estado']='PASS';self.fail('RESULTADO_CONTRATO')
 def test_wrong_request(self): self.raw['request_hash']='x';self.fail('RESULTADO_IDENTIDAD')
 def test_copy(self):
  original=copy.deepcopy(self.req);r=self.run_valid();r['selecciones'].clear();self.assertEqual(self.req,original)
if __name__=='__main__':unittest.main(verbosity=2)
