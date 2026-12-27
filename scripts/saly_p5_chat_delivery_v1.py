"""Transport for the existing SALY P5 visual review. No model or semantic judge here."""
import hashlib
import io
import json
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

# Font files distributed under OFL, Inter Project Authors 4.001, git-66647c0bb.
# This records file provenance only. Family and allowed weights come from the identity.
ASSETS = {
    ("Inter", 400): "a414b48aa577ef2c62ebb135341ddeef33ee26a4f5dc9f787f93c1aab08ebb50",
    ("Inter", 700): "fbe825cbfc749317f57a1433d3905aa9d3f388732fd29b8e8a36f34845e3bc3e",
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def huella(path):
    return digest(Path(path).read_bytes())


def need(ok, message):
    if not ok:
        raise ValueError(message)


def font(family, layer, files):
    weight = layer["peso"]
    raw = Path(files[weight]).read_bytes()
    need(digest(raw) == ASSETS.get((family, weight)), "Fuente sin acreditar")
    face = ImageFont.truetype(io.BytesIO(raw), layer["px"])
    need(face.getname()[0] == family, "Familia incorrecta")
    return face, digest(raw)


def fuentes(guias, pedido, plano):
    """Only the source can declare an optional slot. Selecting it commits its content."""
    one, two, three = guias
    need(isinstance(pedido, str) and pedido.strip(), "Pedido vacío")
    slots = {m[1]: m for m in re.finditer(
        r"^- `(\w+)`: .*?Máximo (\d+) caracteres\. (Obligatorio|Opcional)\.$", one, re.M)}
    layers = plano["capas"]
    need(slots and layers and layers.keys() <= slots.keys(), "Roles desconocidos")
    sources = {"pedido": (pedido, True), "plano": (plano, True)}
    for key, match in slots.items():
        required = match[3] == "Obligatorio"
        if required or key in layers:
            need(key in layers and 0 < len(layers[key]["texto"].strip()) <= int(match[2]), key)
        sources["rol/" + key] = (match[0], required or key in layers)
    family, weights = re.findall(r"\*\*Tipografía:\*\* (.+?), pesos ([\d, ]+)\.", two)[0]
    for line in two.split("## Identidad\n", 1)[1].split("## Conocimiento", 1)[0].splitlines():
        if line.startswith("**") and ":** " in line:
            sources[line.split(":**")[0][2:]] = (line, True)
    by_line = {line: active for line, active in sources.values() if isinstance(line, str)}
    for name, doc in enumerate(guias, 1):
        for i, line in enumerate(doc.splitlines(), 1):
            if line.strip():
                sources[f"{name}/{i}"] = (line, by_line.get(line, True))
    routes = json.loads(next(line.split(": ", 1)[1] for line in one.splitlines()
                             if line.startswith("Reglas del brief: ")))
    sid, campaign = plano.get("situation_id"), plano.get("campaign")
    need(sid in routes["situations"] and campaign in routes["campaigns"], "Brief sin resolver")
    for key, rule in routes["campaigns"][campaign].items():
        if sid in rule["situations"]:
            sources["campaña/" + key] = (rule, True)
    rubric = re.findall(r"^- `(VIS-D[\d.]+)` ", three, re.M)
    need(rubric and len(set(rubric)) == len(rubric), "Rúbrica ausente o repetida")
    return sources, family, [int(w) for w in weights.split(",")], rubric


def relaciones_logo(boxes):
    """Geometry, not an aesthetic verdict. Every neighboring role is included."""
    x, y, w, h = boxes["logo"]
    out = {}
    for role, box in boxes.items():
        if role in ("logo", "scene") or box is None:
            continue
        a, b, c, e = box
        dx = max(a - x - w, x - a - c, 0)
        dy = max(b - y - h, y - b - e, 0)
        out[role] = {
            "distancia_px": round((dx*dx + dy*dy)**0.5),
            "solape_vertical_pct": round(100*max(0, min(y+h,b+e)-max(y,b))/min(h,e), 1),
            "solape_horizontal_pct": round(100*max(0,min(x+w,a+c)-max(x,a))/min(w,c), 1),
            "desnivel_px": round(y+h/2-b-e/2, 1),
            "altura_relativa_pct": round(100*h/e, 1),
            "desplazamiento_x_px": round(x+w/2-a-c/2, 1),
        }
    return out


def perfil_logo(boxes):
    """Distinguish meaningful relative arrangements, independent of canvas corner."""
    rel = relaciones_logo(boxes)
    def side(delta, overlap):
        return 0 if overlap >= 50 else (1 if delta >= 0 else -1)
    return tuple((k, side(v["desnivel_px"],v["solape_vertical_pct"]),
                  side(v["desplazamiento_x_px"],v["solape_horizontal_pct"]))
                 for k,v in sorted(rel.items()))


def estudio_logo(plano):
    actual = {k: v["caja"] for k,v in plano["capas"].items()}
    x,y,w = plano["logo"]
    actual["logo"] = [x,y,w,round(w*430/686)]
    if plano.get("foco") is not None:
        actual["focus"] = plano["foco"]
    study = plano["distribuciones"]
    options = study["opciones"]
    need(3 <= len(options) <= 6, "Faltan distribuciones")
    need(len({o["name"] for o in options}) == len(options), "Opciones repetidas")
    need(all(set(o["boxes"]) == set(actual) for o in options), "Roles incompletos en distribución")
    for o in options:
        for box in o["boxes"].values():
            need(isinstance(box,list) and len(box)==4 and all(type(v)==int for v in box)
                 and min(box[:2])>=0 and min(box[2:])>0
                 and box[0]+box[2]<=1080 and box[1]+box[3]<=1350, "Caja inválida en estudio")
    need(len({perfil_logo(o["boxes"]) for o in options}) >= 2, "Firma sin alternativa espacial")
    if "cta" in actual:
        need(any(relaciones_logo(o["boxes"])["cta"]["solape_vertical_pct"] < 50 for o in options),
             "Firma siempre agrupada con CTA")
    chosen = [o for o in options if o["name"] == study["elegida"]]
    need(len(chosen)==1 and chosen[0]["boxes"] == actual, "Distribución no coincide con plano")
    return {"elegida": study["elegida"], "actual": relaciones_logo(actual),
            "opciones": {o["name"]: relaciones_logo(o["boxes"]) for o in options}}


def congelar(guias, pedido, criterios, plano, archivos):
    src, family, weights, rubric = fuentes(guias, pedido, plano)
    estudio_logo(plano)
    keys, ids, resolved = set(), set(), []
    for c in criterios:
        need(not ({"obligatorio", "criticidad", "nivel"} & c.keys()), "Nivel manual")
        need(all(c.get(k) for k in ("id", "origen", "etapa", "requisito", "aplicabilidad",
                                   "esperado", "metodo", "evidencia", "correccion"))
             and "tolerancia" in c and c["id"] not in ids, "Criterio incompleto o repetido")
        need(c.get("vista") in VISTAS and c.get("modo") in ("literal", "juicio"),
             "Falta vista o modo de contraste")
        refs = c["origen"]
        need(isinstance(refs, list) and set(refs) <= src.keys(), "Origen desconocido")
        ids.add(c["id"])
        keys.update(refs)
        inherited = any(src[k][1] for k in refs)
        if not inherited:
            need(len(refs) == 1 and c["requisito"] == src[refs[0]][0],
                 "Una opción descartada no exime otro requisito")
        resolved.append(dict(c, obligatorio=inherited))
    for ref, (line, active) in src.items():
        if not active or not re.fullmatch(r"\d+/\d+", ref):
            continue
        rule = re.match(r"^\*\*Contraste obligatorio \[(\w+)/(\w+)\]\*\*", line)
        if rule:
            need(any(ref in c["origen"] and (c["vista"], c["modo"]) == rule.groups()
                     for c in resolved), "Falta contraste de fuente " + ref)
    for ref, (rule, active) in src.items():
        if active and ref.startswith("campaña/"):
            need(any(c["origen"] == [ref] and c["esperado"] == rule["expected"]
                     and c["vista"] == rule["vista"] and c["modo"] == rule["modo"]
                     for c in resolved), "Falta criterio de campaña " + ref)
    required = {k for k, (_, active) in src.items() if active and "/" not in k}
    required.update("rol/" + k for k in plano["capas"])
    need(required <= keys, "Falta cobertura: " + str(sorted(required - keys)))
    need(all(a["peso"] in weights for a in plano["capas"].values()), "Peso fuera de identidad")
    version = json.dumps(dict(pedido=pedido, plano=plano, criterios=resolved, familia=family,
                              fuentes={k: src[k] for k in keys}, rubrica=rubric,
                              reglas=dict(re.findall(r"^- `(VIS-D[\d.]+)` (.+)$", guias[2], re.M)),
                              guias=[digest(s.encode()) for s in guias]), sort_keys=True)
    pintar(Image.new("RGB", (1080, 1350)), json.loads(version), archivos)
    return version


def pintar(image, frozen, files):
    draw = ImageDraw.Draw(image)
    plan = frozen["plano"]
    x, y, w = plan["logo"]
    boxes = [(x, y, w, round(w * 430 / 686))]
    receipt = {}
    for role, layer in plan["capas"].items():
        face, sha = font(frozen["familia"], layer, files)
        x, y, w, h = layer["caja"]
        boxes.append((x, y, w, h))
        align = layer["borde"]
        need(align in ("left", "right", "center"), "Borde")
        lines = layer["lineas"]
        need(" ".join(lines) == layer["texto"] and all(lines), "Texto cambiado")
        if role == "cta":
            need(layer["tratamiento"] in ("FILLED", "OUTLINE"), "Botón")
            filled = layer["tratamiento"] == "FILLED"
            draw.rounded_rectangle((x, y, x+w-1, y+h-1), radius=16, outline=plan["accion"],
                                   fill=plan["accion"] if filled else None, width=3)
        gap = layer["espacio"]
        need(gap >= 0, "Interlínea")
        left, top, right, bottom = draw.multiline_textbbox((0, 0), "\n".join(lines), face,
                                                           spacing=gap, align=align)
        width, height = right-left, bottom-top
        need(0 < width <= w and 0 < height <= h, "Desborde " + role)
        dx = {"center": (w-width)//2, "left": 0, "right": w-width}[align]
        draw.multiline_text((x+dx-left, y+(h-height)//2-top), "\n".join(lines), layer["color"],
                            font=face, spacing=gap, align=align)
        receipt[role] = [list(face.getname()), layer["peso"], layer["px"], sha, layer["texto"]]
    for i, (x, y, w, h) in enumerate(boxes):
        need(w > 0 and h > 0 and min(x, y, image.width-x-w, image.height-y-h) >= 43, "Margen")
        for a, b, c, d in boxes[:i]:
            need(x+w <= a or a+c <= x or y+h <= b or b+d <= y, "Cruce de capas")
    return receipt


def componer(version, intento, foto, ruta, archivos, cerrar):
    import tempfile
    frozen = json.loads(version)
    with tempfile.TemporaryDirectory() as folder:
        base = Path(folder) / "base.png"
        cerrar(foto, base, frozen["plano"]["logo"])
        with Image.open(base) as image:
            fonts = pintar(image, frozen, archivos)
            image.save(ruta, format="PNG")
    return dict(version=digest(version.encode()), intento=intento, foto=huella(foto),
                archivo=huella(ruta), fuentes=fonts, distribucion=estudio_logo(frozen["plano"]))


VISTAS = {"foto", "texto", "pieza", "soporte"}


def texto(x):
    return isinstance(x, str) and bool(x.strip())


def observar(montaje, hechos):
    """Serialize only findings, before the existing judge compares them."""
    need(isinstance(hechos, dict) and hechos, "Sin observaciones")
    for key, fact in hechos.items():
        need(texto(key) and isinstance(fact, dict)
             and set(fact) == {"vista", "zona", "observado"}
             and fact["vista"] in VISTAS and texto(fact["zona"]) and texto(fact["observado"]),
             "Hecho incompleto o con juicio previo")
    need({"foto", "texto", "pieza"} <= {f["vista"] for f in hechos.values()}, "Faltan lecturas")
    link = {k: montaje[k] for k in ("version", "intento", "foto", "archivo")}
    return json.dumps(dict(link, hechos=hechos), sort_keys=True)


def comparar(lectura, esperado, referencias, razon, coincide, brecha):
    """Bind a reasoned finding to the original observations. No default verdict."""
    facts = json.loads(lectura)["hechos"]
    need(isinstance(referencias, list) and referencias and all(map(texto, referencias))
         and len(set(referencias)) == len(referencias) and set(referencias) <= facts.keys(),
         "Referencia inválida")
    need(texto(razon) and (coincide is None or type(coincide) is bool)
         and (brecha is None if coincide is True else texto(brecha)), "Comparación incoherente")
    return dict(lectura=digest(lectura.encode()), esperado=esperado, referencias=referencias,
                observado=[facts[k] for k in referencias], razon=razon, coincide=coincide,
                brecha=brecha, estado={True: "PASS", False: "DEFECTO", None: "NO VERIFICADO"}[coincide])


def entrega(version, intento, ruta, resultados, montaje, juicio, foto, archivos, cerrar, lectura=None):
    try:
        return revisar(version, intento, ruta, resultados, montaje, juicio, foto, archivos, cerrar, lectura)
    except (ValueError, TypeError, KeyError, AttributeError, OSError, IndexError):
        return "BLOCK"


def revisar(version, intento, ruta, resultados, montaje, juicio, foto, archivos, cerrar, lectura):
    """Reproduce the exact composition. The existing judge owns the VIS findings."""
    import tempfile
    frozen = json.loads(version)
    for c in frozen["criterios"]:
        if c["obligatorio"] != any(frozen["fuentes"][k][1] for k in c["origen"]):
            return "BLOCK"
    with tempfile.TemporaryDirectory() as folder:
        check = componer(version, intento, foto, Path(folder)/"replay.png", archivos, cerrar)
    if check != montaje or huella(ruta) != check["archivo"]:
        return "BLOCK"
    if set(resultados) != {c["id"] for c in frozen["criterios"]} or set(juicio) != set(frozen["rubrica"]):
        return "BLOCK"
    if observar(check, json.loads(lectura)["hechos"]) != lectura:
        return "BLOCK"
    hechos = json.loads(lectura)["hechos"]
    firma = {"vista": "soporte", "zona": "distribucion/logo",
             "observado": json.dumps(check["distribucion"], sort_keys=True, ensure_ascii=False)}
    need(hechos.get("distribucion/logo") == firma, "Sin medición espacial de marca")
    for key in ("VIS-D03.01", "VIS-D03.02", "VIS-D03.03", "VIS-D08.02"):
        refs = juicio[key]["referencias"]
        need("distribucion/logo" in refs and any(hechos[r]["vista"] == "pieza" for r in refs),
             "Sin contraste marca/pieza " + key)
    targets = [(c, resultados[c["id"]], c["obligatorio"]) for c in frozen["criterios"]]
    targets.extend((dict(esperado=frozen["reglas"][k], modo="juicio"), juicio[k], True)
                   for k in frozen["rubrica"])
    for target, row, required in targets:
        replay = comparar(lectura, target["esperado"], row["referencias"], row["razon"],
                          row["coincide"], row["brecha"])
        if replay != row or (required and replay["estado"] != "PASS"):
            return "BLOCK"
        facts = replay["observado"]
        if "vista" in target and any(f["vista"] != target["vista"] for f in facts):
            return "BLOCK"
        if target["modo"] == "literal" and replay["coincide"] is not None:
            if len(facts) != 1 or replay["coincide"] != (facts[0]["observado"] == target["esperado"]):
                return "BLOCK"
    return "PASS"
