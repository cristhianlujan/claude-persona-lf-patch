"""Paso 5. Corre el validador externo y los cuatro controles, y arma la entrega.

python3 -B runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador REPO [--salida entrega.json]

Termina en 0 si la ficha está lista, en 1 si hay correcciones o preguntas, en 2 si la entrada está mal
en 3 si está lista solo para pruebas porque usa puentes y en 4 si quedan partes sin definir.
"""
import argparse
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import controles
import validador_externo


def entrada_invalida(ficha, trazas, nucleo):
    problemas = []
    for clave in ("negocio", "modulo"):
        if not nucleo.get(clave) or trazas.get(clave) != nucleo.get(clave):
            problemas.append(f"{clave} no coincide entre las trazas y el Núcleo")
    if not isinstance(nucleo.get("vigentes"), list) or not nucleo["vigentes"]:
        problemas.append("No llegaron reglas vigentes")
    elif len({v.get("regla") for v in nucleo["vigentes"]}) != len(nucleo["vigentes"]):
        problemas.append("Una regla vigente llegó repetida")
    if not isinstance(nucleo.get("pendientes"), list):
        problemas.append("No llegó la lista de pendientes")
    for nombre in ("screen_contract.json", "direct_rules.json", "effective_rules.json"):
        if not ficha.get(nombre):
            problemas.append(f"La ficha no trae {nombre}")
    for p in trazas.get("preguntas", []):
        if not all(p.get(k) for k in ("pregunta", "recomendacion", "buscado_en")):
            problemas.append(f"A una pregunta le falta la recomendación o dónde se buscó: {p.get('pregunta', '')}")
    return problemas


def cambios(trazas, nucleo):
    """Une cada pendiente con el detalle leído en el paso 3. Lo que no se leyó queda dicho."""
    detalle = {c.get("regla"): c for c in trazas.get("cambios", [])}
    salida = []
    for p in nucleo["pendientes"]:
        if p.get("situacion") == "AL_DIA":
            continue
        fila = {k: p.get(k) for k in ("regla", "situacion", "version_en_uso", "version_vigente")}
        campos = detalle.get(p["regla"], {}).get("campos")
        fila["campos"] = campos or []
        fila["detalle_leido"] = bool(campos) or p.get("situacion") == "POR_RETIRAR"
        # Terminada en pruebas con la versión vigente: no se vuelve a pedir, falta ponerla en uso.
        fila["accion"] = "PONER_EN_USO" if p.get("en_pruebas") == "AL_DIA" and p.get("situacion") != "POR_RETIRAR" else "PROGRAMAR"
        salida.append(fila)
    return salida


def armar(carpeta, trazas, nucleo, repo):
    ficha = controles.leer_ficha(carpeta)
    problemas = entrada_invalida(ficha, trazas, nucleo)
    if problemas:
        return {"estado": "ENTRADA_INVALIDA", "problemas": problemas}
    filas, motivo = validador_externo.ejecutar(repo, carpeta)
    vacios = controles.vacios(ficha, filas) if motivo is None else []
    defectos = controles.revisar(ficha, trazas, nucleo) + (controles.vacios_declarados(vacios, trazas) if motivo is None else [])
    bloquean = [f["codigo"] for f in filas if f["severidad"] == "BLOQUEA"]
    correcciones = [d["pregunta"] for d in defectos] + [f"Falta definir en la ficha: {c}" for c in bloquean]
    if motivo:
        correcciones.append(f"No se pudo usar el validador externo: {motivo}.")
    preguntas = trazas.get("preguntas", [])
    puentes = [{k: t.get(k) for k in ("codigo_ficha", "regla", "falta", "puente")}
               for t in trazas.get("reglas", []) if t.get("falta") and controles.es_puente(ficha, t)]
    return {
        "estado": "CON_CORRECCIONES" if correcciones else "CON_PREGUNTAS" if preguntas else "CON_VACIOS" if vacios else "LISTA_PARA_PRUEBAS" if puentes else "FICHA_LISTA",
        "negocio": nucleo["negocio"], "modulo": nucleo["modulo"], "leido_en": nucleo.get("leido_en"),
        "ficha_sha256": {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(Path(carpeta).glob("*.json"))},
        "correcciones": correcciones,
        "preguntas": preguntas,
        "puentes": puentes,
        "sin_definir": trazas.get("sin_definir", []),
        "validador_externo": {"version": validador_externo.version_fijada(), "ejecutado": motivo is None, "bloquean": bloquean,
                              "vacios": vacios,
                               "sin_revisar": [f["codigo"] for f in filas if f["codigo"].endswith(controles.SIN_REVISAR)],
                               "aplazadas": [f["codigo"] for f in filas if f["severidad"] == "APLAZADA"]},
        "controles": defectos,
        "versiones": [{**{k: t.get(k) for k in ("codigo_ficha", "regla", "version", "hash")}, "lugar": nucleo["modulo"]} for t in trazas.get("reglas", [])],
        "decisiones": trazas.get("propias", []) + [v for v in trazas.get("valores", []) if v.get("decision")],
        "sin_regla": trazas.get("sin_regla", []),
        "fuera": trazas.get("fuera", []),
        "cambios": cambios(trazas, nucleo),
    }


def main(argv=None):
    p = argparse.ArgumentParser()
    for nombre in ("ficha", "trazas", "nucleo"):
        p.add_argument("--" + nombre, required=True, type=Path)
    p.add_argument("--validador", type=Path)
    p.add_argument("--salida", type=Path)
    a = p.parse_args(argv)
    entrega = armar(a.ficha, json.loads(a.trazas.read_text("utf-8")), json.loads(a.nucleo.read_text("utf-8")), a.validador)
    texto = json.dumps(entrega, ensure_ascii=False, indent=1)
    if a.salida:
        a.salida.write_text(texto + "\n", "utf-8")
        print(entrega["estado"], *(f"{k}={len(entrega[k])}" for k in ("problemas", "correcciones", "preguntas", "sin_definir", "puentes") if k in entrega))
    else:
        print(texto)
    return {"FICHA_LISTA": 0, "CON_CORRECCIONES": 1, "CON_PREGUNTAS": 1, "LISTA_PARA_PRUEBAS": 3, "CON_VACIOS": 4}.get(entrega["estado"], 2)


if __name__ == "__main__":
    raise SystemExit(main())
