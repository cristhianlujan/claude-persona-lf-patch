"""SALY P5 candidate: the finished image against its approved plan.

The judge looks at the image and writes where each part ended up and what it saw first. The code
does the rest: it compares those boxes with the plan and measures on the pixels the contrast of
every text. The judge cannot approve by opinion what these measures show to be wrong.

Contrast follows the WCAG 2 formula (4.5 to 1; 3 to 1 for large text). It is a web rule, used here
as a floor and at phone size. The place a generator gives to a text always moves a little: the
tolerance is ours.

No model call, no database, no effect authority.
"""
from io import BytesIO

PHONE_WIDTH = 390
LARGE_TEXT_PX = 24        # on the phone
CONTRAST_TEXT, CONTRAST_LARGE = 4.5, 3.0
MOVED_MAX = 0.08          # of the canvas side, between centres
SIZE_RANGE = (0.6, 1.6)   # of the planned height or width
TOGETHER_MAX = 0.12       # the whole piece may slide this much of the height and stay the same composition
TOGETHER_SPREAD = 0.05
MARGIN = 0.03             # a little under the 4 % of the plan: this only decides if the slide still has air
MIN_INK = 0.005           # less ink than this in the box means there is no text there
FIELDS = ("observed_boxes", "seen_order")

INSTRUCTION = (" En observed_boxes escribe [x, y, ancho, alto] en píxeles de la imagen final para cada clave de planned_zones, "
               "ajustado a lo que se ve y no a lo planeado; null si esa parte no aparece. En seen_order escribe las tres primeras "
               "claves en el orden en que las mira alguien que ve la pieza por primera vez. El código compara esos lugares con el "
               "plano y mide el contraste de cada texto sobre la imagen; no apruebes por intención lo que no se ve.")


def _require(ok, code):
    if not ok:
        raise ValueError(code)


def check_fields(response, zones, size):
    """The judge answers for every zone, inside the image."""
    boxes, order = response["observed_boxes"], response["seen_order"]
    _require(isinstance(boxes, dict) and set(boxes) == set(zones), "P5_IMAGE_BOXES_COVERAGE")
    for name, b in boxes.items():
        _require(b is None or (isinstance(b, list) and len(b) == 4 and all(type(v) in (int, float) for v in b) and min(b[:2]) >= 0
                 and min(b[2:]) > 0 and b[0] + b[2] <= size[0] and b[1] + b[3] <= size[1]), "P5_IMAGE_BOX_OUTSIDE:" + name)
    _require(isinstance(order, list) and len(order) == min(3, len(zones)) and len(set(map(str, order))) == len(order)
             and set(map(str, order)) <= set(zones), "P5_IMAGE_SEEN_ORDER")


