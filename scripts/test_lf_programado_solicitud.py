import importlib.util
import json
import pathlib
import unittest

RUTA = pathlib.Path(__file__).with_name("lf_programado_solicitud.py")
spec = importlib.util.spec_from_file_location("lf_programado_solicitud", RUTA)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


def lista(*filas, negocio="saly"):
    return {"negocio": negocio, "reglas": [{"regla": r, "version": v, "hash": str(v) * 64, "nodos": n} for r, v, n in filas]}


def hechos(antes, ahora):
    salida = mod.solicitudes(antes, ahora, "a" * 40, "despliegue 1", "2026-12-24T10:00:00-05:00")
    return [(f["regla"], f["expected_version"], f["payload"]["evento"], f["payload"]["nodos"]) for s in salida for f in s["reglas"]]


def fila(regla, estado, **mas):
    return {"regla": regla, "version": 1, "hash": "1" * 64, "nodos": ["A"], "estado": estado,
            "donde": "src/a.ts", "prueba": "prueba a", "falta": "servidor", **mas}


def aviso(*filas, **mas):
    return {"negocio": "saly", "entorno": "PRUEBAS", "repositorio": "a/b", "revision": "a" * 40, "evidencia_ref": "revisión 1",
            "ocurrido_en": "2026-12-24T10:00:00-05:00", "reglas": list(filas), **mas}


class Solicitud(unittest.TestCase):
    def test_primera_vez_anota_todo(self):
        self.assertEqual(hechos(None, lista(("R-1", 1, ["A", "B"]))), [("R-1", 1, "PROGRAMADA", ["A", "B"])])

    def test_sin_cambios_no_anota(self):
        self.assertEqual(hechos(lista(("R-1", 1, ["A"])), lista(("R-1", 1, ["A"]))), [])

    def test_solo_la_diferencia(self):
        antes = lista(("R-1", 1, ["A"]), ("R-2", 3, ["A"]), ("R-3", 1, ["A", "B"]))
        ahora = lista(("R-1", 2, ["A"]), ("R-2", 2, ["A"]), ("R-3", 1, ["A"]))
        self.assertEqual(hechos(antes, ahora), [("R-1", 2, "PROGRAMADA", ["A"]), ("R-2", 2, "VUELTA_ATRAS", ["A"]), ("R-3", 1, "RETIRADA", ["B"])])

    def test_todos_los_motivos(self):
        mala = {"negocio": "otro", "reglas": [{"regla": "r", "version": 0, "hash": "x", "nodos": []}]}
        with self.assertRaises(ValueError) as e:
            hechos(None, mala)
        for motivo in ("negocio", "código", "version", "hash", "lugar"):
            self.assertIn(motivo, str(e.exception))

    def test_regla_repetida(self):
        with self.assertRaisesRegex(ValueError, "repetida"):
            hechos(None, lista(("R-1", 1, ["A"]), ("R-1", 2, ["A"])))

    def test_lotes_bajo_el_limite(self):
        ahora = lista(*[(f"R-{i}", 1, ["A"]) for i in range(446)])
        salida = mod.solicitudes(None, ahora, "a" * 40, "despliegue 1", "2026-12-24T10:00:00-05:00")
        self.assertGreater(len(salida), 1)
        self.assertEqual(sum(len(s["reglas"]) for s in salida), 446)
        self.assertTrue(all(len(json.dumps(s).encode()) <= 65536 for s in salida))

    def test_aviso_separa_lo_que_no_se_comprobo(self):
        datos = aviso(fila("R-1", "PROGRAMADA"), fila("R-2", "NO_PROGRAMADA"), fila("R-3", "SIN_COMPROBAR"))
        salida, dudas = mod.leer_aviso(datos)
        filas = salida[0]["reglas"]
        self.assertEqual([(f["regla"], f["payload"]["evento"]) for f in filas], [("R-1", "PROGRAMADA"), ("R-2", "NO_PROGRAMADA")])
        self.assertEqual(set(filas[0]["payload"]), {"nodos", "evento", "entorno", "revision", "evidencia_ref", "ocurrido_en"})
        self.assertEqual([r["regla"] for r in dudas], ["R-3"])

    def test_aviso_todos_los_motivos(self):
        datos = aviso(fila("R-1", "PROGRAMADA", prueba=" "), fila("R-2", "NO_PROGRAMADA", falta=""), fila("R-3", "LISTA"), fila("R-1", "RETIRADA"),
                      entorno="PRODUCCION", revision="abc", ocurrido_en="2026-12-24")
        with self.assertRaises(ValueError) as e:
            mod.leer_aviso(datos)
        for motivo in ("necesita prueba", "necesita falta", "R-3: estado", "repetida", "enlace al despliegue", "commit completo", "zona horaria"):
            self.assertIn(motivo, str(e.exception))


if __name__ == "__main__":
    unittest.main()
