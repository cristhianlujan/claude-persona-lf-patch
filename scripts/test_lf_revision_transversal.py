"""Integración del candidato #8602 con revisión transversal. Solo datos ficticios."""
import copy
import unittest
from unittest.mock import Mock

import lf_revision_previa_reglas as revision


def muestra(instancia="saly"):
    identidad = dict(instancia=instancia, familia="ZZ_FAMILIA", autoridad="ZZ_FUENTE")
    ficha = dict(**identidad, descripcion="Registrar la solicitud.", puntos=["P"],
                 condicion={"op": "<", "izq": {"hecho": "cantidad"}, "der": {"param": "ZZ.MAX"}})
    regla = dict(regla="R", ficha_propuesta=ficha, texto_publicado="Registrar la solicitud.",
                 cobertura=[dict(punto="P", hecho="cantidad", cita_literal="solicitud")],
                 pruebas=[dict(entrada={"cantidad": 1}, esperado=True)])
    trans = dict(instancia=instancia, alcance_ref="fixture/objeto", obligaciones_ids=["O"],
                 familias=[dict(instancia=i, codigo="ZZ_FAMILIA", estado="EN_FORMACION",
                                 fuente_ref=f"fixture/{i}") for i in ("lf_ops", "saly", "plataforma")],
                 dimensiones={d: dict(disposition="APPLICABLE_DUE", fundamento_ref="fixture/" + d,
                                      obligaciones_ids=["O"]) for d in revision.DIMENSIONES},
                 productores={"cantidad": "fixture/productor"}, parametros={"ZZ.MAX": "fixture/max"})
    obligacion = dict(**identidad, id="O", regla="R", punto="P", fuente_ref="fixture/1",
                      responsable="fixture/responsable", fundamento_ref="fixture/inventario",
                      when_due_semantic="Al registrar", disposition="APPLICABLE_DUE",
                      casos_requeridos=[], evidencias=[])
    for n, tipo in enumerate(("NORMAL", "CONTRARIO", "LIMITE", "CONCURRENCIA", "EXCEPCION")):
        obligacion["casos_requeridos"].append(
            dict(id=tipo, tipo=tipo, origen_ref="fixture/" + tipo, evidencia_requerida="PLAN"))
        entrada = dict(estado_inicial="pendiente", accion="registrar", hechos={"cantidad": n + 1})
        if tipo == "LIMITE":
            entrada["instante"] = "2026-01-01T00:00:00Z"
        if tipo == "CONCURRENCIA":
            entrada["operaciones"] = [
                dict(id=actor, inicio="2026-01-01T00:00:00Z", fin="2026-01-01T00:01:00Z")
                for actor in ("a", "b")]
        if tipo == "EXCEPCION":
            entrada["excepcion"] = "cancelada"
        esperado = (dict(estado_final="aceptada", efecto="registrar") if tipo == "NORMAL"
                    else dict(estado_final="rechazada", efecto="devolver"))
        obligacion["evidencias"].append(
            dict(caso=tipo, entrada=entrada, esperado=esperado, ref="fixture/" + tipo, estado="PLAN"))
    return dict(negocio=instancia, reglas=[regla],
                revision_integral=dict(contexto_ref="fixture/contexto", inventario_ref="fixture/inventario",
                                       obligaciones=[obligacion], transversal=trans))


