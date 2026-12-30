"""Controles que comparan la ficha con las reglas publicadas. Funciones puras; devuelven todos los defectos.

1. Regla vigente: cada regla usada es la versión vigente y conserva su huella.
2. Reglas completas: cada regla vigente del módulo está entera en la ficha o tiene un motivo para no estar.
3. Valor con respaldo: cada número del negocio cita una regla o una decisión que dice ese número.
4. Vacíos declarados: lo que la ficha deja sin definir está dicho, con quién lo define.
5. Contenido mínimo: no faltan validaciones, textos ni el aviso de error de red.
6. Enlaces: cada uno lleva a una página que existe o está anotada como pendiente.
7. Dimensiones: cada una de contracts/dimensiones.json tiene respuesta; el silencio no vale como «no aplica».
"""
import json
import re
from pathlib import Path

import completar

CONTRATOS = Path(__file__).resolve().parents[1] / "contracts"
FUERA = json.loads((CONTRATOS / "valores_fuera_de_control.json").read_text("utf-8"))
MINIMO = json.loads((CONTRATOS / "contenido_minimo.json").read_text("utf-8"))
DIMENSIONES = json.loads((CONTRATOS / "dimensiones.json").read_text("utf-8"))["dimensiones"]
ARCHIVOS = ("screen_contract.json", "direct_rules.json", "effective_rules.json", "policies.json")
SIN_REVISAR = ":rol_no_clasificado"
# Vacíos que un programa puede ver, con el control que los busca. Los demás códigos de `sin_definir` los anota quien analiza.
FAMILIAS = {"FICHA_INCOMPLETA": 4, "PANTALLA_SIN_RUTA": 4, "PANTALLA_SIN_SERVICIO": 4,
            "CAMPO_SIN_VALIDACION": 5, "CAMPO_SIN_TEXTO": 5, "VALIDACION_SIN_MENSAJE": 5, "ELEMENTO_SIN_TEXTO": 5, "ERROR_SIN_MENSAJE": 5,
            "SIN_AVISO_DE_RED": 5, "ENLACE_SIN_PAGINA": 6}
PALABRAS = {"un": 1, "una": 1, "uno": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
            "ocho": 8, "nueve": 9, "diez": 10, "quince": 15, "veinte": 20, "treinta": 30, "sesenta": 60}
UNIDADES = {"segundo": 1, "segundos": 1, "s": 1, "minuto": 60, "minutos": 60, "min": 60, "hora": 3600, "horas": 3600,
            "h": 3600, "día": 86400, "días": 86400}
CLAVES_DE_TIEMPO = (("ms", 0.001), ("seconds?", 1), ("minutes?", 60), ("hours?", 3600), ("days?", 86400))
CANTIDAD = re.compile(r"(?<![\w.,])(\d+(?:[.,]\d+)?|" + "|".join(PALABRAS) + r")(?:\s*(" +
                      "|".join(sorted(UNIDADES, key=len, reverse=True)) + r")\b)?(?![\w]|[.,]\d)", re.I)


def defecto(control, codigo, donde, pregunta):
    return {"control": control, "codigo": codigo, "donde": donde, "pregunta": pregunta}


def leer_ficha(carpeta):
    datos = {}
    for nombre in ARCHIVOS:
        ruta = Path(carpeta) / nombre
        datos[nombre] = json.loads(ruta.read_text("utf-8")) if ruta.is_file() else {}
    return datos


def _numeros(nodo, ruta, tipos=(int, float)):
    if isinstance(nodo, dict):
        for clave, valor in nodo.items():
            if clave not in FUERA["claves"]:
                yield from _numeros(valor, ruta + (clave,), tipos)
    elif isinstance(nodo, list):
        for i, valor in enumerate(nodo):
            nombre = i
            if isinstance(valor, dict):
                nombre = valor.get("code") or valor.get("error_code") or valor.get("field_code") or i
            yield from _numeros(valor, ruta + (nombre,), tipos)
    elif type(nodo) in tipos:
        yield "/".join(map(str, ruta)), nodo


