"""Paso 5. Corre el validador externo y los siete controles, comprueba las respuestas del juez y arma la entrega.

python3 -B runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador REPO
                               [--completar] [--juez juez.json] [--salida entrega.json]

Con --completar escribe antes en la ficha los agregados de completar.py. Quien la recibe no lo usa: así solo revisa.
Termina en 0 si la ficha está lista, en 1 si hay correcciones o preguntas, en 2 si la entrada está mal,
en 3 si está lista solo para pruebas porque usa puentes, en 4 si quedan partes sin definir y en 5 si falta el juez.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import completar
import controles
import validador_externo

PREGUNTAS_DEL_JUEZ = (1, 2, 3, 4, 5)
SALIDAS = {"FICHA_LISTA": 0, "CON_CORRECCIONES": 1, "CON_PREGUNTAS": 1, "ENTRADA_INVALIDA": 2, "LISTA_PARA_PRUEBAS": 3, "CON_VACIOS": 4, "FALTA_REVISION": 5}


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
    if "ficha_modulo" not in nucleo:
        problemas.append("No llegó la ficha del módulo. Repetir la consulta del paso 5")
    for nombre, ref in list((nucleo.get("aportados") or {}).items()) + ([("ficha_anterior", nucleo["ficha_anterior"])] if "ficha_anterior" in nucleo else []):
        if not isinstance(ref, dict) or not ref.get("ref") or not re.fullmatch(r"[0-9a-f]{64}", str(ref.get("hash", ""))):
            problemas.append(f"{nombre}: aportar referencia y huella SHA-256")
    vigentes = {v.get("regla") for v in nucleo.get("vigentes") or []}
    for regla, por in completar.en_espera(trazas).items():
        if regla not in vigentes:
            problemas.append(f"{por[0]} frena a {regla}, que no está vigente en este módulo")
    for p in trazas.get("paginas", []):
        if not all(p.get(k) for k in ("ruta", "fuente")):
            problemas.append(f"A una página le falta la ruta o su fuente: {p.get('ruta', '')}")
    for p in trazas.get("preguntas", []):
        if not all(p.get(k) for k in ("pregunta", "recomendacion", "buscado_en")):
            problemas.append(f"A una pregunta le falta la recomendación o dónde se buscó: {p.get('pregunta', '')}")
    return problemas


def paginas(trazas, repo):
    """Rutas que existen: las de las fichas del repositorio de quien programa y las anotadas con su fuente."""
    rutas = {p["ruta"] for p in trazas.get("paginas", [])}
    for archivo in Path(repo).glob("analysis/fixtures/*/screen_contract.json"):
        rutas.add(json.loads(archivo.read_text("utf-8")).get("contract", {}).get("context", {}).get("route"))
    return rutas - {None}


def huella(ficha, trazas, nucleo):
    """Identifica lo que el juez leyó. No incluye la hora de lectura: releer sin cambios no obliga a responder otra vez."""
    reglas = sorted((v["regla"], v["version"], v["hash"], v.get("conflicto") or "") for v in nucleo["vigentes"])
    datos = [ficha, trazas, reglas, nucleo["ficha_modulo"]]
    for clave in ("valores", "aportados", "ficha_anterior"):
        if clave in nucleo:
            datos.append({clave: nucleo[clave]})
    return hashlib.sha256(json.dumps(datos, ensure_ascii=False, sort_keys=True).encode()).hexdigest()


def inventario(nucleo):
    return [{k: v[k] for k in ("clave", "hash", "reglas")} for v in nucleo.get("valores", [])]


# Metadatos de las lecturas de Núcleo, nunca disposición normativa.
CAMPOS_ORIGEN = ("familia", "relaciones", "procedencia", "fuentes", "nodo_origen", "modo")


def _identidad_campo(fila, campo):
    """La colección exterior de aristas o fuentes no depende del orden de lectura."""
    if campo not in fila:
        return None
    valor = fila[campo]
    if campo in ("relaciones", "fuentes", "procedencia") and isinstance(valor, list):
        return tuple(sorted(json.dumps(v, sort_keys=True, allow_nan=False) for v in valor))
    return json.dumps(valor, sort_keys=True, allow_nan=False)


def incremental(nucleo, anterior, *, ampliado=None):
    """Compara inventarios del mismo ámbito, sin inferir autoridad ni ejecución.

    El formato anterior puede omitir los metadatos. Con ampliado=True se activa
    la detección de altas aun con solo versión/hash. Una lectura enriquecida
    declara campos por regla. Si falta un lado se solicita revisión de la base.
    """
    if any(not nucleo.get(k) or anterior.get(k) != nucleo.get(k) for k in ("negocio", "modulo")):
        raise ValueError("La ficha anterior pertenece a otro negocio o módulo")
    if ampliado is None:
        # El productor histórico ya incluye nodo_origen y modo solo en vigentes.
        ampliado = (any(set(CAMPOS_ORIGEN).intersection(v) for v in anterior["versiones"])
                    or any(set(CAMPOS_ORIGEN[:4]).intersection(v) for v in nucleo["vigentes"]))
    campos = ("version", "hash") + (CAMPOS_ORIGEN if ampliado else ())
    for filas in (anterior["versiones"], nucleo["vigentes"]):
        for v in filas:
            for campo in ("regla", "version", "hash"):
                if not v.get(campo):
                    raise ValueError(f"Falta {campo} en el inventario")
    previas = {}
    for v in anterior["versiones"]:
        codigo = v["regla"]
        if codigo in previas and any(_identidad_campo(previas[codigo], c) != _identidad_campo(v, c)
                                     for c in campos):
            raise ValueError("La ficha anterior trae versiones contradictorias")
        previas[codigo] = v
    actuales = {v["regla"]: v for v in nucleo["vigentes"]}
    if len(actuales) != len(nucleo["vigentes"]):
        raise ValueError("Una regla vigente llegó repetida")
    cambios = {}
    sin_base = set()
    for k in sorted(previas.keys() | actuales.keys()):
        antes, ahora = previas.get(k), actuales.get(k)
        if antes is None or ahora is None:
            cambios[k] = ["alta" if antes is None else "baja"]
            continue
        for campo in campos:
            if _identidad_campo(antes, campo) == _identidad_campo(ahora, campo):
                continue
            if campo not in antes or campo not in ahora:
                sin_base.add(k)
                cambios.setdefault(k, []).append("sin_comparar:" + campo)
            else:
                cambios.setdefault(k, []).append(campo)
    rehacer = {k for k, causas in cambios.items() if k in previas
               and any(not c.startswith("sin_comparar:") for c in causas)}
    compara_valores = "valores_nucleo" in anterior
    if compara_valores:
        viejos = {v["clave"]: v for v in anterior["valores_nucleo"]}
        nuevos = {v["clave"]: v for v in inventario(nucleo)}
        for k in sorted(set(viejos) | set(nuevos)):
            a, b = viejos.get(k, {}), nuevos.get(k, {})
            if a.get("hash") != b.get("hash"):
                afectadas = set(a.get("reglas", []) + b.get("reglas", [])) & previas.keys()
                rehacer.update(afectadas)
                for regla in afectadas:
                    cambios.setdefault(regla, []).append("valor:" + k)
    revisar = sin_base - rehacer
    sufijos = {}
    for codigo in set(actuales) | set(previas):
        sufijos.setdefault(codigo.rsplit("-", 1)[-1], set()).add(codigo)
    for k in rehacer & actuales.keys():
        v = actuales[k]
        texto = " ".join(str(v.get(c) or "") for c in ("titulo", "descripcion", "efecto"))
        for citado in previas.keys() - rehacer:
            alias = citado.rsplit("-", 1)[-1]
            nombres = [citado] + ([alias] if len(sufijos[alias]) == 1 and re.fullmatch(r"[A-Z]+[0-9]+", alias) else [])
            if any(re.search(r"(?<![\w-])" + re.escape(n) + r"(?![\w-])", texto) for n in nombres):
                revisar.add(citado)
    salida = {"rehacer": sorted(rehacer), "revisar": sorted(revisar),
              "igual": sorted(previas.keys() - rehacer - revisar),
              "no_citada": sorted(actuales.keys() - previas.keys())}
    salida["valores"] = "COMPARADOS" if compara_valores else "SIN_COMPARAR"
    if ampliado:
        salida["cambios_por_regla"] = dict(sorted(cambios.items()))
    salida["estado"] = "ACTUALIZAR" if rehacer or revisar or (ampliado and salida["no_citada"]) else "AL_DIA"
    return salida


def revision(juez, esperada):
    """(respuestas válidas, motivo por el que falta revisar)"""
    if not juez:
        return [], "Faltan las cinco respuestas del juez"
    if juez.get("huella") != esperada:
        return [], "Las respuestas son de otra versión de la ficha o de sus reglas"
    respuestas = [r for r in juez.get("respuestas", []) if r.get("resultado") in ("CUMPLE", "NO_CUMPLE") and str(r.get("evidencia") or "").strip()]
    numeros = [r.get("pregunta") for r in respuestas]
    if sorted(numeros, key=str) != list(PREGUNTAS_DEL_JUEZ):
        faltan = [n for n in PREGUNTAS_DEL_JUEZ if numeros.count(n) != 1]
        return respuestas, f"Sin una respuesta con evidencia: preguntas {faltan or 'repetidas o desconocidas'}"
    return respuestas, None


def armar(carpeta, trazas, nucleo, repo, juez=None, completa=False, anterior=None):
    problemas = entrada_invalida(controles.leer_ficha(carpeta), trazas, nucleo)
    if problemas:
        return {"estado": "ENTRADA_INVALIDA", "problemas": problemas}
    delta = None
    if anterior is not None:
        try:
            delta = incremental(nucleo, anterior)
        except (KeyError, TypeError, ValueError) as exc:
            return {"estado": "ENTRADA_INVALIDA", "problemas": [str(exc)]}
    if completa:
        completar.escribir(carpeta, trazas, nucleo)
    ficha = controles.leer_ficha(carpeta)
    filas, motivo = validador_externo.ejecutar(repo, carpeta)
    vacios = controles.buscar_vacios(ficha, filas, paginas(trazas, repo)) if motivo is None else []
    defectos = controles.revisar(ficha, trazas, nucleo) + (controles.vacios_declarados(vacios, trazas) if motivo is None else [])
    defectos += [controles.defecto(1, "AGREGADOS_ATRASADOS", n, f"{n} no trae las versiones, cambios o pendientes de esta lectura. Repetir con --completar.")
                 for n in completar.desactualizados(carpeta, trazas, nucleo)]
    bloquean = [f["codigo"] for f in filas if f["severidad"] == "BLOQUEA"]
    marca = huella(ficha, trazas, nucleo)
    respuestas, sin_revision = revision(juez, marca)
    correcciones = [d["pregunta"] for d in defectos] + [f"Falta definir en la ficha: {c}" for c in bloquean]
    correcciones += [f"Juez, pregunta {r['pregunta']}: {r['evidencia']}" for r in respuestas if r["resultado"] == "NO_CUMPLE"]
    if motivo:
        correcciones.append(f"No se pudo usar el validador externo: {motivo}.")
    preguntas, sin_definir = trazas.get("preguntas", []), trazas.get("sin_definir", [])
    puentes = [{k: t.get(k) for k in ("codigo_ficha", "regla", "falta", "puente")}
               for t in trazas.get("reglas", []) if t.get("falta") and controles.es_puente(ficha, t)]
    estado = next((e for e, hay in (("CON_CORRECCIONES", correcciones), ("FALTA_REVISION", sin_revision), ("CON_PREGUNTAS", preguntas),
                                    ("CON_VACIOS", sin_definir), ("LISTA_PARA_PRUEBAS", puentes)) if hay), "FICHA_LISTA")
    return {
        "estado": estado,
        "negocio": nucleo["negocio"], "modulo": nucleo["modulo"], "leido_en": nucleo.get("leido_en"),
        "ficha_sha256": {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(Path(carpeta).glob("*.json"))},
        "correcciones": correcciones,
        "preguntas": preguntas,
        "puentes": puentes,
        "sin_definir": sin_definir,
        "no_aplica": trazas.get("no_aplica", []),
        "dimensiones": trazas.get("dimensiones", []),
        "juez": {"huella": marca, "falta": sin_revision, "respuestas": respuestas, "independiente": False},
        "validador_externo": {"version": validador_externo.version_fijada(), "ejecutado": motivo is None, "bloquean": bloquean,
                              "vacios": vacios,
                              "sin_revisar": [f["codigo"] for f in filas if f["codigo"].endswith(controles.SIN_REVISAR)],
                              "aplazadas": [f["codigo"] for f in filas if f["severidad"] == "APLAZADA"]},
        "controles": defectos,
        "versiones": [{**{k: t.get(k) for k in ("codigo_ficha", "regla", "version", "hash")}, "lugar": nucleo["modulo"]} for t in trazas.get("reglas", [])],
        "decisiones": trazas.get("propias", []) + [v for v in trazas.get("valores", []) if v.get("decision")],
        "sin_regla": trazas.get("sin_regla", []),
        "fuera": trazas.get("fuera", []),
        "cambios": completar.cambios(trazas, nucleo),
        "valores_nucleo": inventario(nucleo),
        **({"incremental": delta} if delta is not None else {}),
    }


def main(argv=None):
    p = argparse.ArgumentParser()
    for nombre in ("ficha", "trazas", "nucleo"):
        p.add_argument("--" + nombre, required=True, type=Path)
    p.add_argument("--validador", type=Path)
    p.add_argument("--anterior", type=Path)
    p.add_argument("--juez", type=Path)
    p.add_argument("--completar", action="store_true")
    p.add_argument("--salida", type=Path)
    a = p.parse_args(argv)
    leer = lambda ruta: json.loads(ruta.read_text("utf-8"))
    nucleo = leer(a.nucleo)
    ref = nucleo.get("ficha_anterior")
    if a.anterior and ref and ref.get("hash") != hashlib.sha256(a.anterior.read_bytes()).hexdigest():
        entrega = {"estado": "ENTRADA_INVALIDA", "problemas": ["La huella de la ficha anterior no coincide; recuperar la entrega fijada"]}
    else:
        entrega = armar(a.ficha, leer(a.trazas), nucleo, a.validador, leer(a.juez) if a.juez else None, a.completar, leer(a.anterior) if a.anterior else None)
    texto = json.dumps(entrega, ensure_ascii=False, indent=1)
    if a.salida:
        a.salida.write_text(texto + "\n", "utf-8")
        print(entrega["estado"], *(f"{k}={len(entrega[k])}" for k in ("problemas", "correcciones", "preguntas", "sin_definir", "puentes") if k in entrega))
        if "incremental" in entrega:
            print("Ficha anterior:", entrega["incremental"]["estado"])
        if entrega["estado"] == "FALTA_REVISION":
            print("huella", entrega["juez"]["huella"], "-", entrega["juez"]["falta"])
    else:
        print(texto)
    return SALIDAS[entrega["estado"]]


if __name__ == "__main__":
    raise SystemExit(main())
