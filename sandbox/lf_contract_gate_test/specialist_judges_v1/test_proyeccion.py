import copy,json,unittest
from pilotos_reales import run,make_ctx,ROWS,REG,CAT,SOURCES,C,PR,SOURCE
from proyeccion import proyectar,indexar
from selector_v2 import Rechazo,preparar
from selector import Rechazo as StageError
from aplicabilidad import preparar_etapas,planificar
class ProjectionTest(unittest.TestCase):
 @classmethod
 def setUpClass(cls):cls.base=run(5064)
 def setUp(self):self.r=copy.deepcopy(self.base);self.sources=copy.deepcopy(SOURCES)
 def project(self):return proyectar(self.r['selection_request'],self.r['raw_selection'],self.r['contexto'],self.r['raw_etapas'],CAT,self.sources,self.r['bindings'])
 def bad(self,code):
  with self.assertRaisesRegex(Rechazo,'^'+code+'$'): self.project()
 def test_real_source_rows(self):self.assertEqual(len(indexar(SOURCE)),52)
 def test_only_current_facets(self):
  ids={c['obligacion_id'] for c in self.project()[0]['criterios']};self.assertEqual(len(ids),47);self.assertFalse(ids&{o['id'] for o in self.r['plan']['diferidas']});self.assertIn('DAT-V01.05::ACTUAL',ids);self.assertNotIn('DAT-V01.05',ids)
 def test_exact_criterion(self):
  for item in self.project()[0]['criterios']:self.assertEqual(item['criterio_fuente'],ROWS[item['obligacion_id'].split('::')[0]])
 def test_source_tamper(self):self.sources[C]+=b'\n';self.bad('RUBRICA_FUENTE_HASH')
 def test_binding_missing(self):self.r['bindings'].pop(next(iter(self.r['bindings'])));self.bad('BINDING_COBERTURA')
 def test_wrong_judge(self):self.r['bindings'][next(iter(self.r['bindings']))]['juez']='OTRO';self.bad('BINDING_JUEZ_INCOMPATIBLE')
 def test_wrong_criterion(self):self.r['bindings'][next(iter(self.r['bindings']))]['criterio_id']='DAT-M01.99';self.bad('BINDING_CRITERIO_INEXISTENTE')
 def test_wrong_dimension_declared(self):
  raw=json.loads(self.r['raw_selection']);b=raw['asignaciones'][0]['cobertura'][0];b['dimension']='Modelado' if b['dimension']!='Modelado' else 'Integridad';self.r['raw_selection']=json.dumps(raw);self.bad('BINDING_DIMENSION_INCOMPATIBLE')
 def test_wrong_source(self):self.r['bindings'][next(iter(self.r['bindings']))]['fuente_ref']='fake#DAT-M01.01';self.bad('BINDING_FUENTE_INCOMPATIBLE')
 def test_wrong_facet(self):self.r['bindings'][next(iter(self.r['bindings']))]['faceta']='Ignorar seguridad';self.bad('BINDING_FACETA_INCOMPATIBLE')
 def test_invented_binding(self):self.r['bindings']['X']=copy.deepcopy(next(iter(self.r['bindings'].values())));self.bad('BINDING_COBERTURA')
 def test_scope_changed(self):
  self.r['contexto']['candidato']['head']='new'
  with self.assertRaisesRegex(StageError,'^ETAPAS_RESULTADO$'):self.project()
 def test_scope_single_qa(self):r=run(4606);self.assertEqual(r['plan']['etapas'],['CONSTRUCCION']);self.assertEqual(len(r['proyeccion'][0]['criterios']),8)
 def test_scope_single_node(self):r=run(4666);self.assertEqual(r['plan']['etapas'],['CONSTRUCCION']);self.assertEqual(len(r['proyeccion'][0]['criterios']),11)
 def test_projection_not_effect(self):self.assertFalse(self.project()[0]['autoridad_ejecucion'])
if __name__=='__main__':unittest.main()