def valores(ficha, comparar=False):
    """{ruta: [valores]}. Una regla repetida en dos archivos comparte ruta, así se nota si no coinciden."""
    salida = {}

    def sumar(pares):
        for ruta, valor in pares:
            vistos = salida.setdefault(ruta, [])
            if not any(v == valor and (type(v) is bool) == (type(valor) is bool) for v in vistos):
                vistos.append(valor)

    contrato = ficha["screen_contract.json"].get("contract", {})
    # rules y policies del contrato son índices; su contenido se lee de su propio archivo.
    for seccion, contenido in contrato.items():
        if seccion not in FUERA["secciones"] and seccion not in ("rules", "policies"):
            sumar(_numeros(contenido, ("pantalla", seccion)))
    tipos = (int, float, str, bool) if comparar else (int, float)
    for fila in ficha["direct_rules.json"].get("valor_config", []):
        sumar(_numeros(fila.get("valor_config"), ("reglas", fila.get("code")), tipos))
    for fila in ficha["effective_rules.json"].get("rules", []):
        sumar(_numeros(fila.get("config"), ("reglas", fila.get("code")), tipos))
    for i, fila in enumerate(ficha["policies.json"].get("policy_objects", [])):
        sumar(_numeros(fila.get("parameters"), ("politicas", fila.get("policy_id", i))))
    return salida


def codigos(ficha):
    filas = ficha["direct_rules.json"].get("linked_rules", []) + ficha["effective_rules.json"].get("rules", [])
    return {f["code"] for f in filas if f.get("code")}


def cantidades(texto):
    """Cantidades que dice un texto, en cifras o palabras: (número, segundos o None si no lleva unidad de tiempo)."""
    salida = []
    for numero, unidad in CANTIDAD.findall(texto):
        n = PALABRAS.get(numero.lower())
        n = float(numero.replace(",", ".")) if n is None else float(n)
        salida.append((n, n * UNIDADES[unidad.lower()] if unidad else None))
    return salida


def dice_el_valor(texto, clave, valor):
    """Compara con la unidad que lleva el nombre del dato: lock_seconds 900 equivale a «15 minutos»."""
    unidad = next((u for parte, u in CLAVES_DE_TIEMPO if re.search(rf"(?:^|_){parte}(?:_|$)", clave)), None)
    for numero, segundos in cantidades(texto):
        if unidad is not None and segundos is not None:
            if abs(segundos - valor * unidad) < 1e-6:
                return True
        elif numero == valor:
            return True
    return False


def _plano(texto):
    return re.sub(r"\s+", " ", str(texto or "")).strip()


def _textos(nodo):
    if isinstance(nodo, dict):
        nodo = nodo.values()
    if isinstance(nodo, str):
        yield _plano(nodo)
    elif not isinstance(nodo, (int, float, type(None))):
        for valor in nodo:
            yield from _textos(valor)


def es_puente(ficha, traza):
    """Diferencia a propósito: la declara la propia ficha o la confirma quien la llenó. Sin eso, es una corrección."""
    puente = traza.get("puente") or {}
    cita, confirmado = _plano(puente.get("cita")), puente.get("confirmado") or {}
    declarado = bool(cita) and any(cita in t for t in _textos(ficha))
    confirmado = bool(_plano(confirmado.get("quien")) and _plano(confirmado.get("ref")))
    return bool(_plano(puente.get("trasladar"))) and (declarado or confirmado)


