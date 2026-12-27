"""SALY P5 candidate: every piece composes its own layout, and the code measures the options.

There is no catalogue of layouts. The art director writes three or more options for this scene and
this copy, the code measures each one, and the plan is drawn from the option chosen with those
measures. Two layouts are compared by what a person would notice (where the subject is, where the
text sits, the shape of the headline, the edge it leans on, the order, the groups and the kind of
piece), so moving a block a few pixels does not count as another layout.

The same comparison runs against the layouts of the latest pieces, so P5 does not settle on one.
Whether a layout is beautiful stays with the art director and the plan judge.

No model call, no database, no effect authority.
"""
import json
import re

from saly_p5_chat_delivery_v1 import relaciones_logo, perfil_logo
from pathlib import Path

from saly_creative_situations_v1 import (
    check_edge_and_gaps, _covered, _joined, _lines, _near_same, _note, _pct, _require, _stems, HEADLINE_MIN, MARGIN_MIN, TEXT_MIN)

ROOT = Path(__file__).resolve().parents[1]
HISTORY_PATH = "sandbox_runs/saly_v04_final/saly_p5_layout_history_v1.json"
REQUEST = "SALY_P5_LAYOUT_STUDY_REQUEST_V1"
RESPONSE = "SALY_P5_LAYOUT_STUDY_RESPONSE_V1"
DECISION = "SALY_P5_LAYOUT_STUDY_V1"
OPTION_FIELDS = ("name", "born_from", "gives_up", "boxes")
SCENE_FIELDS = ("name", "concept", "narrative", "moment_shown", "focal_element", "image_adds")  # what is seen, not the craft notes
MIN_OPTIONS, MAX_OPTIONS = 3, 6
RECENT_PIECES = 5
# Ours, calibrated on the gas piece, its hand-made alternatives and small shifts of them; see the tests.
TRAITS_APART = 3      # of 7: what makes two layouts different
SHIFT_APART = 0.08    # and the blocks move on average this share of the canvas
PLAN_DRIFT = 1        # traits the finished plan may change from the chosen option
FOCUS_COVER_MAX = 0.10
GROUP_GAP = 0.08      # share of the height that separates two groups of text

STUDY = """Antes de dibujar el plano, compón tú las distribuciones de esta pieza: al menos tres, hasta seis. No uses plantillas por costumbre.
Cada opción nace de algo de esta escena y de estos textos: hacia dónde mira o se mueve la persona, de dónde viene la luz, qué lugar queda vacío, cuánto mide el titular, qué debe sentirse primero. Escribe esa causa en born_from, con las cosas concretas de la escena, y en gives_up lo que esa opción pierde.
Puedes cambiar todo: dónde está el foco y qué tan grande o recortado se ve, si la foto llena el lienzo o solo una parte, o si no hay foto; si el titular es una línea ancha, una columna o un bloque; por dónde entra el ojo y por dónde sale; si los textos van juntos o separados, y en qué borde se apoyan. Al menos una opción debe ser la que no harías por costumbre.
En boxes escribe [x, y, ancho, alto] en píxeles para cada clave de box_keys. scene es la foto completa y focus es lo que debe mirarse dentro de ella (rostro, manos u objeto); si no hay foto, las dos van en null.
El código mide cada opción y rechaza el estudio si:
- dos opciones se parecen: deben cambiar al menos tres de estos siete rasgos y no solo unos píxeles: lugar del foco, lugar de los textos, forma del titular, borde de apoyo, orden, cantidad de grupos y tipo de pieza;
- una opción repite la distribución de una de las últimas piezas (recent_layouts);
- un texto, el botón o el logo tapan más del 10 % del foco, se cruzan entre sí o quedan a menos del 4 % del ancho de un borde;
- un texto no cabe en su caja ni con el tamaño mínimo (titular 70 px, los demás 28 px);
- titular, apoyo, botón y condición no comparten un mismo borde (izquierdo, derecho o eje central, el que pida la escena), con 8 px de tolerancia; solo sale de él lo que va al lado de otro texto en la misma fila;
- el espacio no crece entre grupos: el apoyo va más cerca del titular que del botón, y nunca hay menos de 24 px entre dos textos;
- la foto queda como franja o bloque aparte: al menos el titular, el apoyo o la acción va sobre ella o a su lado;
- born_from podría ser de otra pieza.
Evita columnas de diapositiva: conecta texto y foco mediante mirada, gesto, línea o luz.
largest_empty_pct es la mayor zona sin foco, textos ni logo. Si es grande, di en gives_up para qué sirve ese vacío; si no ayuda a leer ni a mirar, agranda el foco o el titular.
La firma es otro grupo: prueba relaciones diferentes con acción, mensaje y foco. No fijes esquina. Compara distancia, solape de fila y escala; incluye una alternativa fuera de la fila CTA. Elige luego con todas las medidas."""

