"""Compatibilidad aislada de inventarios y consolidación. Solo datos inventados."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "runtime"))
from descubrimiento import consolidar
from entregar import incremental


def fila(regla="X", negocio="lf_ops", **extra):
    return {"regla": regla, "negocio": negocio, "version": 1, "hash": "a" * 64,
            "fuente_ref": "fixture/1", **extra}


class Complementariedad(unittest.TestCase):
    def test_sin_otorgar_aplicabilidad_y_sin_mezclar_negocios(self):
        lf, saly, plataforma = (fila(negocio=n) for n in ("lf_ops", "saly", "plataforma"))
        resultado = consolidar({"familias": [lf, saly], "contratos": [lf, plataforma],
                                "semantica": [dict(lf, aplicabilidad="APLICA")]})
        self.assertEqual(resultado["validation_report"]["verdict"], "PASS")
        self.assertEqual(len(resultado["union"]), 3)
        self.assertEqual([p["negocio"] for p in resultado["interseccion"]], ["lf_ops"])
        self.assertEqual(resultado["exclusivos"]["familias"], resultado["diferencias"]["familias"]["contratos"])
        self.assertEqual(resultado["exclusivos"]["contratos"][0]["negocio"], "plataforma")
        self.assertEqual(len(resultado["candidatos"][0]["hallazgos"]), 3)
        self.assertTrue(all(c["aplicabilidad"] == "PENDIENTE" for c in resultado["candidatos"]))
        self.assertEqual(resultado["metricas"]["estado"], "SIN_MEDIR")
        self.assertIsNone(resultado["metricas"]["tokens_motores"])

    def test_multiplicidad_por_fila_y_cambio_de_lote(self):
        motor = [fila(), fila(fuente_ref="fixture/2"), fila(), fila(tipo="otra")]
        a = consolidar({"grafo": iter(motor)}, tamano_lote=1)
        b = consolidar({"grafo": reversed(motor)}, tamano_lote=3)
        self.assertEqual(a["candidatos"], b["candidatos"])
        self.assertEqual([a["metricas"]["lotes"]["grafo"], b["metricas"]["lotes"]["grafo"]], [4, 2])
        self.assertEqual(sorted(h["cantidad"] for h in a["candidatos"][0]["hallazgos"]), [1, 1, 2])

    def test_referencia_independiente_con_motor_sin_resultados(self):
        out = consolidar({"a": [fila("A"), fila("B")], "b": [fila("B"), fila("C")], "c": []},
                         referencia=[fila("B"), fila("C"), fila("D")])
        self.assertEqual(out["interseccion"], [])
        self.assertEqual(out["metricas"]["union"], {"aciertos": 2, "omisiones": 1, "falsos_positivos": 1})
        self.assertEqual(out["metricas"]["por_motor"]["c"]["omisiones"], 3)
        self.assertEqual(out["metricas"]["por_motor"]["b"]["falsos_positivos"], 0)

    def test_interrupcion_multiples_errores_y_versiones_incompatibles(self):
        def interrumpido():
            yield fila()
            raise OSError("datos que no deben salir en el informe")
        out = consolidar({"a": interrumpido(), "b": [fila(version=2), fila(hash="", version=True)],
                          "c": [fila("Y")]}, referencia=[fila()])
        self.assertEqual(len(out["union"]), 3)
        self.assertEqual(len(out["por_motor"]["a"]), 1)
        self.assertEqual(out["metricas"]["estado"], "SIN_MEDIR")
        self.assertCountEqual([f["code"] for f in out["validation_report"]["failures"]],
                              ["LECTURA_INCOMPLETA", "CAMPO_INVALIDO", "CAMPO_INVALIDO", "PINES_CONTRADICTORIOS"])
        self.assertNotIn("no deben salir", str(out))

    def test_referencia_mal_formada_no_mide(self):
        out = consolidar({"a": [fila()]}, referencia=[fila(), fila(version=2)])
        self.assertEqual(out["validation_report"]["verdict"], "FAIL")
        self.assertIsNone(out["metricas"]["union"])
        self.assertEqual(consolidar({}, tamano_lote=False)["validation_report"]["failure_count"], 2)


class AmpliacionIncremental(unittest.TestCase):
    def comparar(self, antes, ahora, **opciones):
        contexto = {"negocio": "lf_ops", "modulo": "ZZ"}
        return incremental(dict(contexto, vigentes=ahora), dict(contexto, versiones=antes), **opciones)

    def test_alta_sola_conserva_contrato_historico_y_activa_nuevo(self):
        antigua = self.comparar([fila()], [fila(), fila("Z")])
        self.assertNotIn("cambios_por_regla", antigua)
        self.assertEqual(antigua["estado"], "AL_DIA")
        nueva = self.comparar([fila()], [fila(), fila("Z")], ampliado=True)
        self.assertEqual(nueva["estado"], "ACTUALIZAR")
        self.assertEqual(nueva["cambios_por_regla"], {"Z": ["alta"]})

    def test_reorden_no_invalida_y_cambio_de_arista_y_procedencia_si(self):
        p = fila(relaciones=[{"tipo": "A"}, {"tipo": "B"}], procedencia=["r1", "r2"], familia="F")
        q = dict(p, relaciones=p["relaciones"][::-1], procedencia=p["procedencia"][::-1])
        self.assertEqual(self.comparar([p], [q])["igual"], ["X"])
        q.update(relaciones=[{"tipo": "A"}], procedencia=["r2"], familia="G")
        delta = self.comparar([p], [q])
        self.assertEqual(delta["rehacer"], ["X"])
        self.assertEqual(delta["cambios_por_regla"]["X"], ["familia", "relaciones", "procedencia"])

    def test_sin_base_no_promete_equivalencia(self):
        d = self.comparar([fila()], [fila(procedencia=["p"])])
        self.assertEqual(d["revisar"], ["X"])
        self.assertEqual(d["cambios_por_regla"], {"X": ["sin_comparar:procedencia"]})

    def test_conflicto_previo_en_procedencia_y_duplicado_actual(self):
        with self.assertRaises(ValueError):
            self.comparar([fila(fuentes=["a"]), fila(fuentes=["b"])], [fila()])
        with self.assertRaises(ValueError):
            self.comparar([fila()], [fila(), fila(version=2)])


if __name__ == "__main__":
    unittest.main()