def regla_vigente(ficha, trazas, nucleo):
    vigentes = {v["regla"]: v for v in nucleo["vigentes"]}
    defectos, trazados = [], set()
    presentes = codigos(ficha)
    for t in trazas.get("reglas", []):
        codigo, regla = t.get("codigo_ficha"), t.get("regla")
        trazados.add(codigo)
        if codigo not in presentes:
            defectos.append(defecto(1, "REGLA_NO_ESTA_EN_LA_FICHA", codigo, f"{regla} figura como usada, pero la ficha no la trae. ¿Se quitó por error?"))
        actual = vigentes.get(regla)
        if actual is None:
            defectos.append(defecto(1, "REGLA_NO_VIGENTE", codigo, f"{regla} no está vigente en este módulo. ¿Se retira de la ficha?"))
        elif t.get("version") != actual["version"]:
            defectos.append(defecto(1, "VERSION_DISTINTA", codigo, f"La ficha usa {regla} v{t.get('version')} y la vigente es v{actual['version']}. Hay que rehacer esa parte."))
        elif not t.get("hash") or t["hash"] != actual["hash"]:
            defectos.append(defecto(1, "HUELLA_DISTINTA", codigo, f"La huella de {regla} v{actual['version']} no coincide con la publicada. Hay que volver a leerla."))
    propias = {p.get("codigo_ficha"): p for p in trazas.get("propias", [])}
    # Con fuente leída pero sin regla publicada: no es un defecto de la ficha; la entrega lo lista aparte.
    con_fuente = {s.get("codigo_ficha") for s in trazas.get("sin_regla", []) if _plano(s.get("fuente")) and _plano(s.get("motivo"))}
    for codigo in sorted(presentes - trazados - con_fuente):
        decision = propias.get(codigo, {}).get("decision") or {}
        if not (_plano(decision.get("ref")) and _plano(decision.get("texto"))):
            defectos.append(defecto(1, "REGLA_SIN_ORIGEN", codigo, f"{codigo} no corresponde a ninguna regla publicada ni a una decisión. ¿Quién la definió?"))
    frenadas = completar.en_espera(trazas)
    for v in nucleo["vigentes"]:
        # Un choque anotado como pendiente frena solo esa regla; sin anotar, frena la ficha.
        if v.get("conflicto") and v["regla"] not in frenadas:
            defectos.append(defecto(1, "REGLAS_QUE_CHOCAN", v["regla"], f"El Núcleo marca un choque en {v['regla']}: {v['conflicto']}. ¿Cuál vale?"))
    return defectos


def reglas_completas(ficha, trazas, nucleo):
    presentes = codigos(ficha)
    usadas = {t.get("regla") for t in trazas.get("reglas", []) if t.get("codigo_ficha") in presentes}
    fuera = {f.get("regla"): _plano(f.get("motivo")) for f in trazas.get("fuera", [])}
    defectos, frenadas = [], completar.en_espera(trazas)
    pendientes = {p.get("codigo") for p in trazas.get("sin_definir", [])}
    for v in nucleo["vigentes"]:
        if v["regla"] not in usadas and v["regla"] not in frenadas and not fuera.get(v["regla"]):
            defectos.append(defecto(2, "REGLA_FALTANTE", v["regla"], f"Falta {v['regla']} ({v.get('titulo', '')}). ¿Va en esta pantalla o por qué no?"))
    for t in trazas.get("reglas", []):
        if _plano(t.get("falta")) and t.get("regla") not in frenadas and t.get("pendiente") not in pendientes and not es_puente(ficha, t):
            defectos.append(defecto(2, "REGLA_A_MEDIAS", t.get("codigo_ficha"), f"{t.get('regla')} está a medias. {_plano(t['falta'])}"))
    return defectos


def valor_con_respaldo(ficha, trazas, nucleo):
    vigentes = {v["regla"]: v for v in nucleo["vigentes"]}
    citas = {c.get("ruta"): c for c in trazas.get("valores", [])}
    defectos, encontrados = [], valores(ficha)
    comparados = valores(ficha, comparar=True)
    puentes = {t.get("codigo_ficha") for t in trazas.get("reglas", []) if t.get("falta") and es_puente(ficha, t)}
    conflictos = {ruta for ruta, vistos in comparados.items() if len(vistos) > 1}
    for ruta in sorted(conflictos):
        partes = ruta.split("/", 2)
        if partes[0] == "reglas" and partes[1] in puentes:
            continue
        vistos = comparados[ruta]
        defectos.append(defecto(3, "VALOR_CONTRADICTORIO", ruta, f"La ficha dice {' y '.join(map(repr, vistos))} para lo mismo. ¿Cuál vale?"))
    for ruta, vistos in sorted(encontrados.items()):
        if ruta in conflictos:
            continue
        valor, cita = vistos[0], citas.get(ruta)
        if cita is None:
            defectos.append(defecto(3, "VALOR_SIN_RESPALDO", ruta, f"La ficha usa {valor} y no cita de dónde sale. ¿Qué valor corresponde?"))
            continue
        frase = _plano(cita.get("cita"))
        if cita.get("regla"):
            origen = vigentes.get(cita["regla"], {})
            nombre, fuente = cita["regla"], _plano(origen.get("descripcion"))
            if origen and not fuente:
                defectos.append(defecto(3, "FALTA_TEXTO_DE_LA_REGLA", ruta, f"No se leyó el texto de {nombre}. Repetir la consulta del paso 5 con esa regla."))
                continue
        else:
            decision = cita.get("decision") or {}
            nombre, fuente = _plano(decision.get("ref")), _plano(decision.get("texto"))
        if not nombre or not frase or frase not in fuente:
            defectos.append(defecto(3, "CITA_NO_ENCONTRADA", ruta, f"La cita de {valor} no está en {nombre or 'ninguna fuente'}. ¿De dónde sale?"))
        elif not dice_el_valor(frase, ruta.split("/")[-1], valor):
            defectos.append(defecto(3, "CITA_SIN_ESE_VALOR", ruta, f"{nombre} no dice {valor}. ¿Qué valor corresponde?"))
    for ruta in sorted(set(citas) - set(encontrados), key=str):
        defectos.append(defecto(3, "CITA_DE_UN_VALOR_AUSENTE", ruta, "Se citó un valor que la ficha no trae. ¿Se quitó por error?"))
    return defectos


