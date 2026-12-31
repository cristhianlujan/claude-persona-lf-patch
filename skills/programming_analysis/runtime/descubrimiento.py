"""Consolidación local de resultados de descubrimiento ya producidos.

El consumidor entrega una lectura por motor para el mismo alcance y corte.
Se incluyen motores sin coincidencias con un iterable vacío. No se seleccionan
ni ejecutan proveedores aquí. La concurrencia y los pines pertenecen al Harness.
"""
from collections import Counter, defaultdict
import json
from pathlib import Path
import re
import sys
from time import perf_counter_ns

sys.path.insert(0, str(Path(__file__).resolve().parents[3] /
                       "sandbox/lf_contract_gate_test/transversal_assets/validation_report"))
try:
    from validation_report import ValidationReport
finally:
    del sys.path[0]

PIN = ("negocio", "regla", "version", "hash")


def _texto(valor):
    return isinstance(valor, str) and valor.strip() == valor and bool(valor)


def _pines(claves):
    return [dict(zip(PIN, clave)) for clave in sorted(claves)]


def _medir(encontradas, esperadas):
    return {"aciertos": len(encontradas & esperadas),
            "omisiones": len(esperadas - encontradas),
            "falsos_positivos": len(encontradas - esperadas)}


def _lotes(filas, limite, informe, dominio):
    lote = []
    try:
        for fila in filas:
            lote.append(fila)
            if len(lote) == limite:
                yield lote
                lote = []
    except Exception as exc:
        # Un productor interrumpido no borra su último lote ni habilita métricas.
        informe.check(dominio, False, "LECTURA_INCOMPLETA",
                      f"Recuperar resultados del productor ({type(exc).__name__})")
    if lote:
        yield lote


def consolidar(motores, *, referencia=None, tamano_lote=256):
    """Une pines exactos sin resolver aplicabilidad, vigencia ni pertinencia.

    motores: nombre -> iterable de objetos JSON con negocio, regla, version,
    hash y fuente_ref más el material de procedencia de cada hallazgo.
    referencia: pines de un oráculo externo completo del mismo alcance, si
    está acreditado. No usar la unión de candidatos como verdad de referencia.

    La lectura en flujo acepta lotes consecutivos. La salida conserva cada procedencia
    distinta y la multiplicidad exacta. Tiempo local incluye lectura de lotes.
    """
    inicio = perf_counter_ns()
    informe = ValidationReport()
    por_motor = {}
    hallazgos = defaultdict(Counter)
    revisiones = defaultdict(set)
    lotes = Counter()
    limite_valido = type(tamano_lote) is int and 0 < tamano_lote <= sys.maxsize
    informe.check("lotes", limite_valido, "LOTE_INVALIDO", "Fijar un tamaño de lote entero positivo")
    informe.check("motores", isinstance(motores, dict) and bool(motores),
                  "MOTORES_AUSENTES", "Recuperar la salida de cada motor declarado")

    def consumir(filas, claves, motor=None):
        dominio = "referencia" if motor is None else "motor:" + motor
        if not informe.check(dominio, not isinstance(filas, (str, bytes, dict)) and hasattr(filas, "__iter__"),
                             "FILAS_INVALIDAS", "Aportar una colección de hallazgos"):
            return
        numero = 0
        for lote in _lotes(filas, tamano_lote, informe, dominio):
            if motor is not None:
                lotes[motor] += 1
            for fila in lote:
                numero += 1
                if not informe.check(dominio, isinstance(fila, dict), "FILA_INVALIDA",
                                     f"Recuperar el objeto de la fila {numero}"):
                    continue
                campos = PIN if motor is None else PIN + ("fuente_ref",)
                valida = True
                for campo in campos:
                    valor = fila.get(campo)
                    ok = _texto(valor)
                    if campo == "version":
                        ok = type(valor) is int and valor > 0
                    if campo == "hash":
                        ok = ok and bool(re.fullmatch("[0-9a-f]{64}", valor))
                    valida &= informe.check(dominio, ok, "CAMPO_INVALIDO",
                                            f"Fijar {campo} en la fila {numero}")
                if not valida:
                    continue
                clave = tuple(fila[c] for c in PIN)
                if motor is not None:
                    try:
                        material = json.dumps(fila, ensure_ascii=False, sort_keys=True, allow_nan=False)
                    except (TypeError, ValueError, RecursionError):
                        informe.check(dominio, False, "MATERIAL_INVALIDO",
                                      f"Recuperar JSON válido en la fila {numero}")
                        continue
                    hallazgos[clave][motor, material] += 1
                revisiones[(dominio == "referencia", *clave[:2])].add(clave[2:])
                claves.add(clave)

    if limite_valido and isinstance(motores, dict):
        for motor, filas in motores.items():
            if not informe.check("motores", _texto(motor), "MOTOR_INVALIDO",
                                 "Identificar el productor de cada colección"):
                continue
            por_motor[motor] = set()
            informe.run_domain("motor:" + motor, lambda _: consumir(filas, por_motor[motor], motor))
    esperadas = set()
    if limite_valido and referencia is not None:
        informe.run_domain("referencia", lambda _: consumir(referencia, esperadas))
    for (es_ref, negocio, regla), pines in sorted(revisiones.items()):
        informe.check("referencia" if es_ref else "vigencia", len(pines) == 1,
                      "PINES_CONTRADICTORIOS", f"Resolver la versión vigente de {negocio}/{regla}")
    union = set(hallazgos)
    interseccion = set.intersection(*por_motor.values()) if por_motor else set()
    exclusivos = {nombre: set() for nombre in por_motor}
    candidatos = []
    for clave in sorted(union):
        fuentes = hallazgos[clave]
        origenes = {motor for motor, _ in fuentes}
        if len(origenes) == 1:
            exclusivos[next(iter(origenes))].add(clave)
        candidatos.append({**dict(zip(PIN, clave)), "aplicabilidad": "PENDIENTE",
                           "hallazgos": [{"motor": motor, "material": json.loads(material), "cantidad": n}
                                          for (motor, material), n in sorted(fuentes.items())]})
    medir = referencia is not None and informe.passed
    metricas = {"estado": "MEDIDO" if medir else "SIN_MEDIR",
                "union": _medir(union, esperadas) if medir else None,
                "por_motor": {m: _medir(p, esperadas) if medir else None for m, p in por_motor.items()},
                "lotes": {m: lotes[m] for m in por_motor},
                "tokens_consolidacion": 0, "tokens_motores": None}
    salida = {"candidatos": candidatos, "union": _pines(union), "interseccion": _pines(interseccion),
              "por_motor": {m: _pines(p) for m, p in por_motor.items()},
              "exclusivos": {m: _pines(p) for m, p in exclusivos.items()},
              "diferencias": {m: {n: _pines(p - q) for n, q in por_motor.items() if n != m}
                              for m, p in por_motor.items()},
              "metricas": metricas, "validation_report": informe.result()}
    metricas["tiempo_consolidacion_ms"] = (perf_counter_ns() - inicio) / 1_000_000
    return salida