CHOICE = """La distribución sale de layout_decision, el estudio de esta misma pieza con lo que el código midió en cada opción. Elige una y dibuja el plano desde ella; puedes afinar cajas y tamaños, no cambiarla por otra. Manda sobre la familia que anotó la exploración.
En layout_choice devuelve chosen (el nombre), reason (por qué sirve más a esta idea) y discarded (un motivo por cada opción que dejas). Cada motivo cita con su número al menos una medida de esa opción; el código rechaza el plano si falta.
Elige por la idea y por cómo se recorre la pieza, no por la que tenga más aire. En la escena describe el lugar del foco que eligió la distribución."""

REVIEW = """layout_options trae todas las distribuciones que se estudiaron, con sus medidas, y la elegida. Compara: si otra sirve mejor al mensaje y a la primera lectura, es ADJUST en VIS-D03.01, VIS-D03.02 o VIS-D03.03, nombra la opción y la medida que lo muestra. largest_empty_pct es la mayor zona sin foco, textos ni logo: si no ayuda a leer ni a mirar, es ADJUST en VIS-D03.02 con esa medida. Para VIS-D03.01/02/03 y VIS-D08.02, contrasta firma con acción, mensaje y foco: cita logo_relaciones, qué elementos se agrupan y qué opción evita competencia. Si la firma parece otra acción sin función, ADJUST. No impongas una esquina. Revisa el recurso por su función."""

COLUMNS, ROWS = ("izquierda", "centro", "derecha"), ("arriba", "medio", "abajo")


def load_history():
    data = json.loads((ROOT / HISTORY_PATH).read_text(encoding="utf-8"))
    _require(data.get("schema") == "SALY_P5_LAYOUT_HISTORY_V1" and data.get("effect_authority") is False, "LAYOUT_HISTORY_SCHEMA")
    return data["pieces"]


def check_history(rows):
    _require(isinstance(rows, list) and all(isinstance(r, dict) and _note(r.get("piece")) and isinstance(r.get("boxes"), dict)
                                            and "headline" in r["boxes"] for r in rows), "LAYOUT_HISTORY_ROWS")
    return rows


def _middle(box):
    return box[0] + box[2] / 2, box[1] + box[3] / 2


def _cell(point, canvas):
    x, y = (min(2, max(0, int(3 * v / side))) for v, side in zip(point, canvas))
    return ROWS[y] + " " + COLUMNS[x]


def _texts(boxes):
    return {k: b for k, b in boxes.items() if k not in ("scene", "focus", "logo")}


def _family(boxes):
    from saly_creative_blueprint_handoff_v1 import observed_composition_family
    layers = [{"kind": "cta" if k == "cta" else "text", "copy_keys": [k], "box": b} for k, b in _texts(boxes).items()]
    if boxes.get("scene"):
        layers.append({"kind": "generated", "copy_keys": [], "box": boxes["scene"]})
    return observed_composition_family(layers)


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