def contenido_minimo(ficha):
    contrato = ficha["screen_contract.json"].get("contract", {})
    contexto, errores, salida = contrato.get("context", {}), contrato.get("errors", []), []
    for campo in contrato.get("fields", []):
        codigo = campo.get("field_code")
        if not campo.get("validations"):
            salida.append(f"CAMPO_SIN_VALIDACION:{codigo}")
        if not _plano(campo.get("label")):
            salida.append(f"CAMPO_SIN_TEXTO:{codigo}")
        salida += [f"VALIDACION_SIN_MENSAJE:{v.get('code')}" for v in campo.get("validations") or [] if not _plano(v.get("message"))]
    salida += [f"ELEMENTO_SIN_TEXTO:{e.get('code')}" for e in contexto.get("elements", [])
               if e.get("role") not in MINIMO["roles_sin_texto"] and not _plano(e.get("label_visible"))]
    salida += [f"ERROR_SIN_MENSAJE:{e.get('error_code')}" for e in errores if not _plano(e.get("message"))]
    aviso = _plano((contexto.get("error_presentation") or {}).get("client_network_error"))
    if servicios(ficha) and not any(e.get("severity") == "NETWORK" or (e.get("error_code") and e["error_code"] in aviso) for e in errores):
        salida.append("SIN_AVISO_DE_RED")
    return salida


def _destinos(nodo):
    """Cada (dueño, destino) de una interacción o de un enlace con ruta, esté donde esté en la pantalla."""
    if isinstance(nodo, dict):
        for clave in ("target", "route"):
            if isinstance(nodo.get(clave), str) and re.match(r"/|https?:", nodo[clave]):
                yield nodo[clave]
        nodo = nodo.values()
    if not isinstance(nodo, (str, int, float, type(None))):
        for valor in nodo:
            yield from _destinos(valor)


def enlaces(ficha, paginas):
    """`paginas` son las rutas que existen. El detalle tras ? o # no cambia la página."""
    contrato = ficha["screen_contract.json"].get("contract", {})
    contexto, salida = contrato.get("context", {}), []
    conocidas = set(paginas) | {contexto.get("route")}
    for destino in _destinos({"contexto": contexto, "errores": contrato.get("errors", [])}):
        ruta = re.split(r"[?#]", destino)[0]
        if ruta not in conocidas and f"ENLACE_SIN_PAGINA:{ruta}" not in salida:
            salida.append(f"ENLACE_SIN_PAGINA:{ruta}")
    for e in contexto.get("elements", []):
        accion = e.get("interaction") or {}
        if (e.get("role") in MINIMO["roles_de_enlace"] or accion.get("kind") == "LINK") and not accion.get("target"):
            salida.append(f"ENLACE_SIN_PAGINA:{e.get('code')}")
    return salida


def servicios(ficha):
    return [f for f in ficha["direct_rules.json"].get("valor_config", []) if (f.get("valor_config") or {}).get("method")]