def _light(value):
    value /= 255
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def _ratio(a, b):
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def contrast(image, box):
    """Contrast between the letters and the hardest quarter of their background, or None without letters."""
    x, y, w, h = (round(v) for v in box)
    linear = [_light(v) for v in range(256)]
    pixels = image.crop((x, y, max(x + 1, x + w), max(y + 1, y + h))).convert("RGB").tobytes()
    lums = sorted(0.2126 * linear[pixels[i]] + 0.7152 * linear[pixels[i + 1]] + 0.0722 * linear[pixels[i + 2]]
                  for i in range(0, len(pixels), 3))
    # Two groups, letters and background: the cut that separates them best (Otsu, on perceived lightness).
    bins = [0] * 101
    for v in lums:
        bins[round(100 * v ** (1 / 2.4))] += 1
    total, whole = len(lums), sum(i * n for i, n in enumerate(bins))
    best, cut, seen, mass = 0, None, 0, 0
    for i in range(100):
        seen, mass = seen + bins[i], mass + i * bins[i]
        if 0 < seen < total:
            gap = seen * (total - seen) * (mass / seen - (whole - mass) / (total - seen)) ** 2
            if gap > best:
                best, cut = gap, seen
    if cut is None:
        return None
    dark, clear = lums[:cut], lums[cut:]
    if min(len(dark), len(clear)) < MIN_INK * total:
        return None
    # The letters are the smaller group; the background is judged where it comes closest to them.
    if len(dark) <= len(clear):
        return round(_ratio(dark[len(dark) // 2], clear[len(clear) // 4]), 1)
    return round(_ratio(clear[len(clear) // 2], dark[3 * len(dark) // 4]), 1)


def slid_together(zones, observed, scale, canvas):
    """Pixels that the whole piece moved up or down as one, or 0 when its parts moved apart.

    Real gas image, 22/12/2026: everything sat about 115 px lower, in order and with air, and each part was
    reported as misplaced. What a person notices is a part that leaves the others.
    """
    pairs = [(b, zones[k]["box"]) for k, b in observed.items() if b]
    if len(pairs) < 4:
        return 0
    low = max((b[1] + b[3]) * scale for b, _ in pairs)
    high = min(b[1] * scale for b, _ in pairs)
    moves = sorted((b[1] + b[3] / 2) * scale - p[1] - p[3] / 2 for b, p in pairs)
    shift = moves[len(moves) // 2]
    apart = sum(abs(m - shift) > TOGETHER_SPREAD * canvas[1] for m in moves)
    edge = MARGIN * canvas[0]
    return shift if apart <= 1 and abs(shift) <= TOGETHER_MAX * canvas[1] and high >= edge and low <= canvas[1] - edge else 0


def compare(zones, reading_order, response, image_bytes, canvas=(1080, 1350)):
    """Every difference with the plan that a person would notice, with its measure and what to do."""
    from PIL import Image
    found = []
    with Image.open(BytesIO(image_bytes)) as image:
        image.load()
        sx, sy = canvas[0] / image.width, canvas[1] / image.height
        slid = slid_together(zones, response["observed_boxes"], sy, canvas)
        for name, zone in zones.items():
            seen, plan, label = response["observed_boxes"][name], zone["box"], zone["name"]
            where = f"desde x {plan[0]}, y {plan[1]}, de {plan[2]} × {plan[3]} px"
            if seen is None:
                found.append({"code": "MISSING:" + name, "finding": f"{label} no aparece.", "action": f"Incluir {label.lower()} {where}."})
                continue
            b = [seen[0] * sx, seen[1] * sy, seen[2] * sx, seen[3] * sy]
            at = b[1] - slid  # its place among the others
            moved = max(abs(b[0] + b[2] / 2 - plan[0] - plan[2] / 2) / canvas[0], abs(at + b[3] / 2 - plan[1] - plan[3] / 2) / canvas[1])
            # A text fills only part of its box, so its place is judged by the edge it leans on and by its middle height.
            if zone["kind"] == "text":
                edge = {"left": b[0] - plan[0], "right": b[0] + b[2] - plan[0] - plan[2]}.get(
                    zone["align"], b[0] + b[2] / 2 - plan[0] - plan[2] / 2)
                over = max(plan[1] - at, at + b[3] - plan[1] - plan[3], 0)
                moved = max(abs(edge) / canvas[0], over / canvas[1])
                resized = b[2] > SIZE_RANGE[1] * plan[2] or b[3] > SIZE_RANGE[1] * plan[3]
            else:
                resized = any(not SIZE_RANGE[0] <= b[i] / plan[i] <= SIZE_RANGE[1] for i in (2, 3))
            if moved > MOVED_MAX or resized:
                found.append({"code": "PLACEMENT:" + name,
                              "finding": f"{label} quedó desde x {round(b[0])}, y {round(b[1])}, de {round(b[2])} × {round(b[3])} px.",
                              "action": f"Llevar {label.lower()} a su lugar: {where}."})
            if zone["kind"] in ("text", "cta"):
                phone = zone["size_px"] * PHONE_WIDTH / canvas[0]
                floor = CONTRAST_LARGE if phone >= LARGE_TEXT_PX else CONTRAST_TEXT
                ratio = contrast(image, seen)
                if ratio is None:
                    found.append({"code": "NO_TEXT_THERE:" + name, "finding": f"Donde se señaló {label.lower()} no hay letras que medir.",
                                  "action": f"Escribir {label.lower()} {where}."})
                elif ratio < floor:
                    found.append({"code": "CONTRAST:" + name, "finding": f"{label} tiene un contraste de {ratio} a 1; necesita {floor} a 1.",
                                  "action": f"Dejar más lisa y más distinta del texto la zona de {label.lower()}, {where}."})
    planned = [n for n in reading_order if n in zones][:2]
    if response["seen_order"][0] not in planned:
        first = zones[response["seen_order"][0]]["name"]
        found.append({"code": "FIRST_READ:" + response["seen_order"][0], "finding": f"Lo primero que se mira es {first.lower()}.",
                      "action": "Que se vea primero " + " y luego ".join(zones[n]["name"].lower() for n in planned) + "."})
    return found