def traits(boxes, canvas=(1080, 1350)):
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
            "family": _family(boxes)}


def _shift(a, b, canvas):
    keys = [k for k in a if k != "scene" and a.get(k) and b.get(k)]
    moved = [((_middle(a[k])[0] - _middle(b[k])[0]) / canvas[0], (_middle(a[k])[1] - _middle(b[k])[1]) / canvas[1]) for k in keys]
    return sum((x * x + y * y) ** 0.5 for x, y in moved) / len(moved)


def changed(a, b, canvas=(1080, 1350)):
    one, two = traits(a, canvas), traits(b, canvas)
    return [k for k in one if one[k] != two[k]]


def same_layout(a, b, canvas=(1080, 1350)):
    return len(changed(a, b, canvas)) < TRAITS_APART or _shift(a, b, canvas) < SHIFT_APART


def _free(boxes, canvas, skip=("scene", "focus")):
    """Largest window of the canvas without text, button or logo; and without the focus when skip leaves it out."""
    fixed = [b for k, b in boxes.items() if k not in skip]
    xs = sorted({0, canvas[0], *(v for b in fixed for v in (b[0], b[0] + b[2]))})
    ys = sorted({0, canvas[1], *(v for b in fixed for v in (b[1], b[1] + b[3]))})
    return max((x1 - x0) * (y1 - y0) for i, x0 in enumerate(xs) for x1 in xs[i + 1:] for j, y0 in enumerate(ys) for y1 in ys[j + 1:]
               if not _covered(fixed, x0, y0, x1, y1))


def _apart(a, b):
    dx = max(b[0] - a[0] - a[2], a[0] - b[0] - b[2], 0)
    dy = max(b[1] - a[1] - a[3], a[1] - b[1] - b[3], 0)
    return round((dx * dx + dy * dy) ** 0.5)


def measures(boxes, canvas=(1080, 1350)):
    area = canvas[0] * canvas[1]
    texts = _texts(boxes)
    third = canvas[1] / 3
    out = {"text_area_pct": _pct(_covered(list(texts.values()), 0, 0, *canvas), area),
           "largest_free_pct": _pct(_free(boxes, canvas), area),
           "text_by_third_pct": [_pct(_covered(list(texts.values()), 0, i * third, canvas[0], (i + 1) * third), canvas[0] * third) for i in range(3)]}
    out["logo_relaciones"] = relaciones_logo(boxes)
    pairs = (("headline", "body"), ("body", "cta"), ("cta", "helper"))
    out["gaps_px"] = {f"{a}_{b}": _apart(texts[a], texts[b]) for a, b in pairs if a in texts and b in texts}
    if boxes.get("focus"):
        out["focus_pct"] = _pct(boxes["focus"][2] * boxes["focus"][3], area)
        out["largest_empty_pct"] = _pct(_free(boxes, canvas, ("scene",)), area)
        out["headline_to_focus_px"] = _apart(texts["headline"], boxes["focus"])
    return out


def _numbers(value):
    if isinstance(value, dict):
        value = list(value.values())
    return {n for v in value for n in _numbers(v)} if isinstance(value, list) else {float(value)}


def study_packet(territory, copy, recent, seal, canvas=(1080, 1350)):
    recent = check_history(recent)[-RECENT_PIECES:]
    return seal({"schema": REQUEST, "role": "NATIVE_GPT_ART_DIRECTOR", "instruction": STUDY, "canvas": list(canvas),
                 "territory": territory, "copy": copy, "box_keys": ["scene", "focus", "logo", *copy],
                 "recent_layouts": [{"piece": r["piece"], "traits": traits(r["boxes"], canvas), "boxes": r["boxes"]} for r in recent],
                 "option_fields": list(OPTION_FIELDS), "min_options": MIN_OPTIONS, "max_options": MAX_OPTIONS,
                 "response_fields": ["schema", "request_sha256", "options"], "effect_authority": False})


