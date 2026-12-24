#!/usr/bin/env python3
"""Arma la solicitud para anotar lo programado, desde dos listas del repositorio o desde un aviso revisado.

La lista (reglas_programadas.json) viaja en el repositorio de la aplicación y cambia en el mismo PR que el código:
{"negocio": "saly", "reglas": [{"regla": "SALY-TES-101", "version": 2, "hash": "<huella del paquete>", "nodos": ["TESORERIA"]}]}
El aviso (lo_programado.json) lo prepara quien programa con la skill actualizar-lo-programado: una fila por regla, con su estado.
No se conecta a nada: escribe solicitudes LF_NUCLEO_RULE_REQUEST_V1 por la salida estándar, una por línea.
"""
import argparse
import json
import re
import sys

LIMITE = 60000  # La puerta acepta 65.536 bytes por solicitud.
AVISO = {"negocio", "entorno", "repositorio", "revision", "evidencia_ref", "ocurrido_en", "reglas"}
FILA = {"regla", "version", "hash", "nodos", "estado", "donde", "prueba", "falta"}
# Lo que cada estado debe explicar. SIN_COMPROBAR no es un hecho: se informa y no se anota.
EXIGE = {"PROGRAMADA": ("donde", "prueba"), "VUELTA_ATRAS": ("donde", "prueba"), "RETIRADA": ("donde",),
         "NO_PROGRAMADA": ("falta",), "SIN_COMPROBAR": ("falta",)}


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


def leer_aviso(datos):
    """Devuelve (solicitudes, filas sin comprobar) o levanta ValueError con todos los motivos."""
    if not isinstance(datos, dict) or set(datos) != AVISO or not isinstance(datos["reglas"], list) or not datos["reglas"]:
        raise ValueError("aviso: enviar solo " + ", ".join(sorted(AVISO)) + ", con al menos una regla")
    fallas = []
    filas = [r for r in datos["reglas"] if isinstance(r, dict) and set(r) == FILA]
    if len(filas) != len(datos["reglas"]):
        fallas.append("cada regla lleva solo " + ", ".join(sorted(FILA)))
    try:
        leer({"negocio": datos["negocio"], "reglas": [{k: r[k] for k in ("regla", "version", "hash", "nodos")} for r in filas]}, "reglas")
    except ValueError as e:
        fallas.append(str(e))
    for r in filas:
        if r["estado"] not in EXIGE:
            fallas.append(f"{r['regla']}: estado debe ser " + ", ".join(EXIGE))
            continue
        vacios = [k for k in EXIGE[r["estado"]] if not isinstance(r[k], str) or not r[k].strip()]
        if vacios:
            fallas.append(f"{r['regla']}: {r['estado']} necesita " + " y ".join(vacios))
    if datos["entorno"] not in ("PRUEBAS", "PRODUCCION"):
        fallas.append("entorno debe ser PRUEBAS o PRODUCCION")
    elif datos["entorno"] == "PRODUCCION" and not str(datos["evidencia_ref"]).startswith("https://"):
        fallas.append("PRODUCCION necesita en evidencia_ref el enlace al despliegue")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", str(datos["repositorio"])):
        fallas.append("repositorio debe ser dueño/nombre")
    if not re.fullmatch(r"[0-9a-f]{40}", str(datos["revision"])):
        fallas.append("revision debe ser el commit completo")
    if len(str(datos["evidencia_ref"]).strip()) < 5:
        fallas.append("falta evidencia_ref")
    if not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d(:\d\d)?(Z|[+-]\d\d:\d\d)", str(datos["ocurrido_en"])):
        fallas.append("ocurrido_en necesita fecha, hora y zona horaria")
    if fallas:
        raise ValueError("; ".join(fallas))
    hechos = [((r["regla"], (r["version"], r["hash"]), r["estado"]), r["nodos"]) for r in filas if r["estado"] != "SIN_COMPROBAR"]
    return (partir(datos["negocio"], hechos, datos["revision"], datos["evidencia_ref"], datos["ocurrido_en"], datos["entorno"]),
            [r for r in filas if r["estado"] == "SIN_COMPROBAR"])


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
    return partir(negocio, hechos.items(), revision, evidencia, ocurrido_en, entorno)


def partir(negocio, hechos, revision, evidencia, ocurrido_en, entorno):
    filas = [{"op": "implementacion_registrar", "regla": regla, "expected_version": version, "expected_hash": huella,
              "payload": {"nodos": nodos, "evento": evento, "entorno": entorno, "revision": revision,
                          "evidencia_ref": evidencia, "ocurrido_en": ocurrido_en}}
             for (regla, (version, huella), evento), nodos in hechos]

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
    p.add_argument("--aviso", help="lo_programado.json ya revisado. Trae todos sus datos: no lleva otras opciones")
    p.add_argument("--ahora", help="Lista del código recién publicado")
    p.add_argument("--revision", help="Commit completo publicado")
    p.add_argument("--evidencia", help="Referencia única del despliegue")
    p.add_argument("--ocurrido-en", help="Cuándo entró en uso, con zona horaria")
    p.add_argument("--entorno", default="PRODUCCION", choices=("PRODUCCION", "PRUEBAS"))
    a = p.parse_args()

    def abrir(ruta):
        with open(ruta, encoding="utf-8") as f:
            return json.load(f)
    listas = (a.ahora, a.revision, a.evidencia, a.ocurrido_en)
    if (any(listas) or a.antes) if a.aviso else not all(listas):
        p.error("usar --aviso solo, o --ahora con --revision, --evidencia y --ocurrido-en")
    try:
        if a.aviso:
            salida, dudas = leer_aviso(abrir(a.aviso))
            for r in dudas:
                print(f"SIN_COMPROBAR, no se anota: {r['regla']} v{r['version']}: {r['falta']}", file=sys.stderr)
        else:
            salida = solicitudes(abrir(a.antes) if a.antes else None, abrir(a.ahora), a.revision, a.evidencia, a.ocurrido_en, a.entorno)
    except ValueError as e:
        sys.exit(f"LISTA_INVALIDA: {e}")
    for s in salida:
        print(json.dumps(s, ensure_ascii=False))


if __name__ == "__main__":
    main()
