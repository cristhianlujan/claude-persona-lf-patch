import copy
import unittest
import lf_revision_previa_reglas as rev
import lf_reglas_siguiente_paso as sig

CASO={"regla":"X-1","ficha_propuesta":{"descripcion":"Si se cumple X, hacer Y.","puntos":["P1"],"condicion":{"hecho":"X"}},
      "texto_publicado":"Si se cumple X, hacer Y.","pruebas":[{"entrada":{"X":True},"esperado":True}],
      "cobertura":[{"punto":"P1","hecho":"X","cita_literal":"Si se cumple X"}]}

class TestRevision(unittest.TestCase):
    def test_lista(self):
        self.assertEqual(rev.revisar(CASO)["estado"],"LISTA")
    def test_todos_los_fallos(self):
        r=copy.deepcopy(CASO)
        r["cobertura"]=[];r["pruebas"]=[];r["texto_publicado"]="No perder Z"
        out=rev.revisar(r)
        self.assertEqual(out["estado"],"CORREGIR")
        self.assertEqual({x["codigo"] for x in out["hallazgos"]},{"PUNTO_SIN_HECHO","HECHO_SIN_PRUEBA_PROPIA","TEXTO_PUBLICADO_PERDIDO"})
    def test_hecho_no_aislado(self):
        self.assertFalse(rev.propia([{"entrada":{"X":True,"Y":True},"esperado":True}],"X"))

class TestSiguiente(unittest.TestCase):
    def setUp(self):
        self.r={"regla":"X-1","version":1,"hash_anterior":"a"*64,"expected_hash":"b"*64,"estado":"CANDIDATA","publicada":True}
    def test_pin_faltante(self):
        self.r.pop("expected_hash")
        self.assertEqual(sig.preparar("saly",self.r)["siguiente"],"RELEER")
    def test_juicio_viejo(self):
        self.r.update(veredicto="PASS",hash_evaluado="a"*64)
        self.assertEqual(sig.preparar("saly",self.r)["siguiente"],"REVISAR_Y_JUZGAR")
    def test_promover_exige_autorizacion(self):
        self.r.update(veredicto="PASS",hash_evaluado="b"*64,perfil_aprobador="P",perfil_ejecucion="E")
        self.assertEqual(sig.preparar("saly",self.r)["siguiente"],"AUTORIZAR_PROMOCION")
    def test_descartar_y_proponer(self):
        self.r.update(veredicto="DEVOLVER",hash_evaluado="b"*64,propuesta={"titulo":"X"},revision_previa="LISTA",motivo_descarte="Corregir la regla",autoridad="A")
        out=sig.preparar("saly",self.r)
        self.assertEqual([x["op"] for x in out["issue"]["reglas"]],["descartar","proponer"])
        self.assertEqual(out["issue"]["reglas"][1]["payload"]["hash_anterior"],"a"*64)

if __name__=="__main__":
    unittest.main()