def _check_boxes(name, boxes, keys, canvas):
    _require(isinstance(boxes, dict) and set(boxes) == set(keys), "LAYOUT_BOXES:" + name)
    _require((boxes["scene"] is None) == (boxes["focus"] is None), "LAYOUT_FOCUS_WITHOUT_SCENE:" + name)
    for k, b in boxes.items():
        if b is None and k in ("scene", "focus"):
            continue
        _require(isinstance(b, list) and len(b) == 4 and all(type(v) is int for v in b) and min(b[:2]) >= 0 and min(b[2:]) > 0
                 and b[0] + b[2] <= canvas[0] and b[1] + b[3] <= canvas[1], f"LAYOUT_BOX_OUTSIDE:{name}:{k}")
    fixed = {k: b for k, b in boxes.items() if k not in ("scene", "focus")}
    for k, (x, y, w, h) in fixed.items():
        _require(min(x, y, canvas[0] - x - w, canvas[1] - y - h) >= MARGIN_MIN * canvas[0], f"LAYOUT_TOO_CLOSE_TO_THE_EDGE:{name}:{k}")
        _require(not any(_covered([b], x, y, x + w, y + h) for other, b in fixed.items() if other != k), f"LAYOUT_BLOCKS_CROSS:{name}:{k}")
    if boxes["focus"]:
        x, y, w, h = boxes["focus"]
        _require(_covered([boxes["scene"]], x, y, x + w, y + h) == w * h, "LAYOUT_FOCUS_OUTSIDE_SCENE:" + name)
        _require(_covered(list(fixed.values()), x, y, x + w, y + h) <= FOCUS_COVER_MAX * w * h, "LAYOUT_TEXT_COVERS_THE_FOCUS:" + name)
    _require(_family(boxes) != "BANDS", "LAYOUT_SLIDE_BANDS:" + name)
    _require(not boxes["scene"] or any(_joined(boxes[k], boxes["scene"]) for k in fixed if k not in ("logo", "helper")),
             "LAYOUT_SLIDE_STACKED_SCENE:" + name)
    check_edge_and_gaps([{"key": k, "box": b, "align": None} for k, b in _texts(boxes).items()], canvas)


def _check_texts_fit(name, boxes, copy, canvas):
    """Every text has room at the smallest size the plan admits; the button keeps its inner margin."""
    title = "emphasis" if "emphasis" in copy else "headline"
    for k, text in copy.items():
        size = round((HEADLINE_MIN if k == title else TEXT_MIN) * canvas[0])
        room = {"box": boxes[k], "text_layout": {"size_px": size, "tracking_px": 0, "wrap": k != "cta"},
                "cta_treatment": {"padding_x_px": 24 if k == "cta" else 0}}
        lines = _lines(text, room)
        _require(lines is not None and lines * size * 1.1 <= boxes[k][3], f"LAYOUT_TEXT_DOES_NOT_FIT:{name}:{k}")