def _cubre(anotados, codigo):
    """Un código anotado puede cubrir a varios que empiezan igual."""
    return any(codigo == a or codigo.startswith(a + ":") for a in anotados)


def no_aplica(trazas):
    return {n.get("codigo") for n in trazas.get("no_aplica", []) if _plano(n.get("codigo")) and _plano(n.get("motivo"))}


def buscar_vacios(ficha, filas, paginas=()):
    """Lo que falta definir: avisos del validador externo y lo que él no mira. Un rol que él no conoce no es un vacío."""
    contexto = ficha["screen_contract.json"].get("contract", {}).get("context", {})
    propios = [codigo for codigo, falta in (("PANTALLA_SIN_RUTA", not contexto.get("route")), ("PANTALLA_SIN_SERVICIO", not servicios(ficha))) if falta]
    return (propios + [f["codigo"] for f in filas if f["severidad"] == "AVISA" and not f["codigo"].endswith(SIN_REVISAR)]
            + contenido_minimo(ficha) + enlaces(ficha, paginas))


def quitar_no_aplica(encontrados, trazas):
    """Solo los controles 5 y 6 admiten «no aplica»: lo que avisa el control 4 siempre falta."""
    exentos = no_aplica(trazas)
    return [c for c in encontrados if FAMILIAS.get(c.split(":")[0]) not in (5, 6) or not _cubre(exentos, c)]


def vacios_declarados(encontrados, trazas):
    declarados = {v.get("codigo") for v in trazas.get("sin_definir", [])
                  if all(_plano(v.get(k)) for k in ("codigo", "motivo", "define"))}
    defectos = [defecto(FAMILIAS.get(c.split(":")[0], 4), "VACIO_SIN_DECLARAR", c, f"La ficha deja sin definir {c}. ¿Se completa o quién lo define?")
                for c in quitar_no_aplica(encontrados, trazas) if not _cubre(declarados, c)]
    for d in sorted(declarados | no_aplica(trazas)):
        familia = d.split(":")[0]
        # Solo se puede dar por resuelto lo que un programa sabe buscar.
        if familia in FAMILIAS and not any(_cubre({d}, c) for c in encontrados):
            defectos.append(defecto(FAMILIAS[familia], "VACIO_YA_RESUELTO", d, f"{d} figura en la lista, pero la ficha ya lo trae. ¿Se quita de la lista?"))
    return defectos


def _falta_en(dimension, r, pendientes):
    """Qué le falta a la respuesta de una dimensión, o None."""
    respuesta = r.get("respuesta")
    if respuesta == "NO_APLICA":
        if dimension.get("siempre"):
            return "aplica siempre"
        return None if _plano(r.get("motivo")) else "falta el motivo de por qué no aplica"
    if respuesta not in ("DEFINIDA", "FALTA"):
        return "nadie dijo si aplica"
    casos = dimension.get("casos")
    if casos and r.get("caso") not in casos:
        return f"falta decir qué caso es: {', '.join(casos)}"
    if respuesta == "DEFINIDA":
        return None if _plano(r.get("fuente")) else "falta la fuente"
    citados = r.get("pendientes") or []
    return None if citados and set(citados) <= pendientes else "falta qué pendiente de sin_definir la completa"


def dimensiones(trazas):
    pendientes = {p.get("codigo") for p in trazas.get("sin_definir", [])}
    filas, defectos = trazas.get("dimensiones", []), []
    for d in DIMENSIONES:
        propias = [r for r in filas if r.get("codigo") == d["codigo"]]
        falta = "está respondida más de una vez" if len(propias) > 1 else _falta_en(d, propias[0] if propias else {}, pendientes)
        if falta:
            defectos.append(defecto(7, "DIMENSION_SIN_RESPUESTA", d["codigo"], f"{d['nombre']}: {falta}. {d['pregunta']}"))
    for codigo in sorted({str(r.get("codigo")) for r in filas} - {d["codigo"] for d in DIMENSIONES}):
        defectos.append(defecto(7, "DIMENSION_SIN_RESPUESTA", codigo, f"{codigo} no está en la lista de dimensiones. ¿Cuál se quiso responder?"))
    return defectos


