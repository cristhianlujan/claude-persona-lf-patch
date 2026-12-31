"""Integración sin red. Las lecturas son simuladas, sin autoridad de efecto."""
import sys
from pathlib import Path
import unittest
from unittest.mock import Mock

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[2] / "scripts"),
                str(HERE.parent / "transversal_assets/capability_selector")]
try:
    from entrada_integral_reglas import entrada, revisar_lote, huella
    from test_lf_revision_transversal import muestra
    from test_interface_catalog_v1 import provider, NEED, CTX
finally:
    del sys.path[:3]


class Entrada(unittest.TestCase):
    def setUp(self):
        self.a = dict(tipo="MODULE", instancia="lf_ops", codigo="M", execution_id="E1",
                      alcance_ref="fixture/objeto", sha256="a" * 64)
        self.e = dict(negocio="lf_ops", regla="R", version=1, hash="c"*64,
                      fuente_ref="fixture/fuente", familia="ZZ_FAMILIA")
        self.calls = []
        self.proveedor = dict(
            leer_objeto=lambda a: self.calls.append("objeto") or a,
            leer_dependencias=lambda a: self.calls.append("aristas") or [],
            leer_resultados=self.lote,
            requisito=NEED, lectura_selector=dict(schema_version="LF_CAPABILITY_INTERFACE_SOURCE_V1",
                context=dict(CTX, mode="PINNED"), state="PRESENT",
                records=[provider("C", mode="PINNED")], historical_references=[]),
            validar_vinculo=lambda *args: self.calls.append("binding") or True)

    def lote(self, base):
        self.calls.append("lote")
        return dict(execution_id="E1", entrada_sha256=huella(base),
                    motores={k: [self.e] for k in ("grafo", "familias", "contratos", "metadatos")},
                    anterior=dict(negocio="lf_ops", modulo="M", versiones=[dict(self.e, familia="OLD")]),
                    actual=dict(negocio="lf_ops", modulo="M", vigentes=[self.e]))

    def test_ambitos_y_orden(self):
        for tipo in ("MODULE", "PROCESS", "FLOW", "API", "SCREEN"):
            with self.subTest(tipo=tipo):
                self.calls.clear()
                a = dict(self.a, tipo=tipo)
                if tipo == "SCREEN":
                    a.update(run_id=1, pantalla_id=2)
                vigente = Mock(return_value=True)
                res = revisar_lote(a, muestra("lf_ops"), vigencia_pantalla=vigente, **self.proveedor)
                self.assertEqual(res["validation_report"]["verdict"], "PASS", res["validation_report"])
                self.assertEqual(self.calls, ["objeto", "aristas", "binding", "lote"])
                self.assertEqual(vigente.call_count, int(tipo == "SCREEN"))
                self.assertEqual(len(res["descubrimiento"]["union"]), 1)
                self.assertEqual(res["siguiente"], "REVISION_SEMANTICA_PENDIENTE")
                self.assertFalse(res["effect_authority"])
                if tipo == "MODULE":
                    self.assertEqual(res["incremental"]["rehacer"], ["R"])

    def test_no_trasladar_run_de_pantalla(self):
        for tipo in ("MODULE", "API", "FLOW", "PROCESS"):
            res = revisar_lote(dict(self.a, tipo=tipo, run_id=42), muestra("lf_ops"), **self.proveedor)
            self.assertEqual(res["siguiente"], "CORREGIR")
            self.assertEqual(self.calls, [])

    def test_rechazar_pantalla_caduca_y_api_sin_pin(self):
        for a in (dict(self.a, tipo="SCREEN", run_id=5, pantalla_id=11),
                  dict(self.a, tipo="API", sha256=None)):
            deps = Mock()
            r = entrada(a, leer_objeto=dict, leer_dependencias=deps, vigencia_pantalla=lambda _: False)
            self.assertEqual(r["validation_report"]["verdict"], "FAIL")
            deps.assert_not_called()

    def test_no_expandir_arista_o_selector_ajeno(self):
        for clave, valor in (("leer_dependencias", lambda _: [{"execution_id":"OTRA"}]),
                             ("lectura_selector", {}), ("validar_vinculo", lambda *_: False)):
            self.calls.clear()
            r = revisar_lote(self.a, muestra("lf_ops"), **dict(self.proveedor, **{clave:valor}))
            self.assertNotIn("lote", self.calls)
            self.assertEqual(r["siguiente"], "CORREGIR")

    def test_mutacion_de_fuentes_y_revision_independiente(self):
        self.proveedor["leer_resultados"] = lambda b: dict(self.lote(b), entrada_sha256="d"*64)
        datos = muestra("lf_ops")
        datos["reglas"][0]["pruebas"] = []
        r = revisar_lote(self.a, datos, **self.proveedor)
        errores = {x["code"] for x in r["validation_report"]["failures"]}
        self.assertTrue({"LOTE_AJENO", "HECHO_SIN_PRUEBA_PROPIA"} <= errores, errores)


    def test_contraste_solo_tras_recibo_de_etapa(self):
        def semantica(a, pines):
            return dict(execution_id=a["execution_id"], entrada_sha256=huella(pines),
                        fuente_ref="fixture/analisis", hallazgos=[dict(self.e, regla="Z")])
        leer = Mock(side_effect=semantica)
        for ok in (False, True):
            r = revisar_lote(self.a, muestra("lf_ops"), validar_etapa=lambda *_: ok,
                             leer_semantica=leer, **self.proveedor)
            self.assertEqual(leer.call_count, int(ok))
        self.assertEqual(len(r["contraste"]["union"]), 2)
        self.assertEqual(r["siguiente"], "RECONCILIAR_ANTES_DEL_JUEZ")
        self.assertTrue(all(x["aplicabilidad"] == "PENDIENTE" for x in r["contraste"]["candidatos"]))

    def test_error_privado_no_se_serializa(self):
        self.proveedor["leer_objeto"] = Mock(side_effect=RuntimeError("texto reservado"))
        r = revisar_lote(self.a, muestra("lf_ops"), **self.proveedor)
        self.assertEqual(r["siguiente"], "CORREGIR")
        self.assertNotIn("texto reservado", str(r))

    def test_hallazgo_sin_correspondencia(self):
        self.e["regla"] = "OTRA"
        r = revisar_lote(self.a, muestra("lf_ops"), **self.proveedor)
        self.assertIn("OBLIGACION_SIN_HALLAZGO", {x["code"] for x in r["validation_report"]["failures"]})


if __name__ == "__main__":
    unittest.main()