def accept_study(packet, response, seal):
    """Measured options, or the exact reason why they are not real alternatives."""
    p = packet["payload"]
    canvas = p["canvas"]
    _require(isinstance(response, dict) and set(response) == set(p["response_fields"]) and response["schema"] == RESPONSE
             and response["request_sha256"] == packet["sha256"], "LAYOUT_STUDY_BINDING")
    options = response["options"]
    _require(isinstance(options, list) and MIN_OPTIONS <= len(options) <= MAX_OPTIONS, "LAYOUT_STUDY_OPTIONS")
    here = _stems(" ".join([*(p["territory"][k] for k in SCENE_FIELDS), *p["copy"].values()]))
    for o in options:
        _require(isinstance(o, dict) and set(o) == set(OPTION_FIELDS) and all(_note(o[k]) for k in OPTION_FIELDS[:3]), "LAYOUT_OPTION_FIELDS")
        _check_boxes(o["name"], o["boxes"], p["box_keys"], canvas)
        _check_texts_fit(o["name"], o["boxes"], p["copy"], canvas)
        _require(len(_stems(o["born_from"]) & here) >= 2, "LAYOUT_NOT_BORN_FROM_THIS_PIECE:" + o["name"])
        for r in p["recent_layouts"]:
            _require(not same_layout(o["boxes"], r["boxes"], canvas), f"LAYOUT_REPEATS_A_RECENT_PIECE:{o['name']}:{r['piece']}")
    _require(len({o["name"] for o in options}) == len(options), "LAYOUT_NAMES_REPEATED")
    for i, a in enumerate(options):
        for b in options[i + 1:]:
            _require(not same_layout(a["boxes"], b["boxes"], canvas), f"LAYOUT_OPTIONS_ALIKE:{a['name']}:{b['name']}")
            _require(not _near_same(a["born_from"], b["born_from"]), f"LAYOUT_SAME_CAUSE:{a['name']}:{b['name']}")
    _require(len({perfil_logo(o["boxes"]) for o in options}) >= 2, "LAYOUT_LOGO_NO_RELATIVE_ALTERNATIVE")
    if "cta" in p["copy"]:
        _require(any(relaciones_logo(o["boxes"])["cta"]["solape_vertical_pct"] < 50 for o in options),
                 "LAYOUT_LOGO_ALL_IN_CTA_ROW")
    return seal({"schema": DECISION, "study_request_sha256": packet["sha256"], "canvas": canvas, "instruction": CHOICE,
                 "choice_fields": ["chosen", "reason", "discarded"],
                 "options": [dict(json.loads(json.dumps(o)), traits=traits(o["boxes"], canvas), measures=measures(o["boxes"], canvas))
                             for o in options], "effect_authority": False})


def _plan_boxes(layers, focus):
    boxes = {k: l["box"] for l in layers for k in (["logo"] if l["kind"] == "logo" else l["copy_keys"])}
    scenes = [l["box"] for l in layers if l["kind"] == "generated"]
    return dict(boxes, scene=max(scenes, key=lambda b: b[2] * b[3], default=None), focus=focus if scenes else None)


def check_choice(decision, art_response):
    """The plan comes from one studied option, chosen with its measures. Returns that option."""
    p, choice = decision["payload"], art_response["layout_choice"]
    options = {o["name"]: o for o in p["options"]}
    _require(isinstance(choice, dict) and set(choice) == set(p["choice_fields"]) and choice["chosen"] in options, "LAYOUT_CHOICE_FIELDS")
    chosen = options[choice["chosen"]]
    discarded = choice["discarded"]
    _require(isinstance(discarded, dict) and set(discarded) == set(options) - {choice["chosen"]}, "LAYOUT_CHOICE_DISCARDED")
    for name, text in {choice["chosen"]: choice["reason"], **discarded}.items():
        _require(_note(text), "LAYOUT_CHOICE_EMPTY:" + name)
        said = {float(n.replace(",", ".")) for n in re.findall(r"\d+(?:[.,]\d+)?", text)}
        _require(bool(said & _numbers(options[name]["measures"])), "LAYOUT_CHOICE_WITHOUT_MEASURE:" + name)
    drift = changed(chosen["boxes"], _plan_boxes(art_response["layers"], chosen["boxes"]["focus"]), p["canvas"])
    _require(len(drift) <= PLAN_DRIFT, "LAYOUT_PLAN_IS_ANOTHER_LAYOUT:" + ",".join(drift))
    return chosen


def record(decision, art_response, piece):
    """Row to add to the history, so the next piece does not repeat this one."""
    chosen = check_choice(decision, art_response)
    return {"piece": piece, "layout": chosen["name"], "boxes": _plan_boxes(art_response["layers"], chosen["boxes"]["focus"])}