class Transversal(unittest.TestCase):
    def setUp(self):
        self.datos = muestra()
        self.rev = self.datos["revision_integral"]
        self.trans = self.rev["transversal"]
        self.ob = self.rev["obligaciones"][0]
        self.ev = self.ob["evidencias"]

    def revisar(self, verificar=None):
        return revision.ejecutar(self.datos, validar_evidencia=verificar)["revision_integral"]

    def exigir(self, *codigos, verificar=None):
        salida = self.revisar(verificar)
        self.assertEqual(salida["estado"], "CORREGIR")
        self.assertEqual(salida["validation_report"]["verdict"], "FAIL")
        self.assertTrue(all(h["corregir"] for h in salida["hallazgos"]))
        encontrados = {h["codigo"] for h in salida["hallazgos"]}
        self.assertFalse(set(codigos) - encontrados, salida["hallazgos"])

    def test_plan_no_es_juicio_ni_recibo_y_preserva_entrada(self):
        for negocio in ("plataforma", "saly", "lf_ops"):
            with self.subTest(negocio=negocio):
                self.datos = muestra(negocio)
                previo = copy.deepcopy(self.datos)
                verificador = Mock()
                salida = self.revisar(verificador)
                self.assertEqual(salida["estado"], "REVISION_SEMANTICA_PENDIENTE")
                self.assertEqual(salida["validation_report"]["verdict"], "PASS")
                self.assertEqual(self.datos, previo)
                verificador.assert_not_called()

    def test_rechazar_autoridad_homonima_y_acumular_brechas(self):
        self.ob["instancia"] = "lf_ops"
        self.trans["obligaciones_ids"].append("omitida")
        del self.trans["dimensiones"]["temporalidad"]
        self.trans["productores"].clear()
        self.trans["parametros"].clear()
        self.exigir("OBLIGACION_SIN_ORIGEN", "AUTORIDAD_DIVERGENTE", "INVENTARIO_DIVERGENTE",
                    "DIMENSION_SIN_RESPALDO", "PRODUCTOR_AUSENTE", "PARAMETRO_AUSENTE")

    def test_descartar_retirada_sin_perder_familia_de_plataforma(self):
        self.trans["familias"][1]["estado"] = "RETIRADA"
        self.exigir("FAMILIA_INVALIDA", "OBLIGACION_SIN_ORIGEN")
        self.trans["familias"].pop(1)
        self.ob["instancia"] = "plataforma"
        self.datos["reglas"][0]["ficha_propuesta"]["instancia"] = "plataforma"
        self.assertEqual(self.revisar()["validation_report"]["verdict"], "PASS")

    def test_booleanos_solos_no_demuestran_comportamiento(self):
        for e in self.ev:
            e.update(entrada={"cantidad": True}, esperado=False)
        self.exigir("CONDUCTA_NO_OBSERVABLE", "SIN_CONTRASTE", "HECHO_SIN_CONDUCTA",
                    "INSTANTE_INVALIDO", "SIN_SOLAPAMIENTO", "EXCEPCION_AUSENTE")

    def test_contradiccion_y_dimensiones_sin_sustento(self):
        self.ev[1]["entrada"] = self.ev[0]["entrada"]
        self.ev[2]["entrada"]["instante"] = "2026-01-01T00:00:00"
        self.ev[3]["entrada"]["operaciones"][1]["inicio"] = "2026-01-01T00:01:00Z"
        self.ob["casos_requeridos"].pop()
        self.exigir("EXPECTATIVAS_CONTRADICTORIAS", "INSTANTE_INVALIDO", "SIN_SOLAPAMIENTO",
                    "CONDUCTA_FALTANTE", "INTEGRAL_EVIDENCIA_SIN_CASO")

    def test_mantener_obligacion_diferida_y_exigir_fundamento(self):
        otra = dict(self.ob, id="D", disposition="NOT_DUE", casos_requeridos=[], evidencias=[])
        self.rev["obligaciones"].append(otra)
        self.trans["obligaciones_ids"].append("D")
        salida = self.revisar()
        self.assertEqual(salida["diferidas"], ["D"])
        self.assertEqual(salida["validation_report"]["verdict"], "PASS")
        otra["fundamento_ref"] = ""
        self.exigir("INTEGRAL_OBLIGACION_SIN_RESPALDO")

    def test_fallar_cerrado_sin_aceptar_etiqueta_g05_local(self):
        e = self.ev[0]
        e.update(estado="EJECUTADA", observado=e["esperado"],
                 payload={"schema_version": "fixture", "g05": "PASS"})
        self.exigir("G05_SIN_VINCULO")
        for resultado in (None, "PASS", {}, []):
            self.exigir("G05_EVIDENCIA_INVALIDA", verificar=Mock(return_value=resultado))
        fallo = Mock(side_effect=RuntimeError("contenido privado"))
        self.exigir("G05_EVIDENCIA_INVALIDA", verificar=fallo)
        self.assertNotIn("contenido privado", str(self.revisar(fallo)))
        verificador = Mock(return_value=True)
        self.assertEqual(self.revisar(verificador)["validation_report"]["verdict"], "PASS")
        sobre = verificador.call_args.args[0]
        self.assertEqual(sobre["regla"], "R")
        self.assertEqual(sobre["alcance_ref"], "fixture/objeto")
        self.assertEqual(sobre["evidencia"], e)
        e["observado"] = self.ev[1]["esperado"]
        self.exigir("INTEGRAL_RESULTADO_DIVERGENTE", verificar=verificador)

    def test_etiqueta_plan_no_puede_aportar_observaciones(self):
        self.ev[1]["observado"] = self.ev[1]["esperado"]
        self.exigir("PLAN_CON_OBSERVACION")
        self.assertEqual(self.revisar()["casos_declarados"], {"PLAN": 5, "EJECUTADA": 0})

    def test_no_ocultar_regla_duplicada_ni_entrada_malformada(self):
        self.datos["reglas"] += [self.datos["reglas"][0], None]
        self.trans["familias"].append({"codigo": [], "instancia": "saly"})
        self.trans["dimensiones"]["hechos"]["obligaciones_ids"] = [[]]
        self.ob["evidencias"].append({"caso": []})
        self.exigir("REGLA_AMBIGUA", "IDS_INVALIDOS", "FAMILIA_INVALIDA",
                    "INTEGRAL_EVIDENCIA_SIN_CASO", "ENTRADA_INCOMPLETA")

    def test_extension_optativa_sin_exigir_campos_nuevos_al_consumidor_anterior(self):
        del self.rev["transversal"]
        self.ev[0].update(entrada={"cantidad": 1}, esperado=True)
        salida = self.revisar()
        self.assertNotIn("validation_report", salida)
        self.assertEqual(salida["estado"], "REVISION_SEMANTICA_PENDIENTE")


if __name__ == "__main__":
    unittest.main()
