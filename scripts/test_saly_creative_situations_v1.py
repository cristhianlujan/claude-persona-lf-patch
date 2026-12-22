"""Tests for the situation-first candidate (no model call). Simulated answers test the
controls and the owner's scale; they do not prove the quality a real model will produce."""
import copy
import json
import unittest
from pathlib import Path

import saly_creative_situations_v1 as sit

ROOT = Path(__file__).resolve().parents[1]
BANK = sit.load_bank()
OWNER_ORDER = {"balon": 1.5, "combi": 1.5, "imprevisto": 3, "calendario": 4, "parte_hecha": 5}


def spearman(a, b):
    keys = list(a)
    x, y = [a[k] for k in keys], [b[k] for k in keys]
    mx, my = sum(x) / len(x), sum(y) / len(y)
    num = sum((p - mx) * (q - my) for p, q in zip(x, y))
    den = (sum((p - mx) ** 2 for p in x) * sum((q - my) ** 2 for q in y)) ** 0.5
    return num / den


def ranks(levels):
    ordered = sorted(levels.items(), key=lambda kv: kv[1])
    out, i = {}, 0
    while i < len(ordered):
        j = i
        while j + 1 < len(ordered) and ordered[j + 1][1] == ordered[i][1]:
            j += 1
        for k in range(i, j + 1):
            out[ordered[k][0]] = (i + j) / 2 + 1
        i = j + 1
    return out


def reference_concepts():
    """The five concepts the owner ranked; texts from the stored convenio run and the V5 report."""
    state = json.loads((ROOT / "sandbox_runs/saly_v04_final/saly_p5_run_v1_convenio_state.json").read_text())
    ts = {t["name"]: t for t in state["answers"]["exploration_response"]["territories"]}
    return {
        "balon": {**ts["El balón que no espera"], "situation_id": "SIT-GAS"},
        "combi": {**ts["Regreso en la combi"], "situation_id": "SIT-COMBI"},
        "imprevisto": {"name": "Cuando surge un imprevisto", "situation_id": "TRV-SINCOLCHON",
                       "focal_element": "Persona con su celular en un momento cotidiano."},
        "calendario": {"name": "Una página antes", "situation_id": None,
                       "focal_element": "La hoja del calendario que se levanta antes de tiempo."},
        "parte_hecha": {"name": "La parte que ya hiciste", "situation_id": None,
                        "focal_element": "Unas manos que separan la parte del trabajo ya hecho."},
    }


def good_strategy():
    return {"central_idea": "Cuando el gas se acaba justo antes de cocinar, se resuelve en el momento con lo que ya trabajaste.",
            "audience_hypothesis": "Trabajadores con convenio a quienes un imprevisto chico les llega antes del pago.",
            "situation_id": "SIT-GAS",
            "moment": "Se acabó el balón de gas con la olla ya en la hornilla.",
            "worker_today": "Llama a un familiar para que le preste algo hasta el pago.",
            "feeling": "Apuro y algo de vergüenza de tener que pedir."}


def good_exploration():
    pool = [{"title": "El balón que no espera", "situation_id": "SIT-GAS"},
            {"title": "La olla puesta y sin gas", "situation_id": "SIT-GAS"},
            {"title": "El taxímetro corre y no alcanza", "situation_id": "SIT-TAXI"},
            {"title": "Deposítame ahorita, estoy en el taxi", "situation_id": "SIT-TAXI"},
            {"title": "El último pasaje de la semana", "situation_id": "SIT-COMBI"},
            {"title": "La fiebre no espera al quince", "situation_id": "SIT-MEDICINA"},
            {"title": "La llamada que nadie quiere hacer", "situation_id": "SIT-LLAMADA"},
            {"title": "Del veinte en adelante se aprieta", "situation_id": "TRV-DIA20"}]
    return {"title_pool": pool, "territories": [
        {"from_title": "El balón que no espera", "situation_id": "SIT-GAS", "level": "SITUACION_CONCRETA",
         "concept": "El gas se acaba con la olla en la hornilla y se resuelve ahí mismo.",
         "narrative": "La trabajadora vuelve del turno, cambia el balón y la cena sigue.",
         "moment_shown": "El balón vacío al lado de la olla tapada.", "person_visible": True,
         "focal_element": "Las manos sobre la válvula del balón de gas.",
         "image_adds": "El balón nuevo ya conectado y la hornilla encendida: la cena sigue."},
        {"from_title": "Deposítame ahorita, estoy en el taxi", "situation_id": "SIT-TAXI", "level": "SITUACION_CONCRETA",
         "concept": "Al llegar, el taxímetro marca más de lo que lleva en el bolsillo.",
         "narrative": "En vez de llamar a pedir, resuelve desde su celular y baja tranquilo.",
         "moment_shown": "El conductor esperando y la persona revisando el bolsillo.", "person_visible": True,
         "focal_element": "El gesto de la persona frente al taxímetro.",
         "image_adds": "La persona baja tranquila con el celular en la mano y la puerta abierta."}]}


