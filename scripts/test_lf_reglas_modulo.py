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


# Transfer cases: unrelated fictional modules in both supported business schemas.
def transferencia(negocio):
    if negocio == "saly":
        regla = {"regla":"F-SALDO","ficha_propuesta":{"descripcion":"Conciliar una sola vez cada lote.","puntos":["P1"],"condicion":{"hecho":"conciliado"}},"texto_publicado":"Conciliar una sola vez cada lote.","pruebas":[{"entrada":{"conciliado":True},"esperado":True}],"cobertura":[{"punto":"P1","hecho":"conciliado","cita_literal":"Conciliar una sola vez"}]}
        entrada = {"eventos":[{"lote":"X"},{"lote":"X"}]}
        esperado = {"conciliaciones":1}
    else:
        regla = {"regla":"F-LIMITE","ficha_propuesta":{"descripcion":"Rechazar una oferta después del límite.","puntos":["P1"],"condicion":{"hecho":"fuera"}},"texto_publicado":"Rechazar una oferta después del límite.","pruebas":[{"entrada":{"fuera":True},"esperado":True}],"cobertura":[{"punto":"P1","hecho":"fuera","cita_literal":"Rechazar una oferta"}]}
        entrada = {"eventos":[{"instante":1},{"instante":2}],"limite":1}
        esperado = {"segunda_operacion":"RECHAZADA"}
    obligacion = {"id":"O1","fuente_ref":"fixture:obligacion","fundamento_ref":"fixture:alcance","responsable":"Producto","when_due_semantic":"al procesar el segundo evento","disposition":"APPLICABLE_DUE","regla":regla["regla"],"punto":"P1","casos_requeridos":[{"id":"C1","origen_ref":"fixture:riesgo","evidencia_requerida":"EJECUTADA"}],"evidencias":[{"caso":"C1","ref":"fixture:ejecucion","estado":"EJECUTADA","entrada":entrada,"esperado":esperado,"observado":copy.deepcopy(esperado)}]}
    return {"negocio":negocio,"reglas":[regla],"revision_integral":{"contexto_ref":"fixture:contexto","inventario_ref":"fixture:inventario","obligaciones":[obligacion]}}

class TestIntegral(unittest.TestCase):
    def informe(self, datos):
        out = rev.ejecutar(datos)
        return out, {x["codigo"] for x in out["revision_integral"]["hallazgos"]}

    def test_legacy_inalterado(self):
        self.assertEqual(rev.ejecutar({"negocio":"saly","reglas":[CASO]}),
                         {"negocio":"saly","reglas":[rev.revisar(CASO)]})

    def test_transferencia_dos_negocios_sin_certificar(self):
        for negocio in ("saly","lf_ops"):
            with self.subTest(negocio=negocio):
                out, codigos = self.informe(transferencia(negocio))
                self.assertEqual(codigos,set())
                self.assertEqual(out["revision_integral"]["estado"],"REVISION_SEMANTICA_PENDIENTE")
                self.assertEqual(out["reglas"][0]["estado"],"LISTA")

    def test_caso_contraejemplo_diverge_en_ambos(self):
        for negocio in ("saly","lf_ops"):
            with self.subTest(negocio=negocio):
                d=transferencia(negocio)
                d["revision_integral"]["obligaciones"][0]["evidencias"][0]["observado"]={"efecto":"INCORRECTO"}
                out,codigos=self.informe(d)
                self.assertIn("INTEGRAL_RESULTADO_DIVERGENTE",codigos)
                self.assertEqual(out["reglas"][0]["estado"],"LISTA")
                self.assertEqual(out["revision_integral"]["estado"],"CORREGIR")

    def test_plan_no_acredita_ejecucion(self):
        d=transferencia("saly"); o=d["revision_integral"]["obligaciones"][0]
        o["evidencias"][0]["estado"]="PLAN"; o["evidencias"][0].pop("observado")
        _,codigos=self.informe(d); self.assertIn("INTEGRAL_CASO_SIN_EJECUCION",codigos)
        o["casos_requeridos"][0]["evidencia_requerida"]="PLAN"
        out,codigos=self.informe(d); self.assertEqual(codigos,set())
        self.assertEqual(out["revision_integral"]["estado"],"REVISION_SEMANTICA_PENDIENTE")

    def test_no_exigible_en_el_momento(self):
        d=transferencia("lf_ops"); o=d["revision_integral"]["obligaciones"][0]
        o["disposition"]="NOT_DUE"; o.pop("casos_requeridos"); o.pop("evidencias")
        _,codigos=self.informe(d); self.assertEqual(codigos,set())
        o.pop("fundamento_ref")
        _,codigos=self.informe(d); self.assertIn("INTEGRAL_OBLIGACION_SIN_RESPALDO",codigos)

    def test_todos_hallazgos_incluso_con_regla_lista(self):
        d=transferencia("saly"); r=d["revision_integral"]; o=r["obligaciones"][0]
        r.pop("contexto_ref"); o["punto"]="OTRO"; o["evidencias"]=[]
        r["obligaciones"].append({"id":"O2"})
        out,codigos=self.informe(d)
        self.assertEqual(out["reglas"][0]["estado"],"LISTA")
        self.assertTrue({"INTEGRAL_FUENTE_AUSENTE","INTEGRAL_OBLIGACION_SIN_COBERTURA","INTEGRAL_EVIDENCIA_NO_UNIVOCA","INTEGRAL_APLICABILIDAD_NO_RESUELTA","INTEGRAL_OBLIGACION_SIN_RESPALDO"} <= codigos)

    def test_inventario_vacio_no_acredita(self):
        d=transferencia("saly"); d["revision_integral"]["obligaciones"]=[]
        _,codigos=self.informe(d); self.assertIn("INTEGRAL_OBLIGACIONES_AUSENTES",codigos)

    def test_caso_no_determinado_y_evidencia_no_vinculada(self):
        d=transferencia("saly"); o=d["revision_integral"]["obligaciones"][0]
        o["casos_requeridos"]=[]
        _,codigos=self.informe(d)
        self.assertTrue({"INTEGRAL_CASOS_NO_DETERMINADOS","INTEGRAL_EVIDENCIA_SIN_CASO"} <= codigos)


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
