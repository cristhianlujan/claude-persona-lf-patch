"""Adaptador de consumo aislado. No acredita la identidad de su llamador.

Las lecturas y validadores se inyectan desde el transporte de la operación,
nunca desde contenido del usuario. No abre ejecuciones ni invoca al juez.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[3]
ASSETS = ROOT / "sandbox/lf_contract_gate_test/transversal_assets"
paths = [ROOT / "scripts", ROOT / "skills/programming_analysis/runtime",
         ASSETS / "capability_selector", ASSETS / "validation_report"]
sys.path[:0] = list(map(str, paths))
try:
    from interface_catalog_v1 import discover_from_readback
    from validation_report import ValidationReport, run_layers
    from lf_revision_previa_reglas import ejecutar, huella
    from descubrimiento import consolidar
    from entregar import incremental
finally:
    for path in paths:
        sys.path.remove(str(path))


def _texto(value):
    return isinstance(value, str) and value.strip() == value and bool(value)


def _obj(value):
    return value if isinstance(value, dict) else {}


def _dominio(report, nombre, comprobar):
    # Los errores de los conectores pueden contener datos del transporte.
    try:
        comprobar(report)
    except Exception:
        report.check(nombre, False, "LECTURA_INCOMPLETA",
                     "Releer el contrato y la fuente del dominio en la misma ejecución")


def _incorporar(report, nombre, resultado):
    report.check(nombre, resultado.get("verdict") == "PASS", "REVISION_PENDIENTE",
                 "Corregir los hallazgos del dominio y repetir la validación")
    for error in resultado.get("failures", []):
        report.check(nombre + "/" + error["domain"], False, error["code"], error.get("detail"))


def entrada(alcance, *, leer_objeto, leer_dependencias, vigencia_pantalla=None):
    """Recupera identidad y aristas declaradas antes de permitir la expansión.

    leer_objeto devuelve la proyección del productor autorizado, con identidad
    y huella. Para API, codigo identifica la operación, no el nombre del módulo.
    vigencia_pantalla es el adaptador de fn_input_readiness_run_is_current.
    """
    report = ValidationReport(["alcance", "fuente", "dependencias"])
    a = _obj(alcance)
    kind, instancia = a.get("tipo"), a.get("instancia")
    identidad = ("execution_id", "instancia", "tipo", "codigo", "alcance_ref", "sha256")
    for campo in identidad:
        report.check("alcance", _texto(a.get(campo)), "IDENTIDAD_INCOMPLETA", "Fijar " + campo)
    report.check("alcance", instancia in ("lf_ops", "saly", "plataforma")
                 and kind in ("SCREEN", "MODULE", "PROCESS", "FLOW", "API"),
                 "ALCANCE_DESCONOCIDO", "Recuperar tipo e instancia del contrato")
    report.check("alcance", re.fullmatch("[a-f0-9]{64}", str(a.get("sha256"))) is not None,
                 "PIN_INVALIDO", "Fijar la huella publicada del objeto")
    screen = kind == "SCREEN"
    if screen:
        report.check("alcance", instancia == "lf_ops" and all(
            type(a.get(k)) is int and a[k] > 0 for k in ("run_id", "pantalla_id")),
            "PANTALLA_SIN_RUN", "Resolver la pantalla LF y su run exacto")
    else:
        report.check("alcance", not any(a.get(k) is not None for k in
                     ("run_id", "pantalla_id", "resolved_screen_code")),
                     "PANTALLA_AJENA", "Eliminar la sustitución de ámbito por pantalla")
    fuente, aristas = {}, []

    def resolver(r):
        if r.failures:
            r.check("fuente", False, "SIN_IDENTIDAD", "Reparar el alcance antes de leer")
            return
        fuente.update(_obj(leer_objeto(dict(a))))
        for key in identidad + (("pantalla_id", "run_id") if screen else ()):
            r.check("fuente", type(fuente.get(key)) is type(a[key]) and fuente.get(key) == a[key],
                    "OBJETO_DIVERGENTE", "Releer " + key + " del mismo objeto")
        if screen and not r.failures:
            r.check("fuente", callable(vigencia_pantalla) and vigencia_pantalla(a["run_id"]) is True,
                    "VIGENCIA_NO_ACREDITADA", "Consultar fn_input_readiness_run_is_current")
    _dominio(report, "fuente", resolver)

    def declarar(r):
        if r.failures:
            r.check("dependencias", False, "LECTURA_BLOQUEADA", "Resolver la fuente antes de expandir")
            return
        filas = leer_dependencias(dict(fuente))
        if r.check("dependencias", isinstance(filas, list), "SIN_LECTURA",
                   "Recuperar relaciones y contratos publicados, incluso si no hay filas"):
            for fila in filas:
                f = _obj(fila)
                r.check("dependencias", f.get("alcance_ref") == a["alcance_ref"]
                        and f.get("execution_id") == a["execution_id"] and _texto(f.get("fuente_ref")),
                        "ARISTA_SIN_ORIGEN", "Recuperar la arista del alcance fijado")
                aristas.append(f)
    _dominio(report, "dependencias", declarar)
    return {"fuente": fuente, "declaradas": aristas, "validation_report": report.result(),
            "effect_authority": False}


def revisar_lote(alcance, datos, *, leer_objeto, leer_dependencias, leer_resultados,
                 requisito, lectura_selector, validar_vinculo, vigencia_pantalla=None,
                 validar_evidencia=None, referencia=None, tamano_lote=256,
                 validar_etapa=None, leer_semantica=None):
    """Consume el lote de resultados del Harness. No crea un segundo dispatcher.

    validar_vinculo contrasta la selección, el alcance y las proyecciones
    normativas contra el contrato y los pines de la ejecución en el servidor.
    Solo el llamador gobernado puede proporcionar la referencia independiente.
    """
    report = ValidationReport(["entrada", "selector", "motores", "normativa"])
    base = entrada(alcance, leer_objeto=leer_objeto, leer_dependencias=leer_dependencias,
                   vigencia_pantalla=vigencia_pantalla)
    _incorporar(report, "entrada", base["validation_report"])
    a = _obj(alcance)
    revision = _obj(_obj(datos).get("revision_integral"))
    transversal = _obj(revision.get("transversal"))
    report.check("entrada", _obj(datos).get("negocio") == a.get("instancia")
                 and transversal.get("alcance_ref") == a.get("alcance_ref") and bool(transversal),
                 "INVENTARIO_AJENO", "Vincular la revisión al mismo objeto y negocio")
    salida = {"entrada": base, "effect_authority": False}

    def selector(r):
        seleccion = discover_from_readback(requisito, lectura_selector, "PINNED", a.get("execution_id"))
        salida["selector"] = seleccion
        if r.check("selector", seleccion.get("candidates") and not seleccion.get("unresolved"),
                   "INTERFAZ_SIN_PIN", "Resolver el binding compatible para la ejecución"):
            r.check("selector", not r.failures and validar_vinculo(base, seleccion, datos) is True,
                    "VINCULO_PENDIENTE", "Acreditar alcance, inventario, productores y admisión")
    _dominio(report, "selector", selector)

    def consumir(r):
        if r.failures:
            r.check("motores", False, "SIN_ADMISION", "Recuperar el mismo contrato antes de expandir")
            return
        lote = _obj(leer_resultados(base))
        r.check("motores", lote.get("execution_id") == a["execution_id"]
                and lote.get("entrada_sha256") == huella(base),
                "LOTE_AJENO", "Releer resultados fijados a la entrada y aristas exactas")
        if r.failures:
            return
        motores = dict(_obj(lote.get("motores")))
        for reservado in ("semantica", "incremental"):
            if reservado in motores:
                r.check("motores", False, "FASE_INCORRECTA", "Recuperar " + reservado + " en su etapa")
                del motores[reservado]
        for nombre in ("familias", "grafo", "contratos", "metadatos"):
            r.check("motores", nombre in motores, "FALTA_MOTOR", "Recuperar " + nombre)
        if a["tipo"] == "MODULE":
            previo, actual = _obj(lote.get("anterior")), _obj(lote.get("actual"))
            if r.check("motores", actual.get("negocio") == a["instancia"]
                       and actual.get("modulo") == a["codigo"] and bool(previo),
                       "SIN_BASE", "Recuperar inventarios comparables del mismo módulo"):
                def comparar(_):
                    delta = incremental(actual, previo, ampliado=True)
                    salida["incremental"] = delta
                    revisar = set(delta["rehacer"] + delta["revisar"] + delta["no_citada"])
                    motores["incremental"] = [
                        dict(v, negocio=actual["negocio"]) for v in actual["vigentes"]
                        if v["regla"] in revisar]
                _dominio(r, "incremental", comparar)
        resultado = consolidar(motores, referencia=referencia, tamano_lote=tamano_lote)
        salida["descubrimiento"] = resultado
        _incorporar(r, "motores", resultado["validation_report"])
        descubiertas = {(p["negocio"], p["regla"]) for p in resultado["union"]}
        for item in revision.get("obligaciones", []):
            obligacion = _obj(item)
            if obligacion.get("disposition") == "APPLICABLE_DUE":
                clave = (obligacion.get("instancia"), obligacion.get("regla"))
                r.check("motores", all(map(_texto, clave)) and clave in descubiertas,
                        "OBLIGACION_SIN_HALLAZGO", "Recuperar la procedencia para " + str(obligacion.get("id")))
        for pin in resultado["union"]:
            r.check("motores", pin["negocio"] in (a["instancia"], "plataforma"),
                    "NEGOCIO_AJENO", "Reconciliar procedencia antes de considerar el candidato")
    _dominio(report, "motores", consumir)

    def normativa(r):
        # La revisión independiente sigue aportando hallazgos si la entrada falla.
        validar = validar_evidencia if not r.failures else None
        revision_local = ejecutar(datos, validar_evidencia=validar)
        salida["revision"] = revision_local
        integral = _obj(revision_local.get("revision_integral"))
        _incorporar(r, "normativa", _obj(integral.get("validation_report")))
    _dominio(report, "normativa", normativa)
    # El recibo de etapa debe abarcar la revisión y el conjunto fijado, no
    # solo la validez de la estructura de cada evidencia individual.
    if leer_semantica is not None:
        def comprobar_etapa(r):
            if r.failures:
                return
            r.check("G05", callable(validar_etapa) and validar_etapa(a, huella(salida)) is True,
                    "SIN_RECIBO_ETAPA", "Releer G05 de la misma ejecución y material")
        _dominio(report, "G05", comprobar_etapa)

        def contraste(r):
            previo = salida["descubrimiento"]
            # Reconstruir las colecciones con multiplicidad, sin volver a leer
            # los productores ni perder motores que entregaron cero hallazgos.
            colecciones = {k: [] for k in previo["por_motor"]}
            for candidato in previo["candidatos"]:
                for h in candidato["hallazgos"]:
                    colecciones[h["motor"]].extend([h["material"]] * h["cantidad"])
            receipt = _obj(leer_semantica(a, previo["union"]))
            if not r.check("semantica", receipt.get("execution_id") == a["execution_id"]
                           and receipt.get("entrada_sha256") == huella(previo["union"])
                           and _texto(receipt.get("fuente_ref")), "CONTRASTE_AJENO",
                           "Vincular la referencia semántica al conjunto del mismo despacho"):
                return
            colecciones["semantica"] = receipt.get("hallazgos")
            total = consolidar(colecciones, referencia=referencia, tamano_lote=tamano_lote)
            _incorporar(r, "semantica", total["validation_report"])
            for pin in total["union"]:
                r.check("semantica", pin["negocio"] in (a["instancia"], "plataforma"),
                        "NEGOCIO_AJENO", "Resolver la instancia del hallazgo")
            salida["contraste"] = total
            salida["contraste_ref"] = receipt["fuente_ref"]
        fase = run_layers(lambda: report, lambda r: _dominio(r, "semantica", contraste))
        salida["contraste_invocado"] = fase["cognitive_invoked"]
    salida["validation_report"] = report.result()
    salida["siguiente"] = "REVISION_SEMANTICA_PENDIENTE" if report.passed else "CORREGIR"
    if report.passed and "contraste" in salida:
        salida["siguiente"] = "RECONCILIAR_ANTES_DEL_JUEZ"
    return salida