class SituationFirstTests(unittest.TestCase):
    def test_scale_reproduces_owner_order(self):
        concepts = reference_concepts()
        levels = {k: sit.reference_level(v, BANK) for k, v in concepts.items()}
        self.assertEqual(levels, {"balon": 1, "combi": 1, "imprevisto": 2, "calendario": 3, "parte_hecha": 4})
        rho = spearman(OWNER_ORDER, ranks(levels))
        print("SIT_SCALE_SPEARMAN_VS_OWNER", round(rho, 2))
        self.assertGreaterEqual(rho, 0.99)

    def test_simulated_convenio_run_passes(self):
        chosen = sit.accept_strategy_situation(good_strategy(), BANK)
        self.assertEqual(chosen["id"], "SIT-GAS")
        receipt = sit.accept_exploration_situations(good_exploration(), BANK)
        self.assertEqual(receipt["levels"], [1, 1])
        self.assertGreaterEqual(len(receipt["pool_situations"]), 3)
        winner = sit.select_by_scale(good_exploration()["territories"], BANK)
        self.assertEqual(winner["situation_id"], "SIT-GAS")
        print("SIT_SIMULATED_CONVENIO", receipt)

    def _reject(self, response, code, *, strategy=False):
        with self.assertRaises(ValueError) as ctx:
            (sit.accept_strategy_situation if strategy else sit.accept_exploration_situations)(response, BANK)
        self.assertTrue(str(ctx.exception).startswith(code), str(ctx.exception))

    def test_v5_like_answers_are_rejected(self):
        bad = good_exploration()
        bad["title_pool"].append({"title": "Una página antes", "situation_id": "TRV-YATRABAJE"})
        bad["territories"][1] = {"from_title": "Una página antes", "situation_id": "TRV-YATRABAJE",
            "level": "METAFORA_OBJETO", "concept": "Abrir antes una página del calendario.",
            "narrative": "La hoja se levanta antes del día de pago.", "moment_shown": "La hoja verde que se curva.",
            "person_visible": False, "focal_element": "La hoja del calendario que se levanta."}
        self._reject(bad, "SIT_IDEA_IS_METAPHOR")
        disguised = copy.deepcopy(bad)
        disguised["territories"][1]["level"] = "SITUACION_TRANSVERSAL"
        self._reject(disguised, "SIT_FOCAL_CLICHE:CL-CALENDARIO")

    def test_brand_principle(self):
        bad = good_exploration()
        bad["territories"][0]["concept"] = "Paga tu cuota a tiempo con lo que ya trabajaste."
        self._reject(bad, "SIT_BRAND_PRINCIPLE:BG-CUOTA")
        strat = good_strategy()
        strat["central_idea"] = "Usa SALY para pagar tu deuda antes de que venza."
        self._reject(strat, "SIT_BRAND_PRINCIPLE:BG-DEUDA", strategy=True)
        bad = good_exploration()
        bad["title_pool"][7]["title"] = "Las compras del mes sin esperar"
        self._reject(bad, "SIT_BRAND_PRINCIPLE:BG-PLAN")

    def test_fixation_controls(self):
        bad = good_exploration()
        bad["title_pool"] = bad["title_pool"][:7]
        self._reject(bad, "SIT_TITLE_POOL_SIZE")
        bad = good_exploration()
        bad["title_pool"][1]["title"] = "El balón que no espera hoy"
        self._reject(bad, "SIT_TITLES_NOT_DISTINCT")
        bad = good_exploration()
        for row in bad["title_pool"]:
            row["situation_id"] = "SIT-GAS" if row["situation_id"] != "SIT-TAXI" else "SIT-TAXI"
        self._reject(bad, "SIT_TITLE_POOL_NARROW")
        bad = good_exploration()
        bad["territories"][1]["from_title"] = "La olla puesta y sin gas"
        bad["territories"][1]["situation_id"] = "SIT-GAS"
        self._reject(bad, "SIT_TERRITORIES_SAME_SITUATION")

    def test_situation_controls(self):
        strat = good_strategy()
        strat["situation_id"] = "SIT-UTILES-MARZO"
        self._reject(strat, "SIT_STRATEGY_NOT_IN_BANK", strategy=True)
        bad = good_exploration()
        bad["territories"][0]["person_visible"] = False
        self._reject(bad, "SIT_CONCRETE_NEEDS_PERSON")
        bad = good_exploration()
        bad["territories"][0]["level"] = "SITUACION_TRANSVERSAL"
        self._reject(bad, "SIT_LEVEL_KIND_MISMATCH")
        bad = good_exploration()
        bad["territories"][0]["from_title"] = "Un título que no está en el pool"
        self._reject(bad, "SIT_TERRITORY_NOT_FROM_POOL")


if __name__ == "__main__":
    unittest.main()
