"""Comprueba una entrega de dirección visual y arma el resultado para enviarlo. Devuelve todos los defectos juntos.

Comprueba que hubo alternativas, propuestas, estados y contraste. No juzga si una idea es buena.
Sin red, sin base de datos y sin llamadas a un modelo.
"""
import argparse
import hashlib
import json
import re
import sys
import unicodedata
from pathlib import Path

SKILL = "VISUAL_DIRECTION"
DIRECCION = ("nombre", "apuesta", "verdad", "primero", "recurso", "gana", "pierde")
ESTADOS = ("carga", "vacio", "error", "sin_conexion", "sin_permiso", "desborde")
MIN_DIRECCIONES = 3
PARECIDO = 0.5
VACIAS = set("para como pero esta este esto esos esas unos unas cada desde hasta sobre entre donde cuando tiene todo toda todos todas".split())
# Cambiar solo esto no es otra dirección.
DISTRIBUCION = set("menu naveg later super infer horiz verti colum filas margen ancho izqui derec arrib abajo cabec barra panel tarje mosai grilla cuadr lista color verde azul blanco fondo".split())
DISTRIBUCION = {w[:5] for w in DISTRIBUCION}


def texto(v, minimo=8):
    return isinstance(v, str) and len(v.strip()) >= minimo


def raices(v):
    plano = unicodedata.normalize("NFD", str(v).lower()).encode("ascii", "ignore").decode()
    return {p[:5] for p in re.findall(r"[a-z]+", plano) if len(p) >= 4 and p not in VACIAS}


def parecidas(a, b):
    a, b = raices(a), raices(b)
    return bool(a and b) and len(a & b) / len(a | b) >= PARECIDO


