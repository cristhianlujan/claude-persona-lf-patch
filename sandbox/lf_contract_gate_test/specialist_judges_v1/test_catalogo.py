import copy
import unittest
from catalogo import catalogo, digest

D = {'schema_version':'LF_JUDGE_DESCRIPTOR_V1','proposito':'Evaluar integridad de datos','especialidad':'DATOS','activacion':['DDL','RLS'],'exclusion':['Estética visual'],'dimensiones':['Seguridad','Integridad'],'evidencia_requerida':['DDL','Pruebas']}
R = {'codigo':'QA_DATOS','version':1,'tipo':'ESPECIALIZADO','estado':'VIGENTE','descriptor':D,'descriptor_hash':digest(D),'fuente_ref':'fixture:datos','fuente_revision':'rev1','fuente_hash':'a'*64}
F = {'fixture:datos':{'revision':'rev1','hash':'a'*64,'vigente':True,'contrato_disponible':True}}

class CatalogoTest(unittest.TestCase):
    def setUp(self): self.r,self.f=copy.deepcopy(R),copy.deepcopy(F)
    def reason(self, expected): self.assertEqual(catalogo([self.r],self.f)['excluidos'][0]['motivo'],expected)
    def test_valido(self): self.assertEqual(len(catalogo([self.r],self.f)['candidatos']),1)
    def test_no_seleccion(self):
        x=catalogo([self.r],self.f); self.assertFalse(x['seleccion_semantica_realizada']); self.assertFalse(x['autoridad_ejecucion'])
    def test_operativo(self): self.r['tipo']='OPERATIVO'; self.reason('NO_ESPECIALIZADO')
    def test_candidato(self): self.r['estado']='CANDIDATA'; self.reason('NO_VIGENTE')
    def test_hash_descriptor(self): self.r['descriptor']['proposito']='alterado'; self.reason('DESCRIPTOR_INVALIDO')
    def test_senales_vacias(self):
        self.r['descriptor']['activacion']=[]; self.r['descriptor_hash']=digest(self.r['descriptor']); self.reason('DESCRIPTOR_INVALIDO')
    def test_fuente_ausente(self): self.f={}; self.reason('FUENTE_NO_VERIFICADA')
    def test_revision(self): self.f['fixture:datos']['revision']='rev2'; self.reason('FUENTE_DESACTUALIZADA')
    def test_hash_fuente(self): self.f['fixture:datos']['hash']='b'*64; self.reason('FUENTE_DESACTUALIZADA')
    def test_contrato(self): self.f['fixture:datos']['contrato_disponible']=False; self.reason('CONTRATO_NO_ELEGIBLE')
    def test_vigencia_fuente(self): self.f['fixture:datos']['vigente']=False; self.reason('CONTRATO_NO_ELEGIBLE')
    def test_doble_vigencia(self):
        r2=copy.deepcopy(self.r); r2['version']=2; x=catalogo([self.r,r2],self.f); self.assertFalse(x['candidatos']); self.assertEqual([e['motivo'] for e in x['excluidos']],['IDENTIDAD_AMBIGUA']*2)
    def test_duplicado(self): self.assertFalse(catalogo([self.r,self.r],self.f)['candidatos'])
    def test_orden(self):
        r2=copy.deepcopy(self.r); r2['codigo']='QA_OTRO'; self.assertEqual(catalogo([self.r,r2],self.f),catalogo([r2,self.r],self.f))
    def test_copia(self):
        x=catalogo([self.r],self.f); x['candidatos'][0]['descriptor']['activacion'].append('otro'); self.assertEqual(self.r,R)
    def test_vacio(self): self.assertEqual(catalogo([], {})['candidatos'],[])
    def test_identidad(self): self.r['version']=True; self.reason('IDENTIDAD_INVALIDA')

if __name__=='__main__': unittest.main(verbosity=2)
