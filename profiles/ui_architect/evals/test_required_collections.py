"""Regression checks for profile output. No calls to the runtime or judge."""
import copy
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "validators"))
from runtime_validate import validate


class RequiredCollections(unittest.TestCase):
    def test_contract(self):
        production = json.loads((ROOT / "examples/runtime_valid_v6.json").read_text())
        focused = {
            "decision_subject": "Estado del aviso de carga",
            "selected_visual_type": "Aviso en línea",
            "base_color_or_surface": "Superficie neutra",
            "size_or_coverage": "Ancho del panel",
            "density_limits": "Una línea de estado",
            "depth_style": "Sin sombra",
            "visual_weight": "Secundario",
            "relationship_to_main_element": "Sobre la lista de archivos",
            "implementation_format": "Componente de estado",
            "hard_exclusions": ["No ocultar archivos", "No duplicar mensajes", "Sin animación"],
            "status": "CANDIDATE_READ_ONLY",
            "deliverable_created": {
                "component_tree": [{"component_id": "notice", "role": "Informar el avance"}],
                "states": [{"component_id": "notice", "state": "Cargando archivo"}],
            },
        }
        for sample in (production, focused):
            with self.subTest(mode=sample.get("output_type", "focused")):
                self.assertEqual(validate(sample)["errors"], [])
                for key in ("component_tree", "states"):
                    for bad in (None, [], [{}], ["text"]):
                        candidate = copy.deepcopy(sample)
                        if bad is None:
                            del candidate["deliverable_created"][key]
                        else:
                            candidate["deliverable_created"][key] = bad
                        self.assertTrue(validate(candidate)["errors"], (key, bad))


if __name__ == "__main__":
    unittest.main()