def luminancia(hexa):
    canales = [int(hexa[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in canales)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contraste(uno, otro):
    a, b = sorted((luminancia(uno), luminancia(otro)), reverse=True)
    return (a + 0.05) / (b + 0.05)


def minimo_contraste(c):
    if c.get("tipo") == "CONTROL":
        return 3.0
    px = c.get("px") or 0
    return 3.0 if px >= 24 or (px >= 18.66 and c.get("negrita") is True) else 4.5


def objeto(v):
    return v if isinstance(v, dict) else {}


def lista(v):
    return v if isinstance(v, list) else []


def revisar_direcciones(p, donde, falla):
    dirs = [objeto(d) for d in lista(p.get("direcciones"))]
    if len(dirs) < MIN_DIRECCIONES:
        falla("FALTAN_DIRECCIONES", donde, f"Hay {len(dirs)}; se necesitan {MIN_DIRECCIONES}")
    for n, d in enumerate(dirs):
        for campo in DIRECCION:
            if not texto(d.get(campo), 3 if campo == "nombre" else 8):
                falla("DIRECCION_INCOMPLETA", f"{donde}/direcciones[{n}].{campo}", "Escribirlo en concreto")
        if texto(d.get("apuesta")) and raices(d["apuesta"]) <= DISTRIBUCION:
            falla("SOLO_CAMBIA_LA_DISTRIBUCION", f"{donde}/{d.get('nombre')}", "La apuesta dice dónde van las cosas, no qué se pone por delante")
    for i, a in enumerate(dirs):
        for b in dirs[i + 1:]:
            for campo in ("apuesta", "recurso"):
                if parecidas(a.get(campo), b.get(campo)):
                    falla("DIRECCIONES_PARECIDAS", f"{donde}/{a.get('nombre')} y {b.get('nombre')}", f"Mismo {campo}: abrir otra")
    nombres = [d.get("nombre") for d in dirs]
    if len({str(n) for n in nombres}) != len(nombres):
        falla("NOMBRE_REPETIDO", donde, "Un nombre por dirección")
    if p.get("elegida") not in nombres or not texto(p.get("motivo")):
        falla("ELECCION_SIN_MOTIVO", donde, "Nombrar la elegida y por qué")
    descartadas = objeto(p.get("descartadas"))
    for n in nombres:
        if n != p.get("elegida") and not texto(descartadas.get(n)):
            falla("DESCARTE_SIN_MOTIVO", f"{donde}/{n}", "Decir qué le faltó")


def revisar_propuestas(p, donde, falla, hallazgos):
    props = [objeto(x) for x in lista(p.get("propuestas"))]
    if not props and not texto(p.get("sin_propuesta"), 30):
        falla("SIN_IDEA_PROPIA", donde, "Proponer al menos una o decir en sin_propuesta qué se revisó")
    for n, x in enumerate(props):
        aqui = f"{donde}/propuestas[{n}]"
        if not texto(x.get("idea")) or not texto(x.get("problema")):
            falla("PROPUESTA_INCOMPLETA", aqui, "Faltan la idea o el problema que resuelve")
        if x.get("base") not in ("EVIDENCIA", "SUPOSICION"):
            falla("PROPUESTA_SIN_BASE", aqui, "EVIDENCIA o SUPOSICION")
        elif not texto(x.get("fuente" if x["base"] == "EVIDENCIA" else "prueba")):
            falla("PROPUESTA_SIN_SUSTENTO", aqui, "EVIDENCIA lleva fuente; SUPOSICION lleva prueba")
        if x.get("alcance") not in ("DENTRO", "REQUIERE_OK"):
            falla("PROPUESTA_SIN_ALCANCE", aqui, "DENTRO o REQUIERE_OK")
        elif x["alcance"] == "REQUIERE_OK":
            if not texto(x.get("decide"), 2):
                falla("PROPUESTA_SIN_QUIEN_DECIDE", aqui, "Decir quién decide")
            hallazgos.append({"kind": "PROPUESTA_POR_DECIDIR", "where": donde, "idea": x.get("idea"), "owner": x.get("decide")})


def revisar_acabado(p, donde, falla):
    estados = objeto(p.get("estados"))
    for e in ESTADOS:
        v = objeto(estados.get(e))
        if not texto(v.get("resuelve")) and not texto(v.get("no_aplica")):
            falla("ESTADO_SIN_RESOLVER", f"{donde}/{e}", "Decir cómo se resuelve o por qué no aplica")
    medidos = []
    if not lista(p.get("contrastes")):
        falla("CONTRASTE_SIN_MEDIR", donde, "Medir al menos la acción crítica")
    for n, c in enumerate(lista(p.get("contrastes"))):
        c, aqui = objeto(c), f"{donde}/contrastes[{n}]"
        if not all(re.fullmatch(r"#[0-9a-fA-F]{6}", str(c.get(k))) for k in ("texto", "fondo")) \
                or (c.get("tipo") != "CONTROL" and not isinstance(c.get("px"), (int, float))):
            falla("CONTRASTE_INCOMPLETO", aqui, "texto y fondo como #RRGGBB, y px si es texto")
            continue
        valor, minimo = contraste(c["texto"], c["fondo"]), minimo_contraste(c)
        medidos.append({"uso": c.get("uso"), "valor": round(valor, 2), "minimo": minimo})
        if valor < minimo:
            falla("CONTRASTE_BAJO", aqui, f"{c.get('uso')}: {valor:.2f} a 1; el mínimo es {minimo}")
    m = objeto(p.get("mirada"))
    if m.get("tipo") not in ("RENDERIZADA", "SOLO_ESPECIFICACION") or not all(texto(m.get(k)) for k in ("entendio", "mas_flojo", "corregido")):
        falla("SIN_MIRADA_EN_FRIO", donde, "tipo, entendio, mas_flojo y corregido")
    return medidos


def revisar(entrega):
    """Devuelve problemas, hallazgos y contrastes medidos. Nunca corta en el primer defecto."""
    problemas, hallazgos, medidos = [], [], {}

    def falla(code, where, detail):
        problemas.append({"code": code, "where": where, "detail": detail})

    e = objeto(entrega)
    if e.get("negocio") not in ("LF", "SALY"):
        falla("NEGOCIO_INVALIDO", "negocio", "LF o SALY")
    if e.get("superficie") not in ("WEB", "APP"):
        falla("SUPERFICIE_INVALIDA", "superficie", "WEB o APP")
    for k in ("pedido_id", "leido_en", "identidad_fuente"):
        if not texto(e.get(k), 3):
            falla("DATO_FALTANTE", k, "Completarlo con la fuente del pedido")
    for k in ("quien", "momento", "temor", "accion_critica"):
        if not texto(objeto(e.get("persona")).get(k)):
            falla("PERSONA_INCOMPLETA", f"persona.{k}", "Escribirlo en concreto")
    pantallas = [objeto(p) for p in lista(e.get("pantallas"))]
    if not pantallas:
        falla("SIN_PANTALLAS", "pantallas", "Al menos una")
    for n, p in enumerate(pantallas):
        donde = p.get("pantalla") if texto(p.get("pantalla"), 2) else f"pantallas[{n}]"
        revisar_direcciones(p, donde, falla)
        revisar_propuestas(p, donde, falla, hallazgos)
        medidos[donde] = revisar_acabado(p, donde, falla)
    for f in lista(e.get("faltantes")):
        hallazgos.append({"kind": "FALTANTE", "where": objeto(f).get("que"), "owner": objeto(f).get("decide")})
    return problemas, hallazgos, medidos


def huella_git(ruta):
    datos = Path(ruta).read_bytes()
    return hashlib.sha1(b"blob %d\0" % len(datos) + datos).hexdigest()


def resultado(entrega, ejecutor):
    problemas, hallazgos, medidos = revisar(entrega)
    e = objeto(entrega)
    estado = "RETURN_TO_WORKER" if problemas else "REVIEW_READY_WITH_FINDINGS" if hallazgos else "REVIEW_READY"
    comun = {"business": e.get("negocio"), "review_id": e.get("pedido_id"), "as_of": e.get("leido_en")}
    sello = hashlib.sha256(json.dumps(entrega, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    return {
        "request": {**comun, "effect": "READ_ONLY", "entrega_sha256": sello, "superficie": e.get("superficie")},
        "result": {**comun, "skill_code": SKILL, "no_write": True, "status": estado, "problems": problemas,
                   # Con defectos, los hallazgos esperan: primero se corrige.
                   "findings": [] if problemas else hallazgos,
                   "persona": e.get("persona"), "contrastes": medidos,
                   "pantallas": [{k: p.get(k) for k in ("pantalla", "direcciones", "elegida", "motivo", "descartadas", "propuestas", "sin_propuesta", "mirada")}
                                 for p in map(objeto, lista(e.get("pantallas")))]},
        "runtime": {"blob_sha": huella_git(__file__), "executor_mode": ejecutor},
    }


def main():
    a = argparse.ArgumentParser()
    a.add_argument("entrega")
    a.add_argument("--ejecutor", required=True, choices=("CLAUDE_NATIVE", "GPT_NATIVE"))
    a.add_argument("--salida")
    o = a.parse_args()
    r = resultado(json.loads(Path(o.entrega).read_text(encoding="utf-8")), o.ejecutor)
    if o.salida:
        Path(o.salida).write_text(json.dumps(r, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(json.dumps({"status": r["result"]["status"], "problems": r["result"]["problems"], "findings": r["result"]["findings"]}, ensure_ascii=False, indent=1))
    return r["result"]["status"] == "RETURN_TO_WORKER"


if __name__ == "__main__":
    sys.exit(main())
