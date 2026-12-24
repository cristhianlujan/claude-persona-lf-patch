#!/usr/bin/env python3
"""Compara la lista de reglas del código en uso con la del código recién publicado y arma la solicitud para anotar.

La lista (reglas_programadas.json) viaja en el repositorio de la aplicación y cambia en el mismo PR que el código:
{"negocio": "saly", "reglas": [{"regla": "SALY-TES-101", "version": 2, "hash": "<huella del paquete>", "nodos": ["TESORERIA"]}]}
No se conecta a nada: escribe solicitudes LF_NUCLEO_RULE_REQUEST_V1 por la salida estándar, una por línea.
"""
import argparse
import json
import re
import sys

LIMITE = 60000  # La puerta acepta 65.536 bytes por solicitud.


def leer(datos, nombre):
    """Devuelve (negocio, {(regla, nodo): (version, hash)}) o levanta ValueError con todos los motivos."""
    fallas, salida = [], {}
    if not isinstance(datos, dict) or set(datos) != {"negocio", "reglas"} or not isinstance(datos["reglas"], list):
        raise ValueError(f"{nombre}: enviar solo negocio y reglas, con reglas como lista")
    if datos["negocio"] not in ("saly", "lf_ops", "plataforma"):
        fallas.append("negocio debe ser saly, lf_ops o plataforma")
    for i, r in enumerate(datos["reglas"], 1):
        if not isinstance(r, dict) or set(r) != {"regla", "version", "hash", "nodos"}:
            fallas.append(f"fila {i}: enviar solo regla, version, hash y nodos")
            continue
        if not re.fullmatch(r"[A-Z][A-Z0-9_-]{1,159}", str(r["regla"])):
            fallas.append(f"fila {i}: código de regla inválido")
        if type(r["version"]) is not int or r["version"] < 1:
            fallas.append(f"fila {i}: version debe ser un entero desde 1")
        if not re.fullmatch(r"[0-9a-f]{64}", str(r["hash"])):
            fallas.append(f"fila {i}: hash debe ser la huella completa del paquete")
        if not isinstance(r["nodos"], list) or not r["nodos"] or not all(isinstance(n, str) and n for n in r["nodos"]):
            fallas.append(f"fila {i}: indicar al menos un lugar")
            continue
        for nodo in r["nodos"]:
            if (r["regla"], nodo) in salida:
                fallas.append(f"fila {i}: {r['regla']} en {nodo} está repetida")
            salida[(r["regla"], nodo)] = (r["version"], r["hash"])
    if fallas:
        raise ValueError(f"{nombre}: " + "; ".join(fallas))
    return datos["negocio"], salida


def solicitudes(antes, ahora, revision, evidencia, ocurrido_en, entorno="PRODUCCION"):
    negocio, nuevo = leer(ahora, "lista nueva")
    previo = {}
    if antes is not None:
        negocio_previo, previo = leer(antes, "lista anterior")
        if negocio_previo != negocio:
            raise ValueError("las dos listas deben ser del mismo negocio")
    hechos = {}
    for clave in sorted(previo.keys() | nuevo.keys()):
        era, es = previo.get(clave), nuevo.get(clave)
        if era == es:
            continue
        evento = "RETIRADA" if es is None else "VUELTA_ATRAS" if era and es[0] < era[0] else "PROGRAMADA"
        hechos.setdefault((clave[0], es or era, evento), []).append(clave[1])
    filas = [{"op": "implementacion_registrar", "regla": regla, "expected_version": version, "expected_hash": huella,
              "payload": {"nodos": nodos, "evento": evento, "entorno": entorno, "revision": revision,
                          "evidencia_ref": evidencia, "ocurrido_en": ocurrido_en}}
             for (regla, (version, huella), evento), nodos in hechos.items()]

    def envolver(lote):
        return {"schema_version": "LF_NUCLEO_RULE_REQUEST_V1", "negocio": negocio, "reglas": lote}
    lotes = []
    for fila in filas:
        if lotes and len(json.dumps(envolver(lotes[-1] + [fila]), ensure_ascii=False).encode()) <= LIMITE:
            lotes[-1].append(fila)
        else:
            lotes.append([fila])
    return [envolver(lote) for lote in lotes]


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--antes", help="Lista del código que estaba en uso. Omitir solo la primera vez")
    p.add_argument("--ahora", required=True, help="Lista del código recién publicado")
    p.add_argument("--revision", required=True, help="Commit completo publicado")
    p.add_argument("--evidencia", required=True, help="Referencia única del despliegue")
    p.add_argument("--ocurrido-en", required=True, help="Cuándo entró en uso, con zona horaria")
    p.add_argument("--entorno", default="PRODUCCION", choices=("PRODUCCION", "PRUEBAS"))
    a = p.parse_args()

    def abrir(ruta):
        with open(ruta, encoding="utf-8") as f:
            return json.load(f)
    try:
        salida = solicitudes(abrir(a.antes) if a.antes else None, abrir(a.ahora), a.revision, a.evidencia, a.ocurrido_en, a.entorno)
    except ValueError as e:
        sys.exit(f"LISTA_INVALIDA: {e}")
    for s in salida:
        print(json.dumps(s, ensure_ascii=False))


if __name__ == "__main__":
    main()
