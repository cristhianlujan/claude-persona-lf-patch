#!/usr/bin/env python3
"""Revisión local de cobertura, no valida ni propone en Núcleo."""
import argparse
import hashlib
import json
from pathlib import Path


def huella(obj):
    return hashlib.sha256(json.dumps(obj, ensure_ascii=False, sort_keys=True,
                                    separators=(",", ":")).encode()).hexdigest()


def hechos(nodo):
    if isinstance(nodo, dict):
        if isinstance(nodo.get("hecho"), str):
            yield nodo["hecho"]
        for v in nodo.values():
            yield from hechos(v)
    elif isinstance(nodo, list):
        for v in nodo:
            yield from hechos(v)


def propia(pruebas, hecho):
    """Un caso declarado para el hecho, aislado o una pareja de contraste."""
    casos = [p for p in pruebas if isinstance(p.get("entrada"), dict)
             and hecho in p["entrada"] and "esperado" in p]
    if any(set(p["entrada"]) == {hecho} or p.get("hecho") == hecho for p in casos):
        return True
    for a in casos:
        for b in casos:
            if a["esperado"] != b["esperado"] and a["entrada"][hecho] != b["entrada"][hecho] and (
                {k:v for k,v in a["entrada"].items() if k != hecho} ==
                {k:v for k,v in b["entrada"].items() if k != hecho}):
                return True
    return False


def revisar(regla):
    ficha = regla["ficha_propuesta"]
    texto = ficha["descripcion"]
    puntos = ficha["puntos"]
    cobertura = regla["cobertura"]
    pruebas = regla["pruebas"]
    declarados = set(hechos(ficha["condicion"]))
    fallos = []
    def falta(codigo, donde, accion):
        fallos.append({"codigo": codigo, "donde": donde, "corregir": accion})
    if not puntos or not texto.strip():
        falta("PUNTOS_AUSENTES", regla["regla"], "Enumerar los puntos de la ficha propuesta")
    for punto in puntos:
        vinculados = [c for c in cobertura if c.get("punto") == punto and c.get("hecho") in declarados
                      and c.get("cita_literal") and c["cita_literal"] in texto]
        if not vinculados:
            falta("PUNTO_SIN_HECHO", punto, "Relacionar el punto con un hecho de la condición y una cita literal de la propuesta")
    for hecho in sorted(declarados):
        if not propia(pruebas, hecho):
            falta("HECHO_SIN_PRUEBA_PROPIA", hecho, "Agregar prueba aislada o casos que varíen solo este hecho")
    publicados = regla["texto_publicado"].splitlines()
    for punto in (p.strip() for p in publicados if p.strip()):
        if punto not in texto and not any(c.get("punto_publicado") == punto and c.get("punto") in puntos
                 and c.get("hecho") in declarados and c.get("cita_literal") and c["cita_literal"] in texto
                 and c.get("motivo_cambio") for c in cobertura):
            falta("TEXTO_PUBLICADO_PERDIDO", punto, "Conservar texto o documentar el reemplazo explícito en cobertura")
    return {"regla": regla["regla"], "estado": "CORREGIR" if fallos else "LISTA",
            "hallazgos": fallos, "huella": huella(regla)}


def ejecutar(datos):
    if datos.get("negocio") not in ("saly","lf_ops"):
        raise ValueError("Negocio sin soporte")
    resultados = []
    for r in datos["reglas"]:
        try:
            resultados.append(revisar(r))
        except (KeyError, TypeError, AttributeError, ValueError):
            resultados.append({"regla": r.get("regla"), "estado":"CORREGIR", "huella":huella(r),
                                "hallazgos":[{"codigo":"ENTRADA_INCOMPLETA","corregir":"Completar ficha, puntos, pruebas, texto publicado y cobertura"}]})
    return {"negocio": datos["negocio"], "reglas": resultados}


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("entrada", type=Path)
    a = p.parse_args()
    print(json.dumps(ejecutar(json.loads(a.entrada.read_text())), ensure_ascii=False, indent=2))
