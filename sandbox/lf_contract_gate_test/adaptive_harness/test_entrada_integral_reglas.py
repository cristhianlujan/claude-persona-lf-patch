"""Compatibilidad de entrada. Ejecutar con python3 -B este archivo.

Para incluir #8602, apuntar LF_REVISION_8602 al archivo de revisión exacto
extraído del commit f512c9e48975744e0775822480fbdda8ef3e9997.
"""
import hashlib
import os
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[3]
ASSETS = ROOT / "sandbox/lf_contract_gate_test/transversal_assets"
sys.path[:0] = [str(ROOT / "scripts"), str(ASSETS / "capability_selector"),
                str(ASSETS / "validation_report")]
try:
    from interface_catalog_v1 import discover_from_readback
    from validation_report import ValidationReport, run_layers
    from test_lf_reglas_modulo import CASO
    import lf_revision_previa_reglas as publicada
finally:
    del sys.path[:3]


class EntradaIntegral(unittest.TestCase):
    def test_otra_ejecucion_no_habilita_juicio_aunque_regla_lista(self):
        source = {"schema_version": "LF_CAPABILITY_INTERFACE_SOURCE_V1",
                  "context": {"mode": "PINNED", "execution_id": "anterior"}}
        result = discover_from_readback({}, source, "PINNED", "actual")
        self.assertEqual(result["state"], "UNDETERMINED")
        self.assertFalse(result["effect_authority"])
        self.assertEqual(result["unresolved"], [{"reason": "READBACK_CONTEXT_MISMATCH"}])
        report = ValidationReport(["individual", "selector"])
        report.check("individual", publicada.revisar(CASO)["estado"] == "LISTA", "REVISAR")
        report.check("selector", bool(result["candidates"]), result["unresolved"][0]["reason"],
                     "Recuperar el readback de la ejecución actual")
        out = run_layers(lambda: report, lambda _: self.fail("juicio prematuro"))
        self.assertEqual(out["deterministic"]["domains"], {"individual": "PASS", "selector": "FAIL"})
        self.assertFalse(out["cognitive_invoked"])

    @unittest.skipUnless(os.environ.get("LF_REVISION_8602"), "requiere fuente exacta de #8602")
    def test_revision_integral_conserva_fallos_y_correcciones(self):
        path = Path(os.environ["LF_REVISION_8602"])
        data = path.read_bytes()
        self.assertEqual(hashlib.sha256(data).hexdigest(),
                         "24943743aa768cb3eb9f8eedd544fec6d56f434bf7e36e8f5d21c501ec4ed3ad")
        candidate = {"__name__": "revision_8602"}
        exec(compile(data, str(path), "exec"), candidate)
        for negocio in ("saly", "lf_ops"):
            with self.subTest(negocio=negocio):
                inputs = {"negocio": negocio, "reglas": [CASO]}
                actual = candidate["ejecutar"]({**inputs, "revision_integral": {"obligaciones": []}})
                self.assertEqual(actual["reglas"], publicada.ejecutar(inputs)["reglas"])
                report = ValidationReport(["integral"])
                for item in actual["revision_integral"]["hallazgos"]:
                    report.check("integral", False, item["codigo"], [item["donde"], item["corregir"]])
                out = run_layers(lambda: report, lambda _: self.fail("inventario sin acreditar"))
                self.assertFalse(out["cognitive_invoked"])
                failures = out["deterministic"]["failures"]
                self.assertCountEqual([f["code"] for f in failures],
                                      ["INTEGRAL_FUENTE_AUSENTE"] * 2 + ["INTEGRAL_OBLIGACIONES_AUSENTES"])
                self.assertEqual({f["detail"][0] for f in failures},
                                 {"contexto_ref", "inventario_ref", "alcance"})
                self.assertTrue(all(f["detail"][1] for f in failures))


if __name__ == "__main__":
    unittest.main()
