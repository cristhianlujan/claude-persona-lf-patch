"""Transport for the existing SALY P5 visual review. No model or semantic judge here."""
import ast
import hashlib
import io
import json
import re
from pathlib import Path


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
    from PIL import ImageFont
    weight = layer["peso"]
    raw = Path(files[weight]).read_bytes()
    need(digest(raw) == ASSETS.get((family, weight)), "Fuente sin acreditar")
    face = ImageFont.truetype(io.BytesIO(raw), layer["px"])
    need(face.getname()[0] == family, "Familia incorrecta")
    return face, digest(raw)


def luminancia(rgb):
    def linear(x):
        x = x / 255
        return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    return sum(w * linear(x) for w, x in zip((.2126, .7152, .0722), rgb))


def contraste_rgb(a, b):
    x, y = sorted((luminancia(a), luminancia(b)))
    return (y + .05) / (x + .05)


def rgb_hex(color):
    need(isinstance(color, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", color), "Color inválido")
    return tuple(int(color[i:i+2], 16) for i in (1, 3, 5))


def referencias_logo(guias):
    """Derive each component's minimum from the authorized reference role set."""
    _, two, three = guias
    raw = next(line.split(":** ", 1)[1] for line in two.splitlines()
               if line.startswith("**Referencia de contraste del logo:** "))
    ref = json.loads(raw)
    roles = ref["fondos"]
    tokens_line = next(line for line in two.splitlines() if line.startswith("**Colores por rol:** "))
    tokens = dict(re.findall(r"`(\w+)` (#[0-9a-fA-F]{6})", tokens_line))
    allowed_line = next(line for line in two.splitlines() if line.startswith("**Fondos admitidos:** "))
    allowed = set(re.findall(r"`(\w+)`", allowed_line))
    need(isinstance(roles, list) and roles and len(set(roles)) == len(roles)
         and set(roles) <= allowed & tokens.keys(), "Referencia de fondo no autorizada")
    need(re.fullmatch(r"[a-f0-9]{64}", ref["activo_sha256"]), "Activo sin huella")
    # The guide carries the verified official outline, not caller-selected colors.
    compressed=re.search(r"^PARTES_DATA = (.+)$",three,re.M)
    if compressed:
        import base64,zlib
        parts=json.loads(zlib.decompress(base64.b85decode(ast.literal_eval(compressed[1]))))
    else:
        parts = ast.literal_eval(re.search(r"^PARTES = (\[.*?^\])", three, re.M | re.S)[1])
    colors = sorted({color.upper() for color, hole, _ in parts if not hole and color})
    need(colors, "Componentes ausentes")
    out = {}
    for color in colors:
        values = {role: contraste_rgb(rgb_hex(color), rgb_hex(tokens[role])) for role in roles}
        out[color] = dict(activo_sha256=ref["activo_sha256"], color=color,
                          referencia={role: tokens[role] for role in roles},
                          contrastes=values, minimo=min(values.values()))
    return out


def medir_contraste_logo(fondo, final, mascara, caja, referencias):
    """Worst contrast of opaque core pixels per official color on actual local background."""
    x, y, w, h = caja
    need(mascara.mode == "RGBA" and mascara.size == (w, h), "Máscara de firma inválida")
    bg = fondo.crop((x,y,x+w,y+h)).convert("RGB")
    done = final.crop((x,y,x+w,y+h)).convert("RGB")
    colors = {rgb_hex(color): color for color in referencias}
    evidence = {color: dict(pixeles=0, coincidentes=0, observado=None, minimo=rule["minimo"])
                for color,rule in referencias.items()}
    for mask, back, pixel in zip(mascara.getdata(), bg.getdata(), done.getdata()):
        if mask[3] != 255 or mask[:3] not in colors:
            continue
        entry = evidence[colors[mask[:3]]]
        entry["pixeles"] += 1
        if pixel != mask[:3]:
            continue
        entry["coincidentes"] += 1
        ratio = contraste_rgb(pixel, back)
        entry["observado"] = ratio if entry["observado"] is None else min(entry["observado"], ratio)
    for entry in evidence.values():
        entry["cumple"] = (entry["pixeles"] > 0 and entry["coincidentes"] == entry["pixeles"]
                           and entry["observado"] is not None and entry["observado"] >= entry["minimo"])
    return evidence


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
    for color, rule in referencias_logo(guias).items():
        sources["logo/contraste/" + color[1:]] = (dict(expected=rule, vista="soporte", modo="juicio"), True)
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


TRAITS_APART = 3      # of 7: what makes two layouts different
SHIFT_APART = 0.08    # and the blocks move on average this share of the canvas
GROUP_GAP = 0.08      # share of the height that separates two groups of text
COLUMNS, ROWS = ("izquierda", "centro", "derecha"), ("arriba", "medio", "abajo")

def _pct(part, whole):
    return round(100 * part / whole, 1)


def _covered(boxes, x0, y0, x1, y1):
    """Area of the window covered by the boxes, overlaps counted once."""
    clip = [(max(x, x0), max(y, y0), min(x + w, x1), min(y + h, y1)) for x, y, w, h in boxes]
    clip = [b for b in clip if b[0] < b[2] and b[1] < b[3]]
    xs = sorted({v for b in clip for v in (b[0], b[2])})
    ys = sorted({v for b in clip for v in (b[1], b[3])})
    return sum((xb - xa) * (yb - ya) for xa, xb in zip(xs, xs[1:]) for ya, yb in zip(ys, ys[1:])
               if any(b[0] <= xa and xb <= b[2] and b[1] <= ya and yb <= b[3] for b in clip))


def _middle(box):
    return box[0] + box[2] / 2, box[1] + box[3] / 2


def _cell(point, canvas):
    x, y = (min(2, max(0, int(3 * v / side))) for v, side in zip(point, canvas))
    return ROWS[y] + " " + COLUMNS[x]


def _texts(boxes):
    return {k: b for k, b in boxes.items() if k not in ("scene", "focus", "logo")}


def _groups(boxes, canvas):
    """Blocks of text that read together: a new group starts after a clear vertical gap."""
    rows, groups, end = sorted(_texts(boxes).values(), key=lambda b: b[1]), 0, None
    for b in rows:
        groups += end is None or b[1] - end > GROUP_GAP * canvas[1]
        end = b[1] + b[3] if end is None else max(end, b[1] + b[3])
    return groups


def _edge(boxes, canvas):
    texts, near = list(_texts(boxes).values()), 0.02 * canvas[0]
    for name, at in (("izquierdo", lambda b: b[0]), ("derecho", lambda b: b[0] + b[2]), ("eje central", lambda b: b[0] + b[2] / 2)):
        places = [at(b) for b in texts]
        if max(sum(abs(p - q) <= near for q in places) for p in places) > 0.6 * len(texts):
            return name
    return "escalonado"


def traits(boxes, canvas=(1080, 1350), family=None):
    """What a person would notice of a layout, in seven words."""
    main = [boxes[k] for k in ("headline", "body", "cta") if k in boxes]
    area = sum(b[2] * b[3] for b in main)
    mass = tuple(sum(_middle(b)[i] * b[2] * b[3] for b in main) / area for i in (0, 1))
    wide, tall = boxes["headline"][2] / canvas[0], boxes["headline"][3] / canvas[1]
    order = {k: _middle(boxes[k])[1] for k in ("focus", "headline", "body", "cta") if boxes.get(k)}
    return {"focus_at": _cell(_middle(boxes["focus"]), canvas) if boxes.get("focus") else "sin foto",
            "text_at": _cell(mass, canvas),
            "headline_shape": "columna" if wide < 0.45 or tall > 0.4 else "línea ancha" if wide >= 0.7 else "bloque",
            "edge": _edge(boxes, canvas),
            "order": " > ".join(sorted(order, key=order.get)),
            "groups": _groups(boxes, canvas),
            "family": family(boxes) if family else "FULL_BLEED"}


def _shift(a, b, canvas):
    keys = [k for k in a if k != "scene" and a.get(k) and b.get(k)]
    moved = [((_middle(a[k])[0] - _middle(b[k])[0]) / canvas[0], (_middle(a[k])[1] - _middle(b[k])[1]) / canvas[1]) for k in keys]
    return sum((x * x + y * y) ** 0.5 for x, y in moved) / len(moved)


def changed(a, b, canvas=(1080, 1350), family=None):
    one, two = traits(a, canvas, family), traits(b, canvas, family)
    return [k for k in one if one[k] != two[k]]


def same_layout(a, b, canvas=(1080, 1350), family=None):
    return len(changed(a, b, canvas, family)) < TRAITS_APART or _shift(a, b, canvas) < SHIFT_APART


def _free_window(boxes, canvas, skip=("scene", "focus")):
    """Largest window of the canvas without text, button or logo; and without the focus when skip leaves it out."""
    fixed = [b for k, b in boxes.items() if k not in skip and b is not None]
    xs = sorted({0, canvas[0], *(v for b in fixed for v in (b[0], b[0] + b[2]))})
    ys = sorted({0, canvas[1], *(v for b in fixed for v in (b[1], b[1] + b[3]))})
    return max((((x1-x0)*(y1-y0), [x0,y0,x1-x0,y1-y0]) for i,x0 in enumerate(xs) for x1 in xs[i+1:] for j,y0 in enumerate(ys) for y1 in ys[j+1:]
                if not any(x < x1 and x+w > x0 and y < y1 and y+h > y0 for x,y,w,h in fixed)), default=(0,[0,0,0,0]))


def _apart(a, b):
    dx = max(b[0] - a[0] - a[2], a[0] - b[0] - b[2], 0)
    dy = max(b[1] - a[1] - a[3], a[1] - b[1] - b[3], 0)
    return round((dx * dx + dy * dy) ** 0.5)


def medidas_distribucion(boxes, canvas=(1080, 1350)):
    area = canvas[0] * canvas[1]
    texts = _texts(boxes)
    third = canvas[1] / 3
    out = {"text_area_pct": _pct(_covered(list(texts.values()), 0, 0, *canvas), area),
           "largest_free_pct": _pct(_free_window(boxes, canvas)[0], area),
           "text_by_third_pct": [_pct(_covered(list(texts.values()), 0, i * third, canvas[0], (i + 1) * third), canvas[0] * third) for i in range(3)]}
    out["logo_relaciones"] = relaciones_logo(boxes)
    pairs = (("headline", "body"), ("body", "cta"), ("cta", "helper"))
    out["gaps_px"] = {f"{a}_{b}": _apart(texts[a], texts[b]) for a, b in pairs if a in texts and b in texts}
    if boxes.get("focus"):
        out["focus_pct"] = _pct(boxes["focus"][2] * boxes["focus"][3], area)
        out["largest_empty_pct"] = _pct(_free_window(boxes, canvas, ("scene",))[0], area)
        out["headline_to_focus_px"] = _apart(texts["headline"], boxes["focus"])
    # Descriptive measures, never aesthetic thresholds. Focus is the supplied box, not inferred saliency.
    fixed = [b for k,b in boxes.items() if k not in ("scene", "focus") and b is not None]
    width,height = canvas
    out["largest_empty_box"] = _free_window(boxes, canvas, ("scene",))[1]
    if not boxes.get("focus"):
        out["largest_empty_pct"] = out["largest_free_pct"]
    out["fixed_by_half_pct"] = [_pct(_covered(fixed, i*width/2,0,(i+1)*width/2,height), area/2) for i in range(2)]
    out["fixed_by_cell_pct"] = [[_pct(_covered(fixed, i*width/3,j*height/3,(i+1)*width/3,(j+1)*height/3),area/9) for i in range(3)] for j in range(3)]
    out["text_by_half_pct"] = [_pct(_covered(list(texts.values()),i*width/2,0,(i+1)*width/2,height),area/2) for i in range(2)]
    if boxes.get("focus"):
        x,y,w,h=boxes["focus"]
        out["focus_cover_pct"] = _pct(_covered(fixed,x,y,x+w,y+h),w*h)
    return out


def marco_diseno(guias, sources, plano):
    """Validate the source-declared brief and comparison contract, not a preferred corner."""
    contract = json.loads(next(line.split(": ", 1)[1] for line in guias[0].splitlines()
                               if line.startswith("Marco de diseño: ")))
    fields, dimensions = contract["campos"], contract["dimensiones"]
    need(fields and dimensions and len(set(fields)) == len(fields)
         and len(set(dimensions)) == len(dimensions), "Marco de fuente inválido")
    frame = plano.get("marco", {})
    need(set(frame) == set(fields) | {"seguridad"}, "Marco incompleto")
    def authorized(ref):
        return isinstance(ref, str) and ref in sources and ref != "plano" and sources[ref][1]
    for key in fields:
        value = frame[key]
        need(isinstance(value, dict) and set(value) == {"valor", "fuente", "estado"}
             and texto(value["valor"]) and authorized(value["fuente"])
             and value["estado"] in ("hecho", "supuesto"), "Campo sin fuente " + key)
    safe = frame["seguridad"]
    need(isinstance(safe, dict) and set(safe) == {"fuente", "justificacion", "exclusiones"}
         and authorized(safe["fuente"]) and texto(safe["justificacion"])
         and isinstance(safe["exclusiones"], list), "Seguridad sin fuente")
    for box in safe["exclusiones"]:
        need(isinstance(box, list) and len(box) == 4 and all(type(v) == int for v in box)
             and min(box[:2]) >= 0 and min(box[2:]) > 0
             and box[0]+box[2] <=1080 and box[1]+box[3] <=1350, "Exclusión inválida")
    for decision in plano["distribuciones"]["decisiones"].values():
        values = decision.get("dimensiones", {})
        need(isinstance(values, dict) and set(values) == set(dimensions)
             and all(map(texto, values.values())), "Comparación dimensional incompleta")
    # Bind exact source strings too, preserving assumptions as assumptions.
    references = {v["fuente"] for v in frame.values()}
    return json.loads(json.dumps(dict(marco=frame, fuentes={ref:sources[ref][0] for ref in references},
                dimensiones=dimensions)))


def seguridad_distribucion(boxes, exclusions):
    """Pixel overlap with declared interface exclusions; no platform defaults."""
    return {key: _covered(exclusions, x, y, x+w, y+h)
            for key, (x,y,w,h) in boxes.items() if key not in ("scene","focus")}


def validar_analisis(analysis, boxes, measures, marco, elegido):
    """The designer records perceptual groups and negative space, anchored to measured
    geometry and source-defined purpose. No automatic aesthetic threshold or corner."""
    need(isinstance(analysis,dict) and set(analysis)=={"grupos","vacios","dimensiones"}, "Análisis perceptivo ausente")
    known={k for k,v in boxes.items() if k!="scene" and v is not None}
    context={"medidas":measures,"cajas":boxes,"marco":marco}
    def evidence(rows):
        need(isinstance(rows,list) and rows, "Análisis sin evidencia")
        for row in rows:
            need(isinstance(row,dict) and set(row)=={"ruta","valor"} and isinstance(row["ruta"],list) and row["ruta"], "Medida sin ruta")
            need(_actual(row["ruta"],context)==row["valor"], "Medida de análisis no reproducible")
    def assessment(row):
        need(isinstance(row,dict) and all(texto(row.get(k)) for k in ("observado","funcion","rival"))
             and row.get("estado") in ("SUSTENTADO","DEFECTO","NO_VERIFICADO"), "Análisis sin observación contrastada")
        evidence(row.get("evidencia"))
        if elegido: need(row["estado"]=="SUSTENTADO", "Análisis de opción elegida no sustentado")
    groups=analysis["grupos"]
    need(isinstance(groups,list) and groups, "Grupos ausentes")
    roles=[]
    for group in groups:
        assessment(group)
        need(isinstance(group.get("roles"),list) and group["roles"] and set(group["roles"])<=known, "Grupo sin roles observables")
        roles.extend(group["roles"])
        if "logo" in group["roles"]:
            linked=set(group["roles"])-{"logo"}
            if linked:
                need(any(e["ruta"][:2]==["medidas","logo_relaciones"] and len(e["ruta"])>=3 and e["ruta"][2] in linked
                         for e in group["evidencia"]), "Grupo de firma sin relación medida con su ancla")
    need(set(roles)==known and len(roles)==len(known), "Grupos no cubren roles de la pieza")
    # An isolated brand must have its purpose evidenced, not merely a proximity number.
    for group in groups:
        if group["roles"]==["logo"]:
            need(any(e["ruta"][:2]==["marco","funcion_logo"] for e in group["evidencia"]), "Firma aislada sin función de fuente")
    voids=analysis["vacios"]
    need(isinstance(voids,list) and any(v.get("caja")==measures["largest_empty_box"] for v in voids), "Mayor vacío sin análisis")
    for void in voids:
        assessment(void)
        need(isinstance(void.get("caja"),list) and len(void["caja"])==4, "Vacío sin localización")
    dimensions=analysis["dimensiones"]
    need(isinstance(dimensions,dict) and dimensions, "Dimensiones sin análisis")
    for dimension in dimensions.values(): assessment(dimension)
    return analysis


def contrastar_alternativas(study, marco):
    options=study["opciones"]
    measured = {o["name"]: medidas_distribucion(o["boxes"]) for o in options}
    # Compare each alternative against its own calculated evidence, not a fixed visual ideal.
    decisions = study["decisiones"]
    need(set(decisions)==set(measured), "Falta comparación de alternativas")
    for name, decision in decisions.items():
        need(set(decision)=={"razon","medida","valor","dimensiones","medidas","tradeoff"} and texto(decision["razon"])
             and decision["medida"] in measured[name]
             and decision["valor"] == measured[name][decision["medida"]]
             and decision["medidas"]==measured[name] and texto(decision["tradeoff"]), "Decisión sin medida de su alternativa")
    safe = {o["name"]: seguridad_distribucion(o["boxes"], marco["seguridad"]["exclusiones"]) for o in options}
    need(not any(safe[study["elegida"]].values()), "Zona excluida invadida")
    return measured, decisions, safe


def estudio_logo(plano):
    actual = {k: v["caja"] for k,v in plano["capas"].items()}
    x,y,w = plano["logo"]
    actual["logo"] = [x,y,w,round(w*430/686)]
    if plano.get("foco") is not None:
        actual["focus"] = plano["foco"]
    study = plano["distribuciones"]
    options = study["opciones"]
    if options and "scene" in options[0]["boxes"]:
        need("escena_caja" in plano, "Escena elegida sin caja explícita")
        actual["scene"] = plano["escena_caja"]
        need(actual["scene"] is not None, "La guía fotográfica requiere escena")
    need(3 <= len(options) <= 6, "Faltan distribuciones")
    need(len({o["name"] for o in options}) == len(options), "Opciones repetidas")
    need(all(set(o["boxes"]) == set(actual) for o in options), "Roles incompletos en distribución")
    for o in options:
        for box in o["boxes"].values():
            need(isinstance(box,list) and len(box)==4 and all(type(v)==int for v in box)
                 and min(box[:2])>=0 and min(box[2:])>0
                 and box[0]+box[2]<=1080 and box[1]+box[3]<=1350, "Caja inválida en estudio")
    compare = _layout_authority(None)["same_layout"]
    need(all(not compare(a["boxes"],b["boxes"]) for i,a in enumerate(options) for b in options[i+1:]),
         "Distribuciones no distintas")
    need(len({perfil_logo(o["boxes"]) for o in options}) >= 2, "Firma sin alternativa espacial")
    if "cta" in actual:
        need(any(relaciones_logo(o["boxes"])["cta"]["solape_vertical_pct"] < 50 for o in options),
             "Firma siempre agrupada con CTA")
    chosen = [o for o in options if o["name"] == study["elegida"]]
    need(len(chosen)==1 and chosen[0]["boxes"] == actual, "Distribución no coincide con plano")
    measured, decisions, safe = contrastar_alternativas(study, plano["marco"])
    return {"elegida": study["elegida"], "actual": relaciones_logo(actual), "seguridad": safe,
            "opciones": {o["name"]: relaciones_logo(o["boxes"]) for o in options},
            "medidas": measured, "decisiones": decisions}


def contrastes(guias, pedido, plano):
    src, _, _, _ = fuentes(guias, pedido, plano)
    rules = {}
    frame = marco_diseno(guias, src, plano)
    chosen = plano["distribuciones"]["decisiones"][plano["distribuciones"]["elegida"]]["dimensiones"]
    for ref, (line, active) in src.items():
        if not active or not re.fullmatch(r"\d+/\d+", ref):
            continue
        match = re.match(r"^\*\*Contraste obligatorio \[(\w+)/(\w+);([\w,]+)\]\*\* (.+)$", line)
        if not match:
            continue
        view, mode, zones, rule = match.groups()
        zones = zones.split(",")
        need(view in VISTAS and mode == "juicio" and len(set(zones)) == len(zones), "Contraste inválido")
        narrative = plano.get("narrativa", {})
        need(all(texto(narrative.get(k)) for k in ("protagonista", "conflicto", "contexto", "lectura_esperada", "lectura_rival"))
             and isinstance(narrative.get("funciones"), dict)
             and set(narrative["funciones"]) == set(plano["capas"])
             and all(map(texto, narrative["funciones"].values())), "Narrativa sin consolidar")
        bank = [content for _, (content, _) in src.items() if isinstance(content, str)
                and content.startswith("- `" + plano["situation_id"] + "` (")]
        need(len(bank) == 1, "Situación sin fuente")
        rules[ref] = dict(vista=view, modo=mode, zonas=[view+":"+z for z in zones],
                          esperado=dict(regla=rule, situacion=bank[0], narrativa=json.loads(json.dumps(narrative)), marco=frame, decision=dict(chosen)))
    return rules


def _capacidades():
    raw=globals().get("capacidades")
    if raw is None:
        raw=Path(__file__).with_name("saly_p5_chat_contract_v1.json").read_bytes()
    return json.loads(raw)


def catalogo_etapas(guias):
    """Activities and expected fields are inherited from the generated stage text."""
    out = {}
    for g, doc in enumerate(guias, 1):
        active = None
        for i, line in enumerate(doc.splitlines(), 1):
            match = re.match(r"^## Etapa (\d+)\. (.+)$", line)
            if match:
                active = int(match[1])
                need(active not in out, "Etapa duplicada")
                out[active] = dict(titulo=match[2], campos=None, contrato=None, actividades={})
            elif line.startswith("## "):
                active = None
            elif active is not None and line.strip():
                if line.startswith("Salidas de etapa: "):
                    fields = json.loads(line.split(": ", 1)[1])
                    need(isinstance(fields,list) and fields and len(set(fields))==len(fields)
                         and all(texto(k) for k in fields), "Contrato de salida inválido")
                    out[active]["campos"] = fields
                elif line.startswith("Contrato de etapa: "):
                    out[active]["contrato"] = _capacidades()["etapas"][line.split(": ",1)[1]]
                    out[active]["campos"] = list(out[active]["contrato"]["salidas"])
                elif not line.startswith(("Sigue con la parte ", "Evidencia VIS: ", "Marco de diseño: ", "Reglas del brief: ")):
                    if not re.fullmatch(r"\*\*[^*]+\*\*",line) and not line.startswith(("**Qué dejas resuelto:**","**Deja resuelto:**")):
                        out[active]["actividades"][f"{g}/{i}"] = line
    need(out and list(out)==list(range(1,len(out)+1)) and all(x["campos"] and x["contrato"] and x["actividades"] for x in out.values()), "Etapas incompletas")
    return out


def validar_incidencias(items):
    need(isinstance(items,list) and all(isinstance(x,dict) and set(x)=={"tipo","detalle"}
         and x["tipo"] in ("DEFECTO","NO_VERIFICADO") and texto(x["detalle"]) for x in items), "Incidencias sin tipar")
    return items


def _layout_authority(guias):
    code=_capacidades()["espacial"]
    scope=dict(globals())
    exec(code,scope)
    return scope


def historial_layout(contenido, revision):
    """Bind a read of the existing history to the recorded source revision; no new history writer."""
    scope = _layout_authority(None)
    need(isinstance(contenido,str) and isinstance(revision,str) and re.fullmatch(r"[0-9a-f]{40}",revision),
         "Histórico sin revisión exacta")
    scope["history_rows"](contenido)
    return dict(ruta=scope["HISTORY_PATH"], revision=revision, sha256=digest(contenido.encode()), contenido=contenido)


def diagnostico_distribucion(guias, plan, options):
    scope = _layout_authority(guias)
    history=plan["historial_distribucion"]
    need(history==historial_layout(history["contenido"],history["revision"]), "Histórico alterado")
    reference=json.loads(next(line.split(": ",1)[1] for line in guias[1].splitlines() if line.startswith("Referencia historial: ")))
    need({k:history[k] for k in ("ruta","sha256")}==reference, "Histórico no coincide con fuente del commit")
    rows=scope["history_rows"](history["contenido"])[-scope["RECENT_PIECES"]:]
    copy=plan["copy_aprobado"]
    packet={"payload":{"canvas":[1080,1350],"response_fields":["schema","request_sha256","options"],
                       "territory":plan["territorio_elegido"],"copy":copy,"box_keys":["scene","focus","logo",*copy],
                       "recent_layouts":rows},"sha256":"study"}
    # No new geometry or comparator. This path gives every option/pair's existing deterministic evidence.
    result=scope["diagnose_study"](packet,{"schema":scope["RESPONSE"],"request_sha256":"study","options":options})
    for row,option in zip(result["options"],options):
        if isinstance(option,dict) and isinstance(option.get("boxes"),dict) and option["boxes"].get("scene") is None:
            row["failures"].append("CHAT_IMAGE_SCENE_REQUIRED")
            result["failures"].append("CHAT_IMAGE_SCENE_REQUIRED")
            if row["index"] in result["viable_indices"]:result["viable_indices"].remove(row["index"])
            result["status"]="BLOCK"
    result["history"]={k:v for k,v in history.items() if k!="contenido"}
    result["options_sha256"]=digest(json.dumps(options,sort_keys=True,ensure_ascii=False).encode())
    return result


def validate_layout_admission(guias, plan, options):
    study=plan["distribuciones"]
    need(options==study["opciones"], "Opciones no vinculadas al estudio")
    report=diagnostico_distribucion(guias,plan,options)
    need(report["status"]=="PASS", "; ".join(report["failures"]) or "Estudio sin evidencia")
    need(plan["preflight_distribucion"]==report, "Preflight de distribución alterado")
    contrastar_alternativas(study, plan["marco"])
    analyses=plan["analisis_opciones"]
    need(set(analyses)=={o["name"] for o in options}, "Alternativa sin análisis perceptivo")
    for o in options:
        analysis=validar_analisis(analyses[o["name"]],o["boxes"],medidas_distribucion(o["boxes"]),plan["marco"],o["name"]==study["elegida"])
        need(set(analysis["dimensiones"])==set(study["decisiones"][o["name"]]["dimensiones"]), "Dimensiones no vinculadas al marco")


def fondo_escena_fuente(guias,plan):
    """No extra palette: role and color must match the identity source when a scene is partial."""
    if plan["escena_caja"]==[0,0,1080,1350]:
        return None
    two=guias[1]
    line=next(x for x in two.splitlines() if x.startswith("**Colores por rol:**"))
    palette=dict(re.findall(r"`(\w+)` (#[0-9A-Fa-f]{6})",line))
    allowed=re.findall(r"`(\w+)`",next(x for x in two.splitlines() if x.startswith("**Fondos admitidos:**")))
    role=plan["fondo_escena"]["rol"]
    need(role in allowed and plan["fondo_escena"]["color"]==palette[role], "Fondo de escena fuera de identidad")
    return palette[role]


def check_visible_layout(guias,plan):
    scope=_layout_authority(guias)
    boxes=plan["prevision"]["boxes"]
    scope["check_edge_and_gaps"]([{"key":k,"box":v,"align":None} for k,v in scope["_texts"](boxes).items()])
    analysis=validar_analisis(plan["analisis_visible"],boxes,plan["prevision"]["medidas"],plan["marco"],True)
    need(set(analysis["dimensiones"])==set(plan["distribuciones"]["decisiones"][plan["distribuciones"]["elegida"]]["dimensiones"]), "Dimensiones visibles no vinculadas")


def contrato_salida(contract, salida):
    """Structural admission before cognition; schema comes from the pinned guide."""
    kinds = {"str": str, "list": list, "dict": dict, "NoneType": type(None)}
    for key, spec in contract["salidas"].items():
        value = salida[key]
        need(type(value) in [kinds[k] for k in spec["tipos"]], "Tipo de salida: " + key)
        if spec["contenido"] and value is not None:
            need(texto(value) if isinstance(value,str) else bool(value), "Salida vacía: " + key)
    for key, fields in contract.get("colecciones",{}).items():
        need(isinstance(salida[key],list) and all(isinstance(row,dict) and set(fields)<=set(row)
             and all(row[f] is not None and (not isinstance(row[f],str) or texto(row[f])) for f in fields)
             for row in salida[key]), "Colección incompleta: "+key)
    for selector in contract.get("selecciones",[]):
        need(sum(row[selector["clave"]]==salida[selector["valor"]] for row in salida[selector["coleccion"]])==1,
             "Selección no existe en alternativas: "+selector["valor"])
    if contract.get("slots"):
        slots=contract["slots"]
        copy=salida["copy"]
        need(set(copy)<=set(slots) and {k for k,v in slots.items() if v["required"]}<=set(copy),
             "Slots no conformes")
        need(all(texto(v) and len(v)<=slots[k]["max_chars"] for k,v in copy.items()), "Texto fuera de contrato de slot")
        need(set(salida["slot_decisions"])==set(slots), "Decisión de slot ausente")
    for rule in contract.get("decisiones", []):
        value = salida
        for part in rule["ruta"]:
            need(isinstance(value,dict) and part in value, "Decisión ausente")
            value = value[part]
        need(value in rule["aceptados"], "Decisión no aprobada: " + str(rule["ruta"]))
    for route in contract.get("sin_fallas", []):
        value = salida
        for part in route:
            need(isinstance(value,dict) and part in value, "Fallas no declaradas")
            value = value[part]
        need(isinstance(value,list) and not value, "Revisión registra fallas")


def _actual(path, document):
    for key in path:
        need((isinstance(document,dict) and key in document) or
             (isinstance(document,list) and type(key) is int and 0<=key<len(document)), "Vínculo de salida sin evidencia")
        document = document[key]
    return document


def _proyeccion(prev, contract):
    plan = {}
    for r in prev:
        plan.update(r["aporte_plano"])
    visual={k:plan[k] for k in contract["proyeccion"]}
    boxes=dict(visual["prevision"]["boxes"])
    if "focus" in boxes:
        boxes["foto"]=boxes.pop("focus")
    return {"canvas":[1080,1350],"texts":{k:v["texto"] for k,v in visual["capas"].items()},
            "boxes":boxes,"sizes_px":{k:v["px"] for k,v in visual["capas"].items()},
            "photo":visual["escena_visible"]}


def _cold_authority(guias):
    code=_capacidades()["lectura"]
    scope={}
    exec(code,scope)
    return scope


def _etapa(guias,pedido,prev,salida,aporte_plano,filas):
    cat = catalogo_etapas(guias)
    etapa = len(prev)+1
    need(etapa in cat and all(p["estado"]=="PASS" for p in prev), "Etapa previa no aprobada")
    authority=cat[etapa]
    need(isinstance(salida,dict) and set(salida)==set(authority["campos"]), "Salida de etapa incompleta")
    need(isinstance(aporte_plano,dict), "Aporte de plano inválido")
    contract = authority["contrato"]
    contrato_salida(contract, salida)
    by_role={cat[r["etapa"]]["contrato"]["rol"]:r["salida"] for r in prev}
    for field,ref in contract.get("continuidad",{}).items():
        role,key=ref.split("/",1)
        need(salida[field]==by_role[role][key], "Salida contradice continuidad: "+field)
    if contract.get("lenguaje"):
        before=by_role["COPY"]["copy"];after=salida["copy"];issues=salida["issues"]
        need(set(before)==set(after), "Revisión cambia roles")
        modified={k for k in before if before[k]!=after[k]}
        need(all(isinstance(i,dict) and {"slot","original","revised","problem","kind"}<=set(i)
                 and i["slot"] in before and i["original"]==before[i["slot"]] and i["revised"]==after[i["slot"]]
                 and texto(i["problem"]) for i in issues), "Cambio de lenguaje sin trazabilidad")
        need({i["slot"] for i in issues}==modified and (salida["verdict"]!="APPROVED" or not modified), "Cambio de lenguaje no explicado")
    if contract.get("territorio"):
        selected=[t for t in by_role["ART_EXPLORATION_V3"]["territories"] if t["name"]==salida["selected"]]
        need(len(selected)==1 and all(selected[0].get(k)==v for k,v in aporte_plano["territorio_elegido"].items()),
             "Territorio elegido no corresponde a la exploración")
    for binding in contract.get("vinculos", []):
        need(_actual(binding["salida"],salida)==_actual(binding["plano"],aporte_plano), "Salida no coincide con aporte")
    if contract.get("estudio"):
        plan = {}
        for r in prev:
            plan.update(r["aporte_plano"])
        plan.update(aporte_plano)
        validate_layout_admission(guias, plan, salida[contract["estudio"]])
    if contract.get("plano"):
        plan = {}
        for r in prev:
            plan.update(r["aporte_plano"])
        plan.update(aporte_plano)
        estudio_logo(plan)
        fondo_escena_fuente(guias,plan)
        need(salida[contract["plano"]] == plan["capas"], "Capas del plano no vinculadas")
        choice=salida[contract["eleccion"]]
        study=plan["distribuciones"]
        need(choice["chosen"]==study["elegida"] and set(choice["discarded"])==set(study["decisiones"])-{choice["chosen"]}, "Elección no vinculada al estudio")
        scope=_layout_authority(guias)
        for name, explanation in {choice["chosen"]:choice["reason"],**choice["discarded"]}.items():
            cited={float(n.replace(",", ".")) for n in re.findall(r"\d+(?:[.,]\d+)?",explanation)}
            need(cited & scope["_numbers"](study["decisiones"][name]["medidas"]), "Elección sin medida: "+name)
        need({k:v["texto"] for k,v in plan["capas"].items()}==plan["copy_aprobado"], "Copy del plano no coincide")
        need(isinstance(plan.get("escena_visible"),dict) and plan["escena_visible"] and all(texto(v) for v in plan["escena_visible"].values()), "Escena visible sin describir")
        check_visible_layout(guias, plan)
    if contract.get("checklist"):
        plan={}
        for r in prev:
            plan.update(r["aporte_plano"])
        plan.update(aporte_plano)
        resolver_criterios(guias,pedido,salida[contract["checklist"]],plan)
        review=salida[contract["revision"]]
        need(review["medidas"]==plan["prevision"]["medidas"] and review["lectura"]==prev[-1]["salida"] and review["analisis"]==plan["analisis_visible"], "Revisión no vinculada a medidas o lectura real")
        need(not _cold_authority(guias)["contradicted"](review["lectura"]), "Lectura en frío contradice aprobación")
    incoming={"pedido":pedido}
    for r in prev:
        incoming.update({f'{r["etapa"]}/{k}':v for k,v in r["salida"].items()})
    if "proyeccion" in contract:
        incoming = {"pieza_prevista": _proyeccion(prev,contract)}
        need(incoming["pieza_prevista"], "Proyección visible ausente")
        if contract.get("lectura"):
            scope=_cold_authority(guias)
            packet={"payload":{"piece":incoming["pieza_prevista"],"response_fields":["schema","request_sha256",*salida]},"sha256":"cold"}
            scope["accept_cold_read"](packet,dict(salida,schema=scope["RESPONSE"],request_sha256="cold"))
    need(isinstance(filas,dict) and set(filas)==set(authority["actividades"]), "Actividades de etapa incompletas")
    result={}
    for ref,rule in authority["actividades"].items():
        f=filas[ref]
        need(set(f)=={"insumos","salidas","aportes","porque","observado","incidencias","contraste","evidencia"} and texto(f["porque"]) and texto(f["observado"]), "Fila de etapa incompleta")
        need(isinstance(f["insumos"],list) and f["insumos"] and set(f["insumos"])<=incoming.keys(), "Entrada no aceptada")
        need(isinstance(f["salidas"],list) and f["salidas"] and set(f["salidas"])<=salida.keys(), "Evidencia de salida ausente")
        need(isinstance(f["aportes"],list) and set(f["aportes"])<=aporte_plano.keys(), "Aporte no trazado")
        documents={"entrada":{k:incoming[k] for k in f["insumos"]},
                   "salida":{k:salida[k] for k in f["salidas"]},
                   "aporte":{k:aporte_plano[k] for k in f["aportes"]}}
        evidence=f["evidencia"]
        need(isinstance(evidence,list) and evidence and all(isinstance(e,dict) and set(e)=={"tipo","ruta","valor"}
             and e["tipo"] in documents and isinstance(e["ruta"],list) and e["ruta"] and _actual(e["ruta"],documents[e["tipo"]])==e["valor"]
             for e in evidence), "Referencia de actividad no reproducible")
        need({"entrada","salida"}<={e["tipo"] for e in evidence}, "Actividad sin vínculo entrada/salida")
        incidencias=validar_incidencias(f["incidencias"])
        finding=f["contraste"]
        need(isinstance(finding,dict) and set(finding)=={"estado","prueba","rival","brecha"}
             and finding["estado"] in ("VERIFICADO","DEFECTO","NO_VERIFICADO","DIFERIDO")
             and texto(finding["prueba"]) and texto(finding["rival"]), "Contraste de actividad ausente")
        state=finding["estado"]
        vis=re.match(r"^- `(VIS-D[\d.]+)`",rule)
        future_only=(vis and vis[1] in contract.get("vis_diferidos",[])) or rule.startswith("**Contraste obligatorio [foto/")
        need(not future_only or state=="DIFERIDO", "Prueba visual futura declarada verificada")
        if state=="DIFERIDO":
            need(not incidencias and texto(finding["brecha"]), "Diferimiento sin prueba pendiente")
            row=dict(esperado=rule, observado=f["observado"], razon=finding["prueba"],
                     rival=finding["rival"], brecha=finding["brecha"], estado="DIFERIDO")
        else:
            verdict={"VERIFICADO":True,"DEFECTO":False,"NO_VERIFICADO":None}[state]
            need((finding["brecha"] is None if verdict is True else texto(finding["brecha"])), "Brecha incoherente")
            obs=dict(vista="soporte",zona=ref,observado=f["observado"],incidencias=incidencias)
            reading=json.dumps(dict(hechos={ref:obs}),sort_keys=True,ensure_ascii=False)
            row=comparar(reading,rule,[ref],finding["prueba"],verdict,finding["brecha"],
                         {ref:dict(razon=finding["prueba"],coincide=verdict,brecha=finding["brecha"])})
            row["rival"]=finding["rival"]
        result[ref]=dict(fuente=rule,entrada={k:incoming[k] for k in f["insumos"]},
                         propuesta={k:salida[k] for k in f["salidas"]},aportes={k:aporte_plano[k] for k in f["aportes"]},evidencia=evidence,juicio=row)
    used=set(k for f in filas.values() for k in f["salidas"])
    need(used==set(salida), "Campos sin evaluación")
    need(set(k for f in filas.values() for k in f["aportes"])==set(aporte_plano), "Aporte de plano sin evaluar")
    if prev and "proyeccion" not in contract:
        need(any(k.startswith(str(etapa-1)+"/") for f in filas.values() for k in f["insumos"]), "No consume etapa previa")
    payload=dict(etapa=etapa,titulo=authority["titulo"],entrada=digest(json.dumps(incoming,sort_keys=True,ensure_ascii=False).encode()),
                 anterior=prev[-1]["huella"] if prev else None, salida=salida,aporte_plano=aporte_plano,filas=filas,resultados=result,
                 estado="PASS" if all(x["juicio"]["estado"] in ("PASS","DIFERIDO") for x in result.values()) else "BLOCK")
    return dict(payload,huella=digest(json.dumps(payload,sort_keys=True,ensure_ascii=False).encode()))


def validar_recorrido(guias,pedido,recorrido,plano=None):
    need(isinstance(recorrido,list), "Recorrido ausente")
    accepted=[]; reconstructed={}
    for receipt in recorrido:
        reproduced=_etapa(guias,pedido,accepted,receipt["salida"],receipt["aporte_plano"],receipt["filas"])
        need(reproduced==receipt and receipt["estado"]=="PASS", "Etapa no aceptada o alterada")
        accepted.append(receipt);reconstructed.update(receipt["aporte_plano"])
    if plano is not None:
        need(len(accepted)==len(catalogo_etapas(guias)) and reconstructed==plano, "Recorrido incompleto o plano no vinculado")
    return accepted


def evaluar_etapa(guias,pedido,recorrido,salida,aporte_plano,filas):
    return _etapa(guias,pedido,validar_recorrido(guias,pedido,recorrido),salida,aporte_plano,filas)


def resolver_criterios(guias, pedido, criterios, plano):
    src, family, weights, rubric = fuentes(guias, pedido, plano)
    marco_diseno(guias, src, plano)
    estudio_logo(plano)
    fondo_escena_fuente(guias,plano)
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
    contrast_requirements = {}
    for ref, rule in contrastes(guias, pedido, plano).items():
        matches = [c for c in resolved if c["origen"] == [ref]
                   and all(c[k] == rule[k] for k in ("vista", "modo", "esperado"))]
        need(len(matches) == 1, "Falta contraste exacto de fuente " + ref)
        contrast_requirements[matches[0]["id"]] = rule["zonas"]
    for ref, (rule, active) in src.items():
        if active and ref.startswith("campaña/"):
            need(any(c["origen"] == [ref] and c["esperado"] == rule["expected"]
                     and c["vista"] == rule["vista"] and c["modo"] == rule["modo"]
                     for c in resolved), "Falta criterio de campaña " + ref)
    logo_requirements = {}
    for ref, (rule, active) in src.items():
        if active and ref.startswith("logo/contraste/"):
            matches = [c for c in resolved if c["origen"] == [ref]
                       and c["esperado"] == rule["expected"] and c["vista"] == rule["vista"]
                       and c["modo"] == rule["modo"]]
            need(len(matches) == 1, "Falta criterio contraste de logo " + ref)
            logo_requirements[matches[0]["id"]] = rule["expected"]["color"]
    required = {k for k, (_, active) in src.items() if active and "/" not in k}
    required.update("rol/" + k for k in plano["capas"])
    need(required <= keys, "Falta cobertura: " + str(sorted(required - keys)))
    need(all(a["peso"] in weights for a in plano["capas"].values()), "Peso fuera de identidad")
    requirements = json.loads(next(line.split(": ",1)[1] for line in guias[2].splitlines() if line.startswith("Evidencia VIS: ")))
    need(isinstance(requirements,dict) and set(requirements)<=set(rubric) and all(isinstance(v,list) and v and all(x in {"distribucion/plano","distribucion/render","pieza"} or (isinstance(x,str) and re.fullmatch(r"(?:foto|texto|pieza|soporte):\w+",x)) for x in v) for v in requirements.values()), "Evidencia VIS inválida")
    return src, family, weights, rubric, keys, resolved, requirements, contrast_requirements, logo_requirements


def congelar(guias, pedido, criterios, plano, archivos, recorrido):
    src, family, weights, rubric, keys, resolved, requirements, contrast_requirements, logo_requirements = resolver_criterios(guias,pedido,criterios,plano)
    validar_recorrido(guias,pedido,recorrido,plano)
    catalog = catalogo_etapas(guias)
    final_contract = catalog[len(catalog)]["contrato"]
    need(recorrido[-1]["salida"][final_contract["checklist"]]==criterios, "Checklist no coincide con etapa final")
    deferred = {ref for receipt in recorrido for ref, row in receipt["resultados"].items()
                if row["juicio"]["estado"]=="DIFERIDO"}
    vis_deferred={ref for ref in deferred if any(ref in r["resultados"] and re.match(r"^- `(VIS-D[\d.]+)`",r["resultados"][ref]["fuente"]) for r in recorrido)}
    need(deferred-vis_deferred <= {ref for c in resolved if c["obligatorio"] for ref in c["origen"]},
         "Obligación diferida sin criterio obligatorio")
    need(prever_distribucion(plano,archivos,family)==plano.get("prevision"), "Previsión de cajas visibles ausente o alterada")
    version = json.dumps(dict(recorrido=recorrido, evidencia_vis=requirements, evidencia_contraste=contrast_requirements, evidencia_contraste_logo=logo_requirements, referencias_logo=referencias_logo(guias), pedido=pedido, plano=plano, criterios=resolved, familia=family,
                              fuentes={k: src[k] for k in keys}, rubrica=rubric,
                              reglas=dict(re.findall(r"^- `(VIS-D[\d.]+)` (.+)$", guias[2], re.M)),
                              guias=[digest(s.encode()) for s in guias]), sort_keys=True)
    from PIL import Image
    pintar(Image.new("RGB", (1080, 1350)), json.loads(version), archivos)
    return version


def pintar(image, frozen, files):
    from PIL import ImageDraw
    draw = ImageDraw.Draw(image)
    plan = frozen["plano"]
    x, y, w = plan["logo"]
    boxes = [(x, y, w, round(w * 430 / 686))]
    receipt = {}
    rendered = {"logo": list(boxes[0]), "scene":plan["escena_caja"]}
    if plan.get("foco") is not None:
        rendered["focus"] = plan["foco"]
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
        rendered[role] = list(layer["caja"]) if role == "cta" else [x+dx,y+(h-height)//2,width,height]
        receipt[role] = [list(face.getname()), layer["peso"], layer["px"], sha, layer["texto"]]
    for i, (x, y, w, h) in enumerate(boxes):
        need(w > 0 and h > 0 and min(x, y, image.width-x-w, image.height-y-h) >= 43, "Margen")
        for a, b, c, d in boxes[:i]:
            need(x+w <= a or a+c <= x or y+h <= b or b+d <= y, "Cruce de capas")
    return receipt, rendered


def prever_distribucion(plano, archivos, familia):
    """Exact visible text boxes on a blank canvas before asking for an image."""
    from PIL import Image
    _, boxes = pintar(Image.new("RGB",(1080,1350)), {"plano":plano,"familia":familia}, archivos)
    return dict(boxes=boxes,medidas=medidas_distribucion(boxes))


def componer(version, intento, foto, ruta, archivos, cerrar):
    from PIL import Image
    import tempfile
    frozen = json.loads(version)
    with tempfile.TemporaryDirectory() as folder:
        base = Path(folder) / "base.png"
        plan=frozen["plano"]
        fondo=fondo_logo(foto)
        if plan["escena_caja"] != [0,0,1080,1350]:
            x,y,w,h=plan["escena_caja"]
            background=Image.new("RGB",fondo.size,plan["fondo_escena"]["color"])
            background.paste(fondo.crop((x,y,x+w,y+h)),(x,y))
            fondo=background
        input_path=Path(folder)/"escena.png"
        fondo.save(input_path,format="PNG")
        cerrar(input_path, base, plan["logo"])
        with Image.open(base) as image:
            fonts, rendered = pintar(image, frozen, archivos)
            image.save(ruta, format="PNG")
            rendered_logo = rendered["logo"]
            contrast_logo = medir_contraste_logo(fondo, image, raster_logo(rendered_logo[2]),
                                                  rendered_logo, frozen["referencias_logo"])
    need({"boxes":rendered,"medidas":medidas_distribucion(rendered)}==frozen["plano"]["prevision"], "Render divergente de previsión")
    return dict(version=digest(version.encode()), intento=intento, foto=huella(foto),
                archivo=huella(ruta), fuentes=fonts, distribucion=estudio_logo(frozen["plano"]),
                render={"boxes": rendered, "medidas": medidas_distribucion(rendered), "contraste_logo": contrast_logo,
                        "seguridad": seguridad_distribucion(rendered, frozen["plano"]["marco"]["seguridad"]["exclusiones"])})


VISTAS = {"foto", "texto", "pieza", "soporte"}


def texto(x):
    return isinstance(x, str) and bool(x.strip())


def observar(montaje, hechos):
    """Serialize only findings, before the existing judge compares them."""
    need(isinstance(hechos, dict) and hechos, "Sin observaciones")
    for key, fact in hechos.items():
        need(texto(key) and isinstance(fact, dict)
             and set(fact) == {"vista", "zona", "observado", "incidencias", "atributos"}
             and fact["vista"] in VISTAS and texto(fact["zona"]) and texto(fact["observado"]),
             "Hecho incompleto o con juicio previo")
        validar_incidencias(fact["incidencias"])
        need(isinstance(fact["atributos"],dict) and fact["atributos"], "Hechos sin atributos")
        for a in fact["atributos"].values():
            need(isinstance(a,dict) and set(a)=={"valor","evidencia","limitacion"}
                 and type(a["valor"]) in (bool,str,int,float,type(None))
                 and texto(a["evidencia"]) and (a["limitacion"] is None or texto(a["limitacion"])),
                 "Atributo sin evidencia")
    need({"foto", "texto", "pieza"} <= {f["vista"] for f in hechos.values()}, "Faltan lecturas")
    link = {k: montaje[k] for k in ("version", "intento", "foto", "archivo")}
    return json.dumps(dict(link, hechos=hechos), sort_keys=True)


def comparar(lectura, esperado, referencias, razon, coincide, brecha, hallazgos=None, atributo=None):
    """Bind a reasoned finding to the original observations. No default verdict."""
    facts = json.loads(lectura)["hechos"]
    need(isinstance(referencias, list) and referencias and all(map(texto, referencias))
         and len(set(referencias)) == len(referencias) and set(referencias) <= facts.keys(),
         "Referencia inválida")
    need(texto(razon) and (coincide is None or type(coincide) is bool)
         and (brecha is None if coincide is True else texto(brecha)), "Comparación incoherente")
    adverse=[x for k in referencias for x in validar_incidencias(facts[k]["incidencias"])]
    if atributo is not None:
        need(hallazgos is not None, "Sin hallazgos por atributo")
        # Incidences remain global integrity warnings; comparisons use only their own observed attribute.
        adverse=[]
        for k in referencias:
            item=facts[k]["atributos"].get(atributo)
            need(item is not None, "Atributo sin extracción: "+atributo)
            val=item["valor"]
            if type(val) is bool or val is None:
                need(hallazgos[k]["coincide"] is val, "Contraste contradice atributo observado")
            need(not item["limitacion"] or hallazgos[k]["coincide"] is not True, "Limitación no resuelta")
    if adverse:
        need(coincide is not True, "Juicio contradice incidencia observada")
        if any(x["tipo"]=="DEFECTO" for x in adverse):
            need(coincide is False, "Defecto observado no resuelto")
    if hallazgos is not None:
        need(isinstance(hallazgos, dict) and set(hallazgos) == set(referencias), "Hallazgos incompletos")
        for h in hallazgos.values():
            need(isinstance(h, dict) and set(h) == {"razon", "coincide", "brecha"}
                 and texto(h["razon"]) and (h["coincide"] is None or type(h["coincide"]) is bool)
                 and (h["brecha"] is None if h["coincide"] is True else texto(h["brecha"])), "Hallazgo inválido")
        vals = [h["coincide"] for h in hallazgos.values()]
        derived = False if False in vals else None if None in vals else True
        need(coincide is derived, "Veredicto contradice hallazgos")
    row = dict(lectura=digest(lectura.encode()), esperado=esperado, referencias=referencias,
                observado=[facts[k] for k in referencias], razon=razon, coincide=coincide,
                brecha=brecha, estado={True: "PASS", False: "DEFECTO", None: "NO VERIFICADO"}[coincide])
    if hallazgos is not None:
        row["hallazgos"] = hallazgos
    if atributo is not None:
        row["atributo"] = atributo
    return row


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
    if check != montaje or huella(ruta) != check["archivo"] or any(check["render"]["seguridad"].values()):
        return "BLOCK"
    if set(resultados) != {c["id"] for c in frozen["criterios"]} or set(juicio) != set(frozen["rubrica"]):
        return "BLOCK"
    if observar(check, json.loads(lectura)["hechos"]) != lectura:
        return "BLOCK"
    hechos = json.loads(lectura)["hechos"]
    # Only unscoped integrity incidents block globally; criterion-specific adverse evidence is
    # stored in its own attribute and compared below.
    need(not any(validar_incidencias(f["incidencias"]) for f in hechos.values()), "Incidencia de imagen no resuelta")
    support = {"distribucion/plano": check["distribucion"], "distribucion/render": check["render"]}
    perceptual=[f for f in hechos.values() if f["vista"]=="pieza" and f["zona"]=="analisis_perceptivo"]
    need(len(perceptual)==1, "Falta análisis perceptivo observado de la pieza")
    observed_analysis=json.loads(perceptual[0]["observado"])
    valid=validar_analisis(observed_analysis,check["render"]["boxes"],check["render"]["medidas"],frozen["plano"]["marco"],True)
    need(set(valid["dimensiones"])==set(frozen["plano"]["analisis_visible"]["dimensiones"]), "Dimensiones del render incompletas")
    measured_logo = check["render"]["contraste_logo"]
    need(set(measured_logo) == set(frozen["referencias_logo"]), "Componentes de medición incompletos")
    need(set(frozen["evidencia_contraste_logo"].values()) == set(measured_logo), "Criterios de firma incompletos")
    for cid, color in frozen["evidencia_contraste_logo"].items():
        zone = "contraste_logo_" + color[1:]
        key = "soporte:" + zone
        row = resultados[cid]
        entry = measured_logo[color]
        fact = dict(vista="soporte", zona=zone, observado=json.dumps(entry, sort_keys=True, ensure_ascii=False), incidencias=[])
        need({k:hechos.get(key,{}).get(k) for k in fact} == fact and row["referencias"] == [key]
             and key in row.get("hallazgos", {}), "Sin medición reproducible de logo " + color)
        need(entry["cumple"] and row["coincide"] is True, "Contraste de logo insuficiente " + color)
    bindings = [(juicio[rule], zones) for rule,zones in frozen["evidencia_vis"].items()]
    bindings += [(resultados[key], zones) for key,zones in frozen.get("evidencia_contraste", {}).items()]
    for row, required_evidence in bindings:
        refs = row["referencias"]
        for key in required_evidence:
            if ":" in key:
                view, zone = key.split(":", 1)
                matches = [r for r in refs if hechos[r]["vista"] == view and hechos[r]["zona"] == zone]
                need(len(matches) == 1 and matches[0] in row.get("hallazgos", {}), "Sin contraste de zona " + key)
            elif key == "pieza":
                need(any(hechos[r]["vista"] == "pieza" for r in refs), "Sin observación visual")
            else:
                expected = {"vista":"soporte", "zona":key, "observado":json.dumps(support[key],sort_keys=True,ensure_ascii=False), "incidencias":[]}
                need(key in refs and {k:hechos.get(key,{}).get(k) for k in expected} == expected, "Sin evidencia reproducible " + key)
    targets = [(c, resultados[c["id"]], c["obligatorio"], c["id"]) for c in frozen["criterios"]]
    targets.extend((dict(esperado=frozen["reglas"][k], modo="juicio"), juicio[k], True, k)
                   for k in frozen["rubrica"])
    for target, row, required, cid in targets:
        need(row.get("atributo")==cid, "Criterio sin extracción propia")
        replay = comparar(lectura, target["esperado"], row["referencias"], row["razon"],
                          row["coincide"], row["brecha"], row.get("hallazgos"), cid)
        if replay != row or (required and replay["estado"] != "PASS"):
            return "BLOCK"
        facts = replay["observado"]
        if "vista" in target and any(f["vista"] != target["vista"] for f in facts):
            return "BLOCK"
        if target["modo"] == "literal" and replay["coincide"] is not None:
            if len(facts) != 1 or replay["coincide"] != (facts[0]["atributos"][cid]["valor"] == target["esperado"]):
                return "BLOCK"
    return "PASS"
