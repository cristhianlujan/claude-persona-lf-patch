#!/usr/bin/env python3
"""Revisión local de cobertura, no valida ni propone en Núcleo."""
import argparse
import hashlib
import json
import runpy
from collections import defaultdict
from datetime import datetime
from pathlib import Path
from functools import lru_cache


def huella(obj):
    return hashlib.sha256(json.dumps(obj, ensure_ascii=False, sort_keys=True,
                                    separators=(",", ":")).encode()).hexdigest()


def _referencias(nodo, clave):
    if isinstance(nodo, dict):
        if isinstance(nodo.get(clave), str):
            yield nodo[clave]
        for v in nodo.values():
            yield from _referencias(v, clave)
    elif isinstance(nodo, list):
        for v in nodo:
            yield from _referencias(v, clave)


def hechos(nodo):
    yield from _referencias(nodo, "hecho")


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
        por_caso = defaultdict(list)
        for evidencia in evidencias:
            if isinstance(evidencia, dict) and ref(evidencia.get("caso")):
                por_caso[evidencia["caso"]].append(evidencia)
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
            disponibles = por_caso[cid]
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


DIMENSIONES = ("completitud", "contradicciones", "temporalidad", "concurrencia",
               "excepciones", "parametros", "hechos", "productores")
CASOS_POR_DIMENSION = {"temporalidad": "LIMITE", "concurrencia": "CONCURRENCIA",
                       "excepciones": "EXCEPCION"}


def _texto(v):
    return isinstance(v, str) and bool(v.strip()) and v == v.strip()


def _objeto(v):
    return v if isinstance(v, dict) else {}


def _lista(v):
    return v if isinstance(v, list) else []


def _instante(v):
    if _texto(v):
        try:
            fecha = datetime.fromisoformat(v.replace("Z", "+00:00"))
            if fecha.tzinfo is not None:
                return fecha
        except ValueError:
            pass
    return None


def _solapadas(operaciones):
    intervalos = {}
    for item in _lista(operaciones):
        op = _objeto(item)
        clave = op.get("id")
        inicio, fin = _instante(op.get("inicio")), _instante(op.get("fin"))
        if not _texto(clave) or clave in intervalos or not inicio or not fin or inicio >= fin:
            return False
        intervalos[clave] = (inicio, fin)
    orden = sorted(intervalos.values())
    return any(a[1] > b[0] for a, b in zip(orden, orden[1:]))


@lru_cache(maxsize=1)
def _clase_informe():
    # Mantener el modo anterior autónomo sin tocar sys.path en trabajos concurrentes.
    assets = Path(__file__).resolve().parents[1] / "sandbox/lf_contract_gate_test/transversal_assets"
    return runpy.run_path(str(assets / "validation_report/validation_report.py"))["ValidationReport"]


def _comprobar_ejecucion(informe, sobre, validar_evidencia):
    evidencia = sobre["evidencia"]
    lugar = [sobre["obligacion"], evidencia["caso"]]
    payload = _objeto(evidencia.get("payload"))
    esquema = payload.get("schema_version") or payload.get("evidence_schema_version")
    if not informe.check("G05", callable(validar_evidencia) and _texto(esquema),
                         "G05_SIN_VINCULO", {"donde": lugar, "corregir": "Recuperar payload tipado y validador autenticado"}):
        return

    def validar(s):
        # Una excepción del transporte puede contener datos privados.
        try:
            if validar_evidencia(s) is True:
                return True
        except Exception:
            pass
        return [{"donde": lugar, "corregir": "Revalidar payload y vínculo del caso con G05"}]

    informe.check_typed("G05", sobre, validar, "G05_EVIDENCIA_INVALIDA")


