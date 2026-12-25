"""Pruebas locales de la skill: el ejemplo pasa y cada entrega pobre recibe su motivo. No es una aprobación."""
import copy
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "runtime"))
from revisar import contraste, resultado, revisar  # noqa: E402

BUENA = json.loads((ROOT / "examples/alta_individual.json").read_text(encoding="utf-8"))
# Apuestas que solo dicen dónde van las cosas, no qué se pone por delante.
SOLO_MENU = ("Navegación lateral y filas horizontales", "Navegación superior y dos columnas", "Barra angosta y mosaico de tarjetas")


def con(cambio):
    e = copy.deepcopy(BUENA)
    cambio(e, e["pantallas"][0])
    return {p["code"] for p in revisar(e)[0]}


def solo_menu(e, p):
    for d, a in zip(p["direcciones"], SOLO_MENU):
        d["apuesta"] = a


CASOS = {
    "solo cambia el menú": (solo_menu, "SOLO_CAMBIA_LA_DISTRIBUCION"),
    "dos direcciones": (lambda e, p: p["direcciones"].pop(), "FALTAN_DIRECCIONES"),
    "misma apuesta": (lambda e, p: p["direcciones"][1].update(apuesta=p["direcciones"][0]["apuesta"]), "DIRECCIONES_PARECIDAS"),
    "sin idea propia": (lambda e, p: p.update(propuestas=[]), "SIN_IDEA_PROPIA"),
    "propuesta sin quien decide": (lambda e, p: p["propuestas"][1].pop("decide"), "PROPUESTA_SIN_QUIEN_DECIDE"),
    "suposición sin prueba": (lambda e, p: p["propuestas"][0].pop("prueba"), "PROPUESTA_SIN_SUSTENTO"),
    "elige sin motivo": (lambda e, p: p.update(motivo=""), "ELECCION_SIN_MOTIVO"),
    "descarta sin motivo": (lambda e, p: p.update(descartadas={}), "DESCARTE_SIN_MOTIVO"),
    "olvida el error": (lambda e, p: p["estados"].pop("error"), "ESTADO_SIN_RESOLVER"),
    "verde de marca con letra blanca": (lambda e, p: p["contrastes"][0].update(fondo="#00C853"), "CONTRASTE_BAJO"),
    "sin mirada en frío": (lambda e, p: p.pop("mirada"), "SIN_MIRADA_EN_FRIO"),
    "negocio ajeno": (lambda e, p: e.update(negocio="OTRO"), "NEGOCIO_INVALIDO"),
}


def main():
    fallas = []
    r = resultado(BUENA, "CLAUDE_NATIVE")
    if r["result"]["status"] != "REVIEW_READY_WITH_FINDINGS" or len(r["result"]["findings"]) != 3:
        fallas.append(["el ejemplo debe pasar con tres hallazgos", r["result"]["status"], r["result"]["problems"]])
    for nombre, (cambio, codigo) in CASOS.items():
        hallados = con(cambio)
        if hallados != {codigo}:
            fallas.append([nombre, codigo, sorted(hallados)])
    ok_vacia = con(lambda e, p: p.update(propuestas=[], sin_propuesta="Se revisaron pasos, errores y dudas; el pedido ya los cubre"))
    if ok_vacia:
        fallas.append(["decir que no hay propuesta es válido", sorted(ok_vacia)])
    for basura in ({}, [], None, {"pantallas": [None, {"direcciones": "x", "estados": [], "contrastes": [1]}]}):
        if resultado(basura, "GPT_NATIVE")["result"]["status"] != "RETURN_TO_WORKER":
            fallas.append(["una entrega rota vuelve", basura])
    if round(contraste("#FFFFFF", "#000000"), 1) != 21.0:
        fallas.append(["contraste", contraste("#FFFFFF", "#000000")])
    print(json.dumps({"status": "FAIL" if fallas else "PASS", "casos": len(CASOS) + 7, "fallas": fallas}, ensure_ascii=False, indent=1))
    return bool(fallas)


if __name__ == "__main__":
    sys.exit(main())