def vinculacion_funcional(trazas, nucleo):
    """Control opcional por contrato de admisión de diseño, no por cada corrida.

    El snapshot se obtiene de fuentes autorizadas antes de llenar. Las referencias
    vecinas son contexto, nunca se insertan en vigentes ni en reglas de la ficha.
    El juez comprueba la interpretación y los resultados esperados, no código.
    """
    fuente, traza = nucleo.get("vinculacion_funcional"), trazas.get("vinculacion_funcional")
    if fuente is None and traza is None:
        return []
    if not isinstance(fuente, dict) or not isinstance(traza, dict):
        return [defecto(8, "VINCULACION_ENTRADA_INCOMPLETA", "vinculacion_funcional",
                        "Recuperar el snapshot funcional y sus trazas antes de calificar.")]
    fallos = []
    def check(ok, code, where, action):
        if not ok:
            fallos.append(defecto(8, code, where, action))
    def index(obj, key, where):
        rows = obj.get(where)
        if not isinstance(rows, list):
            check(False,"VINCULACION_COLECCION_INVALIDA",where,"Recuperar la colección completa.")
            return {}
        out = {}
        for row in rows:
            if not isinstance(row,dict) or not isinstance(row.get(key),str) or not row[key].strip():
                check(False,"VINCULACION_IDENTIDAD_INVALIDA",where,"Identificar cada elemento.")
                continue
            ident=row[key]
            check(ident not in out,"VINCULACION_DUPLICADA",ident,"Eliminar duplicidades sin perder trazabilidad.")
            out[ident]=row
        return out
    def hash_ok(v):
        return isinstance(v,str) and re.fullmatch(r"[0-9a-f]{64}",v) is not None
    for k in ("negocio","modulo"):
        check(fuente.get(k)==traza.get(k)==nucleo.get(k),"VINCULACION_AMBITO_DISTINTO",k,"Releer el mismo ámbito.")
    for k in ("source_ref","source_sha256"):
        check(bool(fuente.get(k)) and fuente[k]==traza.get(k) and (k!="source_sha256" or hash_ok(fuente[k])),
              "VINCULACION_FUENTE_DISTINTA",k,"Resolver la fuente funcional fijada y comparar su huella.")
    rules, mapped = index(fuente,"regla","reglas"),index(traza,"regla","reglas")
    edges, linked = index(fuente,"id","aristas"),index(traza,"id","aristas")
    scenarios = index(traza,"codigo","escenarios")
    pending = {p.get("codigo"):p for p in trazas.get("sin_definir",[]) if isinstance(p,dict) and p.get("codigo") and _plano(p.get("motivo")) and _plano(p.get("define"))}
    current = {r["regla"]:r for r in nucleo.get("vigentes",[])}
    def matching(live, row):
        return type(row.get("version")) is int and row["version"]==live.get("version") and hash_ok(live.get("hash")) and row.get("hash")==live["hash"]
    for code in sorted(set(current)-set(rules)):
        check(False,"VINCULACION_REGLA_EFECTIVA_OMITIDA",code,"Incluir la regla efectiva en el inventario funcional.")
    for code in sorted(set(rules)|set(mapped)):
        r,m=rules.get(code),mapped.get(code)
        if r is None or m is None:
            check(False,"VINCULACION_REGLA_SIN_DISPOSICION",code,"Completar la disposición o recuperar fuente válida.")
            continue
        check(matching(r,m),"VINCULACION_PIN_DISTINTO",code,"Releer versión y huella vigentes.")
        check(r.get("alcance") in ("EFECTIVA","REFERENCIA") and (r["alcance"]=="EFECTIVA")== (code in current),
              "VINCULACION_ALCANCE_DISTINTO",code,"Distinguir normativa del módulo y dependencias de contexto.")
        if code in current:
            check(matching(current[code],r),"VINCULACION_PIN_DISTINTO",code,"Reconciliar con el Núcleo efectivo.")
        state=m.get("disposicion")
        check(state in ("APLICA","DEPENDENCIA","FUERA","PENDIENTE") and bool(_plano(m.get("motivo"))),
              "VINCULACION_DISPOSICION_INVALIDA",code,"Justificar la disposición de la regla.")
        if r.get("alcance")=="REFERENCIA":
            check(state!="APLICA","VINCULACION_PROMOCION_IMPLICITA",code,"Conservar la referencia vecina como dependencia, no regla efectiva.")
        if state=="PENDIENTE":
            check(isinstance(m.get("pendiente"),str) and m.get("pendiente") in pending,"VINCULACION_PENDIENTE_SIN_RESPONSABLE",code,"Registrar el vacío con responsable en sin_definir.")
        if state in ("APLICA","DEPENDENCIA"):
            refs=r.get("pruebas")
            actual=m.get("pruebas")
            if not isinstance(refs,list) or not isinstance(actual,list):
                check(False,"VINCULACION_PRUEBAS_INVALIDAS",code,"Recuperar pruebas normativas y sus referencias.")
                continue
            def pins(rows):
                return {(x.get("n"),x.get("sha256")) for x in rows if isinstance(x,dict) and type(x.get("n")) is int and hash_ok(x.get("sha256"))}
            expected,got=pins(refs),pins(actual)
            check(bool(expected) and len(expected)==len(refs) and len(got)==len(actual) and expected==got,
                  "VINCULACION_PRUEBA_NO_CORRESPONDE",code,"Conservar casos exactos de la versión, sin afirmar ejecución.")
            ids=m.get("aristas",[])
            check(isinstance(ids,list) and bool(ids) and all(isinstance(a,str) and a in edges for a in ids),
                  "VINCULACION_REGLA_SIN_ARISTA",code,"Relacionar con una ruta funcional o declarar pendiente/fuera.")
    for ident in sorted(set(edges)|set(linked)):
        e,l=edges.get(ident),linked.get(ident)
        if e is None or l is None:
            check(False,"VINCULACION_ARISTA_SIN_TRAZA",ident,"Conservar cada transición de la fuente.")
            continue
        check(all(e.get(k)==l.get(k) and bool(_plano(e.get(k))) for k in ("from","to","route","condition")),
              "VINCULACION_ARISTA_DISTINTA",ident,"No modificar el recorrido fijado.")
        codes=l.get("reglas")
        if not isinstance(codes,list) or not all(isinstance(c,str) and c in mapped for c in codes):
            check(False,"VINCULACION_ARISTA_REGLA_INVALIDA",ident,"Vincular referencias inventariadas.")
            codes=[]
        check(all(ident in (mapped[c].get("aristas") if isinstance(mapped[c].get("aristas"),list) else []) for c in codes if mapped[c].get("disposicion") in ("APLICA","DEPENDENCIA")),
              "VINCULACION_ASIMETRICA",ident,"Conservar la relación en ambos sentidos.")
        for c,m in mapped.items():
            if m.get("disposicion") in ("APLICA","DEPENDENCIA") and ident in (m.get("aristas") if isinstance(m.get("aristas"),list) else []):
                check(c in codes,"VINCULACION_ASIMETRICA",ident,"Conservar la relación en ambos sentidos.")
        ids=l.get("escenarios")
        check(isinstance(ids,list) and bool(ids) and all(isinstance(x,str) and x in scenarios and scenarios[x].get("arista")==ident for x in ids),
              "VINCULACION_ARISTA_SIN_ESCENARIO",ident,"Definir un escenario observable por transición, no una ejecución.")
    for code,s in scenarios.items():
        a=s.get("arista")
        check(isinstance(a,str) and a in linked and code in (linked[a].get("escenarios") if isinstance(linked[a].get("escenarios"),list) else []),
              "VINCULACION_ESCENARIO_HUERFANO",code,"Vincular el escenario a la ruta.")
        check(bool(_plano(s.get("entrada"))) and bool(_plano(s.get("esperado"))) and s.get("estado")=="PLANIFICADA",
              "VINCULACION_ESCENARIO_INVALIDO",code,"Explicitar entrada y resultado esperado sin atribuir ejecución.")
    return fallos


def revisar(ficha, trazas, nucleo):
    return (regla_vigente(ficha, trazas, nucleo) + reglas_completas(ficha, trazas, nucleo) + valor_con_respaldo(ficha, trazas, nucleo)
            + dimensiones(trazas) + vinculacion_funcional(trazas, nucleo))