def _revisar_transversal(revision, reglas, salida, validar_evidencia):
    """Diagnóstico optativo sobre una proyección del inventario, sin autoridad.

    validar_evidencia lo inyecta el transporte autenticado. Solo True confirma
    que el payload pasó G05 y que su ejecución, plan y origen están vinculados.
    Ni un valor del JSON ni este diagnóstico pueden emitir ese recibo.
    """
    ValidationReport = _clase_informe()
    integral = salida["revision_integral"]
    datos = _objeto(revision["transversal"])
    informe = ValidationReport(name="revision_transversal")

    def comprobar(dominio, ok, codigo, donde, accion):
        return informe.check(dominio, ok, codigo, {"donde": donde, "corregir": accion})

    def identificadores(valor, donde):
        ids = {x for x in _lista(valor) if _texto(x)}
        comprobar("inventario", isinstance(valor, list) and len(ids) == len(valor),
                  "IDS_INVALIDOS", donde, "Fijar una lista de identidades únicas")
        return ids

    for resultado in [integral] + salida["reglas"]:
        for h in resultado["hallazgos"]:
            lugar = h.get("donde")
            if resultado is not integral:
                lugar = [resultado["regla"], lugar]
                integral["hallazgos"].append({**h, "donde": lugar})
            comprobar("revision_previa", False, h["codigo"], lugar, h["corregir"])

    negocio = salida["negocio"]
    alcance = datos.get("alcance_ref")
    comprobar("inventario", negocio in ("saly", "lf_ops", "plataforma")
              and datos.get("instancia") == negocio and _texto(alcance),
              "ALCANCE_INVALIDO", "alcance", "Vincular instancia y referencia del objeto")
    familias = set()
    for i, fila in enumerate(_lista(datos.get("familias"))):
        f = _objeto(fila)
        clave = (f.get("instancia"), f.get("codigo"))
        if comprobar("inventario", clave[0] in ("lf_ops", "saly", "plataforma") and all(map(_texto, clave))
                     and clave not in familias and _texto(f.get("fuente_ref"))
                     and f.get("estado") in ("ACTIVA", "EN_FORMACION"),
                     "FAMILIA_INVALIDA", i, "Resolver familia por instancia, código, estado y fuente"):
            familias.add(clave)
    comprobar("inventario", familias, "SIN_FAMILIAS", "familias", "Leer las familias del ámbito")
    por_regla = {}
    comprobar("inventario", isinstance(reglas, list), "ENTRADA_INCOMPLETA",
              "reglas", "Entregar la lista de reglas del alcance")
    for i, fila in enumerate(_lista(reglas)):
        r = _objeto(fila)
        rid = r.get("regla")
        if comprobar("inventario", _texto(rid) and rid not in por_regla,
                     "REGLA_AMBIGUA", i, "Desambiguar la identidad antes de detectar cobertura"):
            por_regla[rid] = _objeto(r.get("ficha_propuesta"))

    requeridas = identificadores(datos.get("obligaciones_ids"), "inventario")
    obligaciones = [_objeto(o) for o in _lista(revision.get("obligaciones"))]
    presentes = {o["id"] for o in obligaciones if _texto(o.get("id"))}
    for oid in sorted(requeridas ^ presentes):
        comprobar("inventario", False, "INVENTARIO_DIVERGENTE", oid,
                  "Cotejar la obligación faltante o adicional con la fuente fijada")
    dimensiones = _objeto(datos.get("dimensiones"))
    por_dimension = defaultdict(set)
    for nombre in sorted(set(DIMENSIONES) | dimensiones.keys()):
        d = _objeto(dimensiones.get(nombre))
        ids = identificadores(d.get("obligaciones_ids"), nombre)
        aplica = d.get("disposition")
        comprobar("dimensiones", _texto(d.get("fundamento_ref")) and ids <= requeridas
                  and ((aplica == "APPLICABLE_DUE" and ids) or
                       (aplica == "NOT_DUE" and not ids)),
                  "DIMENSION_SIN_RESPALDO", nombre, "Justificar aplicabilidad y vincular obligaciones exigibles")
        if aplica == "APPLICABLE_DUE":
            for oid in ids:
                por_dimension[oid].add(nombre)

    productores = _objeto(datos.get("productores"))
    parametros = _objeto(datos.get("parametros"))
    vistos = set()
    planes = {}
    pendientes = []
    estados = {"PLAN": 0, "EJECUTADA": 0}
    for o in obligaciones:
        oid = o.get("id")
        if not _texto(oid):
            continue  # La revisión integral ya informa la identidad inválida.
        clave = (o.get("instancia"), o.get("familia"))
        comprobar("inventario", all(map(_texto, clave)) and clave in familias
                  and clave[0] in (negocio, "plataforma") and _texto(o.get("autoridad")),
                  "OBLIGACION_SIN_ORIGEN", oid, "Identificar instancia, familia y autoridad de la obligación")
        exigible = o.get("disposition") == "APPLICABLE_DUE"
        dims = por_dimension.get(oid, set())
        comprobar("dimensiones", bool(dims) == exigible, "OBLIGACION_DESVINCULADA", oid,
                  "Conciliar la exigibilidad de la obligación y sus dimensiones")
        if not exigible:
            pendientes.append(oid)
            continue
        rid = o.get("regla")
        ficha = por_regla.get(rid, {}) if _texto(rid) else {}
        if ficha:
            vistos.add(rid)
        comprobar("vinculos", ficha and all(ficha.get(k) == o.get(k) for k in
                                           ("instancia", "familia", "autoridad")),
                  "AUTORIDAD_DIVERGENTE", oid, "Cotejar la ficha con la identidad y autoridad de origen")
        condicion = ficha.get("condicion")
        declarados = set(hechos(condicion))
        comprobar("vinculos", declarados, "CONDICION_SIN_HECHOS", oid, "Recuperar hechos de la condición")
        for hecho in sorted(declarados):
            comprobar("vinculos", _texto(productores.get(hecho)), "PRODUCTOR_AUSENTE",
                      [oid, hecho], "Vincular productor vigente del hecho para esta ocurrencia")
        for param in sorted(set(_referencias(condicion, "param"))):
            comprobar("vinculos", _texto(parametros.get(param)), "PARAMETRO_AUSENTE",
                      [oid, param], "Vincular valor y versión de la fuente de configuración")
        tipos = {"NORMAL", "CONTRARIO"} | {CASOS_POR_DIMENSION[d] for d in dims if d in CASOS_POR_DIMENSION}
        casos = {}
        for caso in map(_objeto, _lista(o.get("casos_requeridos"))):
            cid, tipo = caso.get("id"), caso.get("tipo")
            if comprobar("conducta", _texto(cid) and _texto(tipo), "CASO_SIN_TIPO", oid,
                         "Identificar el tipo de conducta exigida por la fuente"):
                casos[cid] = tipo
        for tipo in sorted(tipos - set(casos.values())):
            comprobar("conducta", False, "CONDUCTA_FALTANTE", [oid, tipo],
                      "Derivar el caso de la obligación y documentar su resultado observable")

        efectos = defaultdict(set)
        cubiertos = set()
        for evidencia in map(_objeto, _lista(o.get("evidencias"))):
            cid = evidencia.get("caso")
            if not _texto(cid) or cid not in casos:
                continue
            tipo = casos[cid]
            lugar = [oid, cid]
            entrada = _objeto(evidencia.get("entrada"))
            estado = entrada.get("estado_inicial")
            accion = entrada.get("accion")
            valores = _objeto(entrada.get("hechos"))
            cubiertos.update(valores.keys() & declarados)
            esperado = _objeto(evidencia.get("esperado"))
            comprobar("conducta", _texto(estado) and _texto(accion) and valores.keys() & declarados
                      and _texto(esperado.get("estado_final")) and _texto(esperado.get("efecto")),
                      "CONDUCTA_NO_OBSERVABLE", lugar,
                      "Registrar acción, estado inicial, hechos, estado final y efecto esperado")
            if tipo == "LIMITE":
                comprobar("conducta", _instante(entrada.get("instante")), "INSTANTE_INVALIDO",
                          lugar, "Fijar el instante del límite con zona horaria")
            if tipo == "CONCURRENCIA":
                comprobar("conducta", _solapadas(entrada.get("operaciones")), "SIN_SOLAPAMIENTO",
                          lugar, "Aportar intervalos concurrentes de operaciones distintas")
            if tipo == "EXCEPCION":
                comprobar("conducta", _texto(entrada.get("excepcion")), "EXCEPCION_AUSENTE",
                          lugar, "Indicar la excepción ejercida")
            identidad = huella(entrada)
            resultado = huella(esperado)
            anterior, origen = planes.setdefault(identidad, (resultado, lugar))
            comprobar("contradicciones", anterior == resultado, "EXPECTATIVAS_CONTRADICTORIAS",
                      [origen, lugar], "Resolver expectativas distintas para la misma entrada del ámbito")
            efectos[tipo].add(huella([esperado.get("estado_final"), esperado.get("efecto")]))
            if evidencia.get("estado") == "PLAN":
                estados["PLAN"] += 1
                comprobar("conducta", "observado" not in evidencia, "PLAN_CON_OBSERVACION", lugar,
                          "Separar el plan de la ejecución observada y su recibo")
            if evidencia.get("estado") == "EJECUTADA":
                estados["EJECUTADA"] += 1
                sobre = {"instancia": negocio, "alcance_ref": alcance, "contexto_ref": revision.get("contexto_ref"),
                         "inventario_ref": revision.get("inventario_ref"), "obligacion": oid, "regla": rid,
                         "huella_regla": huella(ficha), "evidencia": evidencia}
                _comprobar_ejecucion(informe, sobre, validar_evidencia)
        for hecho in sorted(declarados - cubiertos):
            comprobar("conducta", False, "HECHO_SIN_CONDUCTA", [oid, hecho],
                      "Ejercitar el hecho en una transición de comportamiento")
        comprobar("conducta", efectos["NORMAL"] and efectos["CONTRARIO"]
                  and efectos["NORMAL"].isdisjoint(efectos["CONTRARIO"]),
                  "SIN_CONTRASTE", oid, "Comprobar resultados observables opuestos para normal y contrario")
    for rid in sorted(por_regla.keys() - vistos):
        comprobar("inventario", False, "REGLA_SIN_OBLIGACION", rid,
                  "Vincular la regla o separar el hallazgo pendiente del conjunto revisado")
    integral["casos_declarados"] = estados
    integral["diferidas"] = pendientes
    integral["huella_con_reglas"] = huella([negocio, revision, reglas])
    integral["validation_report"] = informe.result()
    for fallo in informe.failures:
        if fallo["domain"] != "revision_previa":
            detalle = _objeto(fallo.get("detail"))
            integral["hallazgos"].append({"codigo": fallo["code"], "donde": detalle.get("donde", "G05"),
                                           "corregir": detalle.get("corregir", "Revalidar la evidencia con G05")})
    if not informe.passed:
        integral["estado"] = "CORREGIR"


