"""Agrega a la ficha lo que se puede copiar sin interpretar: módulo, versión y nivel de cada regla, cambios y pendientes.

El módulo va en contract.metadata y las versiones en cada regla: ahí el análisis de quien programa los acepta.
Los cambios y pendientes van en un archivo aparte, porque una sección nueva en `contract` rompe ese análisis.
"""
import hashlib
import json
from pathlib import Path

APARTE = "cambios_y_pendientes.json"


def _nivel(vigente):
    if vigente.get("modo") == "FIJA":
        return "FIJA"
    return "HEREDADA" if vigente.get("distancia") else "PROPIA"


def modulo(nucleo):
    m = nucleo.get("ficha_modulo") or {}
    return {"codigo": nucleo["modulo"], "version": m.get("version"), "hace": m.get("hace", []), "no_hace": m.get("no_hace", []),
            "vecinos": m.get("vecinos", [])}


def versiones(trazas, nucleo):
    """{código de la ficha: [regla, versión y nivel]}. La versión es la que se usó al llenar; el control 1 dice si sigue vigente."""
    vigentes, salida = {v["regla"]: v for v in nucleo["vigentes"]}, {}
    for t in trazas.get("reglas", []):
        v = vigentes.get(t.get("regla"), {})
        salida.setdefault(t.get("codigo_ficha"), []).append(
            {"regla": t.get("regla"), "version": t.get("version"), "nivel": _nivel(v), "de": v.get("nodo_origen"), "exigible_desde": v.get("exigible_desde")})
    return salida


def en_espera(trazas):
    """{regla: códigos de los pendientes que la frenan}"""
    salida = {}
    for p in trazas.get("sin_definir", []):
        for regla in p.get("frena", []):
            salida.setdefault(regla, []).append(p.get("codigo"))
    return salida


def cambios(trazas, nucleo):
    """Cada regla de la pantalla queda en un solo grupo. Se programa solo `cambia`."""
    grupos = {k: [] for k in ("cambia", "sigue_igual", "sin_comprobar", "por_retirar", "en_espera")}
    fuera = {f.get("regla") for f in trazas.get("fuera", [])}
    detalle = {c.get("regla"): c.get("campos") for c in trazas.get("cambios", [])}
    registro = {p["regla"]: p for p in nucleo["pendientes"]}
    frenadas = en_espera(trazas)
    for p in nucleo["pendientes"]:
        if p.get("situacion") == "POR_RETIRAR":
            grupos["por_retirar"].append({"regla": p["regla"], "version_en_uso": p.get("version_en_uso")})
    for v in nucleo["vigentes"]:
        regla = v["regla"]
        if regla in fuera:
            continue
        p = registro.get(regla, {})
        situacion, campos = p.get("situacion", "SIN_COMPROBAR"), detalle.get(regla) or []
        fila = {"regla": regla, "version": v["version"]}
        if regla in frenadas:
            grupos["en_espera"].append({**fila, "por": frenadas[regla]})
        elif situacion == "AL_DIA":
            grupos["sigue_igual"].append({**fila, "falta": None})
        elif p.get("en_pruebas") == "AL_DIA":
            # Terminada en pruebas con la versión vigente: no se vuelve a pedir, falta ponerla en uso.
            grupos["sigue_igual"].append({**fila, "falta": "PONER_EN_USO"})
        elif campos or situacion in ("DESACTUALIZADA", "NO_PROGRAMADA"):
            grupos["cambia"].append({**fila, "version_en_uso": p.get("version_en_uso"), "comprobada": situacion != "SIN_COMPROBAR",
                                     "detalle_leido": bool(campos), "campos": campos})
        else:
            grupos["sin_comprobar"].append(fila)
    return grupos


def aparte(trazas, nucleo):
    ficha = nucleo.get("ficha_modulo") or {}
    pendientes = [{k: p.get(k) for k in ("codigo", "motivo", "define")} | {"frena": p.get("frena", [])} for p in trazas.get("sin_definir", [])]
    if not ficha:
        pendientes.append({"codigo": "MODULO_SIN_FICHA", "motivo": "El módulo no tiene límites publicados", "define": "Producto", "frena": []})
    return {"negocio": nucleo["negocio"], "modulo": nucleo["modulo"], **cambios(trazas, nucleo), "fuera": trazas.get("fuera", []),
            "pendientes": pendientes, "preguntas": trazas.get("preguntas", []), "vacios_del_modulo": ficha.get("vacios", []),
            "dimensiones": trazas.get("dimensiones", [])}


def _leer(ruta):
    return json.loads(ruta.read_text("utf-8")) if ruta.is_file() else {}


def _aplicar(carpeta, trazas, nucleo):
    """{archivo: contenido con los agregados al día}"""
    carpeta, por_codigo = Path(carpeta), versiones(trazas, nucleo)
    pantalla, reglas = _leer(carpeta / "screen_contract.json"), _leer(carpeta / "direct_rules.json")
    pantalla.setdefault("contract", {}).setdefault("metadata", {})["modulo"] = modulo(nucleo)
    for fila in reglas.get("linked_rules", []):
        fila.pop("reglas_publicadas", None)
        if fila.get("code") in por_codigo:
            fila["reglas_publicadas"] = por_codigo[fila["code"]]
    return {"screen_contract.json": pantalla, "direct_rules.json": reglas, APARTE: aparte(trazas, nucleo)}


def desactualizados(carpeta, trazas, nucleo):
    return [n for n, datos in _aplicar(carpeta, trazas, nucleo).items() if _leer(Path(carpeta) / n) != datos]


def escribir(carpeta, trazas, nucleo):
    carpeta = Path(carpeta)
    cambiados = desactualizados(carpeta, trazas, nucleo)
    for nombre, datos in _aplicar(carpeta, trazas, nucleo).items():
        if nombre in cambiados:
            (carpeta / nombre).write_text(json.dumps(datos, ensure_ascii=False, indent=2) + "\n", "utf-8")
    # La lista de huellas se calcula al final, como en el procedimiento de Paulo: quien llena pudo cambiar cualquier archivo.
    pin = _leer(carpeta / "SOURCE_PIN.json")
    viejo = json.dumps(pin)
    for fila in pin.get("files", []):
        if (carpeta / fila["file"]).is_file():
            fila["sha256"] = hashlib.sha256((carpeta / fila["file"]).read_bytes()).hexdigest()
    if json.dumps(pin) != viejo:
        (carpeta / "SOURCE_PIN.json").write_text(json.dumps(pin, ensure_ascii=False, indent=2) + "\n", "utf-8")
    return cambiados
