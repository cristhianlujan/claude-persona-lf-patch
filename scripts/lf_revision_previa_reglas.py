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



def revisar_integral(revision, reglas, resultados):
    """Diagnóstico local opt-in: evidencia declarada, no juicio ni autorización."""
    fallos = []
    def falta(codigo, donde, accion):
        fallos.append({"codigo": codigo, "donde": donde, "corregir": accion})
    def ref(v):
        return isinstance(v, str) and bool(v.strip())
    def filas(v, nombre, donde):
        if isinstance(v, list):
            return v
        falta("INTEGRAL_ENTRADA_INVALIDA", donde, f"Completar {nombre} como lista")
        return []
    def objeto(v, nombre, donde):
        if isinstance(v, dict):
            return v
        falta("INTEGRAL_ENTRADA_INVALIDA", donde, f"Completar {nombre} como objeto")
        return {}
    revision = objeto(revision, "revision_integral", "alcance")
    for campo in ("contexto_ref", "inventario_ref"):
        if not ref(revision.get(campo)):
            falta("INTEGRAL_FUENTE_AUSENTE", campo, "Fijar referencia vigente del contexto e inventario de obligaciones")
    obligaciones = filas(revision.get("obligaciones"), "obligaciones", "alcance")
    if not obligaciones:
        falta("INTEGRAL_OBLIGACIONES_AUSENTES", "alcance", "Recuperar obligaciones aplicables del inventario; no inferir completitud")
    reglas_por_id = {r.get("regla"): r for r in reglas if isinstance(r, dict) and ref(r.get("regla"))}
    estado_por_id = {r["regla"]: r["estado"] for r in resultados if ref(r.get("regla"))}
    vistas = set()
    for n, fila in enumerate(obligaciones):
        o = objeto(fila, "obligación", str(n))
        oid = o.get("id") if ref(o.get("id")) else str(n)
        if not ref(o.get("id")) or oid in vistas:
            falta("INTEGRAL_OBLIGACION_IDENTIDAD_INVALIDA", oid, "Identificar obligación única del inventario")
        vistas.add(oid)
        for campo in ("fuente_ref", "fundamento_ref", "responsable", "when_due_semantic"):
            if not ref(o.get(campo)):
                falta("INTEGRAL_OBLIGACION_SIN_RESPALDO", oid+":"+campo, "Recuperar fuente, fundamento de aplicabilidad y responsable")
        aplica = o.get("disposition")
        if aplica not in ("APPLICABLE_DUE", "NOT_DUE"):
            falta("INTEGRAL_APLICABILIDAD_NO_RESUELTA", oid, "Determinar aplicabilidad en el contexto y citar la fuente")
        if aplica != "APPLICABLE_DUE":
            continue
        regla = reglas_por_id.get(o.get("regla")) if ref(o.get("regla")) else None
        punto = o.get("punto")
        ficha = regla.get("ficha_propuesta", {}) if regla else {}
        puntos = ficha.get("puntos", []) if isinstance(ficha, dict) else []
        if not isinstance(puntos, list) or not ref(punto) or punto not in puntos or estado_por_id.get(o.get("regla")) != "LISTA":
            falta("INTEGRAL_OBLIGACION_SIN_COBERTURA", oid, "Vincular obligación con regla y punto revisado; corregir la regla si procede")
        casos = filas(o.get("casos_requeridos"), "casos_requeridos", oid)
        if not casos and not ref(o.get("fundamento_sin_casos_ref")):
            falta("INTEGRAL_CASOS_NO_DETERMINADOS", oid, "Derivar casos de conducta, límites o contraejemplos según obligación y riesgo, o justificar que no aplican")
        evidencias = filas(o.get("evidencias", []), "evidencias", oid)
        vistos = set()
        for c in casos:
            c = objeto(c, "caso requerido", oid)
            cid = c.get("id")
            if not ref(cid) or cid in vistos or not ref(c.get("origen_ref")):
                falta("INTEGRAL_CASO_IDENTIDAD_INVALIDA", oid, "Fijar caso único y referencia de la obligación/riesgo que lo requiere")
                continue
            vistos.add(cid)
            donde = oid+":"+cid
            exigida = c.get("evidencia_requerida")
            if exigida not in ("PLAN", "EJECUTADA"):
                falta("INTEGRAL_MOMENTO_EVIDENCIA_NO_RESUELTO", donde, "Determinar con la fuente si se exige plan o ejecución")
                continue
            disponibles = [e for e in evidencias if isinstance(e, dict) and e.get("caso") == cid]
            if len(disponibles) != 1:
                falta("INTEGRAL_EVIDENCIA_NO_UNIVOCA", donde, "Aportar una evidencia de ejecución exacta del caso requerido")
                continue
            e = disponibles[0]
            if not ref(e.get("ref")) or not all(k in e for k in ("entrada", "esperado")):
                falta("INTEGRAL_CASO_SIN_PLAN", donde, "Referenciar el caso con entrada y resultado esperado")
                continue
            if e.get("estado") == "PLAN" and exigida == "PLAN":
                continue
            if e.get("estado") != "EJECUTADA" or "observado" not in e:
                falta("INTEGRAL_CASO_SIN_EJECUCION", donde, "Ejecutar caso y referenciar entrada y resultados esperado/observado")
                continue
            if huella(e["esperado"]) != huella(e["observado"]):
                falta("INTEGRAL_RESULTADO_DIVERGENTE", donde, "Derivar al responsable, corregir y reejecutar el caso")
        for e in evidencias:
            if not isinstance(e, dict) or not ref(e.get("caso")) or e["caso"] not in vistos:
                falta("INTEGRAL_EVIDENCIA_SIN_CASO", oid, "Vincular cada evidencia al caso exigido de la obligación")
    return {"estado": "CORREGIR" if fallos else "REVISION_SEMANTICA_PENDIENTE",
            "hallazgos": fallos, "huella": huella(revision),
            "advertencia": "Valida material declarado; no acredita autoridad, ejecución real ni aptitud para programar."}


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
    salida = {"negocio": datos["negocio"], "reglas": resultados}
    if "revision_integral" in datos:
        salida["revision_integral"] = revisar_integral(datos["revision_integral"], datos["reglas"], resultados)
    return salida


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("entrada", type=Path)
    a = p.parse_args()
    print(json.dumps(ejecutar(json.loads(a.entrada.read_text())), ensure_ascii=False, indent=2))