def ejecutar(datos, *, validar_evidencia=None):
    revision = datos.get("revision_integral")
    transversal = isinstance(revision, dict) and "transversal" in revision
    if datos.get("negocio") not in ("saly", "lf_ops") and not transversal:
        raise ValueError("Negocio sin soporte")
    resultados = []
    reglas = datos.get("reglas") if transversal else datos["reglas"]
    if transversal and not isinstance(reglas, list):
        reglas = []
    for r in reglas:
        try:
            resultados.append(revisar(r))
        except (KeyError, TypeError, AttributeError, ValueError):
            resultados.append({"regla": _objeto(r).get("regla"), "estado":"CORREGIR", "huella":huella(r),
                                "hallazgos":[{"codigo":"ENTRADA_INCOMPLETA","corregir":"Completar ficha, puntos, pruebas, texto publicado y cobertura"}]})
    salida = {"negocio": datos.get("negocio"), "reglas": resultados}
    if "revision_integral" in datos:
        salida["revision_integral"] = revisar_integral(revision, reglas, resultados)
        if transversal:
            _revisar_transversal(revision, datos.get('reglas'), salida, validar_evidencia)
    return salida


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("entrada", type=Path)
    a = p.parse_args()
    print(json.dumps(ejecutar(json.loads(a.entrada.read_text())), ensure_ascii=False, indent=2))
