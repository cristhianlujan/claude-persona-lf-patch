"""SALY P5 candidate: ideas that start from a validated situation, not from a metaphor.

Opt-in module, not wired into the chain yet. It gives the strategist and the art
director (Fase A) a bank of situations validated by the owner, and checks their
answers with code:

- Strategy must pick one situation of the bank and say the moment, what the person
  does today and what they feel.
- Fase A writes many short titles first, each tied to a situation, and only then
  develops two territories from two different situations (research on LLM idea
  fixation: Deng, Brucks and Toubia; Meincke, Mollick and Terwiesch).
- A territory whose idea is a metaphor, whose focus is a category cliché, or that
  suggests paying debts or planned expenses is rejected.

No model call, no database, no effect authority.
"""
import json
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BANK_PATH = "sandbox_runs/saly_v04_final/saly_p5_situation_bank_v1.json"
LEVELS = {"SITUACION_CONCRETA": 1, "SITUACION_TRANSVERSAL": 2, "METAFORA_OBJETO": 3, "METAFORA_ABSTRACTA": 4}
ALLOWED_IDEA_LEVELS = ("SITUACION_CONCRETA", "SITUACION_TRANSVERSAL")
# Added to the existing territory fields; focal_element, concept and narrative already exist.
SITUATION_TERRITORY_FIELDS = ("from_title", "situation_id", "level", "moment_shown", "person_visible", "image_adds")
MIN_TITLES = 8
MAX_TITLE_WORDS = 10
MIN_TITLE_SITUATIONS = 3

STRATEGY_SITUATION = """Antes de definir qué comunicar, elige UNA situación del banco de situaciones validado (situation_bank). No inventes situaciones fuera del banco.
Devuelve situation_id, moment (qué acaba de pasarle a la persona, en una frase concreta), worker_today (qué hace hoy para resolverlo) y feeling (qué siente en ese momento).
La idea central nace de esa situación: el imprevisto del momento, que pasa de la noche a la mañana, es un monto chico y hay que resolverlo ya.
Respeta el principio del producto: el adelanto es la billetera de emergencia para imprevistos no planificados. Nunca sugieras usarlo para cuotas, deudas, otro préstamo ni gastos planificados."""

EXPLORATION_SITUATION = """Primero escribe title_pool: al menos 8 títulos cortos (máximo 10 palabras), cada uno con el situation_id del banco del que nace. Usa al menos 3 situaciones distintas y haz que los títulos sean realmente distintos entre sí. No desarrolles todavía.
Después desarrolla exactamente dos territorios a partir de dos títulos del pool, de dos situaciones distintas. Cada territorio declara from_title, situation_id, level, moment_shown (qué se ve que acaba de pasar) y person_visible.
La idea es la situación, no una metáfora: level debe ser SITUACION_CONCRETA (situación de tipo MOMENTO) o SITUACION_TRANSVERSAL (situación transversal). Una metáfora solo puede ser un recurso de ejecución dentro de una situación, nunca la idea.
El foco visual no puede ser una imagen obvia de la categoría (category_cliches). Una SITUACION_CONCRETA muestra a la persona en su momento.
Respeta el principio del producto: nunca cuotas, deudas, otro préstamo ni gastos planificados.
En image_adds di qué cuenta la escena que el titular no dice: la salida, el alivio, una consecuencia o una tensión que se ve. Mostrar otra vez el problema del titular no cuenta. Lo que escribas ahí tiene que verse después en la escena del plano.
La familia BANDS (foto entre un bloque de texto arriba y otro abajo) no se admite en esta ruta: se lee como una diapositiva."""


def _norm(text):
    text = unicodedata.normalize("NFKD", str(text).casefold())
    return "".join(c for c in text if not unicodedata.combining(c))


def _words(text):
    return re.findall(r"\w+", _norm(text))


def _near_same(a, b, threshold=0.6):
    aa, bb = set(_words(a)), set(_words(b))
    return bool(aa and bb) and len(aa & bb) / len(aa | bb) >= threshold


def _note(x):
    return isinstance(x, str) and 8 <= len(x.strip()) <= 600


def _require(cond, code):
    if not cond:
        raise ValueError(code)


def load_bank():
    bank = json.loads((ROOT / BANK_PATH).read_text(encoding="utf-8"))
    _require(bank["schema"] == "SALY_P5_SITUATION_BANK_V1" and bank["effect_authority"] is False, "SIT_BANK_SCHEMA")
    ids = [s["id"] for s in bank["situations"]]
    _require(len(ids) == len(set(ids)) and all(s["kind"] in ("MOMENTO", "TRANSVERSAL") for s in bank["situations"]),
             "SIT_BANK_IDS")
    for row in bank["category_cliches"] + bank["brand_guard"]:
        re.compile(row["pattern"])
    return bank


def _by_id(bank):
    return {s["id"]: s for s in bank["situations"]}


def cliche_hits(text, bank):
    t = _norm(text)
    return [c["id"] for c in bank["category_cliches"] if re.search(c["pattern"], t)]


def brand_hits(text, bank):
    t = _norm(text)
    return [g["id"] for g in bank["brand_guard"] if re.search(g["pattern"], t)]


def accept_strategy_situation(response, bank):
    """Check the strategy's chosen situation; return the situation row."""
    for key in ("situation_id", "moment", "worker_today", "feeling"):
        _require(key in response, "SIT_STRATEGY_FIELDS:" + key)
    sit = _by_id(bank).get(response["situation_id"])
    _require(sit is not None, "SIT_STRATEGY_NOT_IN_BANK")
    _require(all(_note(response[k]) for k in ("moment", "worker_today", "feeling")), "SIT_STRATEGY_EMPTY")
    text = " ".join(str(response.get(k, "")) for k in ("central_idea", "audience_hypothesis", "moment", "worker_today"))
    hits = brand_hits(text, bank)
    _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    return sit


def accept_exploration_situations(response, bank):
    """Check the title pool and the two territories; return a short receipt."""
    by_id = _by_id(bank)
    pool = response.get("title_pool")
    _require(isinstance(pool, list) and len(pool) >= MIN_TITLES, "SIT_TITLE_POOL_SIZE")
    for row in pool:
        _require(isinstance(row, dict) and set(row) == {"title", "situation_id"}
                 and isinstance(row["title"], str) and 1 <= len(_words(row["title"])) <= MAX_TITLE_WORDS
                 and row["situation_id"] in by_id, "SIT_TITLE_INVALID")
        hits = brand_hits(row["title"], bank)
        _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    titles = [r["title"] for r in pool]
    _require(not any(_near_same(a, b) for i, a in enumerate(titles) for b in titles[i + 1:]), "SIT_TITLES_NOT_DISTINCT")
    _require(len({r["situation_id"] for r in pool}) >= MIN_TITLE_SITUATIONS, "SIT_TITLE_POOL_NARROW")
    ts = response.get("territories")
    _require(isinstance(ts, list) and len(ts) == 2, "SIT_TWO_TERRITORIES")
    levels = []
    for t in ts:
        for key in ("from_title", "situation_id", "level", "moment_shown", "person_visible", "focal_element", "concept"):
            _require(key in t, "SIT_TERRITORY_FIELDS:" + key)
        _require(t["from_title"] in titles, "SIT_TERRITORY_NOT_FROM_POOL")
        _require(next(r for r in pool if r["title"] == t["from_title"])["situation_id"] == t["situation_id"],
                 "SIT_TERRITORY_TITLE_SITUATION_DRIFT")
        _require(t["level"] in ALLOWED_IDEA_LEVELS, "SIT_IDEA_IS_METAPHOR")
        kind = by_id[t["situation_id"]]["kind"]
        _require((t["level"] == "SITUACION_CONCRETA") == (kind == "MOMENTO"), "SIT_LEVEL_KIND_MISMATCH")
        _require(_note(t["moment_shown"]), "SIT_MOMENT_EMPTY")
        _require(t["level"] != "SITUACION_CONCRETA" or t["person_visible"] is True, "SIT_CONCRETE_NEEDS_PERSON")
        hits = cliche_hits(t["focal_element"], bank)
        _require(not hits, "SIT_FOCAL_CLICHE:" + ",".join(hits))
        hits = brand_hits(" ".join(str(t.get(k, "")) for k in ("concept", "narrative", "moment_shown", "from_title")), bank)
        _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
        _require((t.get("composition_intent") or {}).get("family") != "BANDS", "SIT_SLIDE_FAMILY")
        _require(_note(t.get("image_adds")), "SIT_IMAGE_ADDS_EMPTY")
        _require(not any(_near_same(t["image_adds"], t[k]) for k in ("from_title", "moment_shown")),
                 "SIT_IMAGE_REPEATS_THE_PROBLEM")
        levels.append(LEVELS[t["level"]])
    _require(ts[0]["situation_id"] != ts[1]["situation_id"], "SIT_TERRITORIES_SAME_SITUATION")
    return {"situations": [t["situation_id"] for t in ts], "levels": levels,
            "pool_situations": sorted({r["situation_id"] for r in pool}), "titles": len(pool)}


def reference_level(concept, bank):
    """Level of an existing concept on the owner's scale, from what the code can check.

    A concept tied to a bank situation takes the level of its kind; otherwise it is a
    metaphor, with an object when its focus is a category cliché and abstract if not.
    """
    sid = concept.get("situation_id")
    if sid in _by_id(bank):
        return 1 if _by_id(bank)[sid]["kind"] == "MOMENTO" else 2
    return 3 if cliche_hits(concept.get("focal_element", ""), bank) else 4


def select_by_scale(territories, bank):
    """Selection tie-break by the owner's scale: the lowest level wins; ties keep order."""
    return min(territories, key=lambda t: reference_level(t, bank))


# --- Situation first (owner, 19/12/2026): the situation is chosen before the copy -----
# Strict order: SITUATION -> COPY -> LANGUAGE_REVIEW -> STRATEGY -> ... ; each stage
# starts only after the previous one is accepted. The copy and its reviewer receive
# the chosen situation, and the strategy keeps that same situation.
SITUATION_REQUEST = "SALY_P5_SITUATION_REQUEST_V1"
SITUATION_RESPONSE = "SALY_P5_SITUATION_RESPONSE_V1"
SITUATION_FIELDS = ["schema", "request_sha256", "situation_id", "moment", "worker_today", "feeling", "rationale",
                    "brief", "question"]
BRIEF_KEYS = ("objetivo", "publico", "tono", "mensaje")
SITUATION_ROLE = "NATIVE_GPT_CREATIVE_STRATEGIST"

SITUATION_FIRST = """Antes de que se escriba cualquier texto, elige UNA situación del banco (situation_bank) para este pedido. No inventes situaciones.
Devuelve situation_id, moment (qué acaba de pasarle, en una frase concreta), worker_today (qué hace hoy para resolverlo), feeling (qué siente) y rationale (por qué esta situación sirve al pedido).
Respeta el principio del producto: el adelanto es la billetera de emergencia para imprevistos no planificados; nunca cuotas, deudas, otro préstamo ni gastos planificados.
Completa brief con objetivo, publico, tono y mensaje. Cada uno lleva value (una frase corta) y quote: el trozo literal del pedido que lo dice, o null si el pedido no lo dice y lo completaste con la ficha. No presentes como pedido algo que asumiste.
question va en null. Solo si el pedido no deja entender qué comunicar, escribe ahí una única pregunta concreta y la pieza se detiene hasta la respuesta. Que falten objetivo, público o tono no es motivo para preguntar."""

COPY_FROM_SITUATION = """La situación ya fue elegida (situation). El titular nace de ese momento: nombra algo concreto de la situación (lo que pasó o lo que hace la persona), no un imprevisto genérico.
El cuerpo, la acción y la condición siguen las reglas del contrato del copy.
Poco texto: toda la pieza suma como máximo 30 palabras, la condición 12, y va en un máximo de 5 textos. El código las cuenta y rechaza el copy que se pasa. Si no entra, quita ideas, no letras."""

REVIEW_WITH_SITUATION = """La situación ya fue elegida (situation). Si el titular no nace de esa situación o la vuelve genérica, devuelve RETURN_TO_COPY con ese hallazgo."""

_STOP = set("para cuando antes despues desde hasta sobre entre donde porque aunque mientras tiene tienes".split())


def _stems(text):
    return {w[:5] for w in re.findall(r"[a-zñ]+", _norm(text)) if len(w) >= 4 and w not in _STOP}


def situation_packet(copy_request, bank, seal):
    p = copy_request["payload"]
    return seal({"schema": SITUATION_REQUEST, "role": SITUATION_ROLE, "instruction": SITUATION_FIRST,
                 "order": p["order"], "company": p.get("company"), "situation_bank": bank,
                 "response_fields": list(SITUATION_FIELDS), "effect_authority": False})


def accept_situation(packet, response, bank, seal):
    p = packet["payload"]
    _require(packet == seal(p) and p["schema"] == SITUATION_REQUEST and p["situation_bank"] == bank, "SIT_FIRST_PACKET")
    _require(isinstance(response, dict) and set(response) == set(SITUATION_FIELDS), "SIT_FIRST_FIELDS")
    _require(response["schema"] == SITUATION_RESPONSE and response["request_sha256"] == packet["sha256"], "SIT_FIRST_BINDING")
    _require(_note(response["rationale"]), "SIT_FIRST_RATIONALE")
    check_brief(p["order"]["objective"], response)
    return accept_strategy_situation(response, bank)


def check_brief(request_text, response):
    """What the request says is quoted from it; the rest is declared as assumed. A question needs an unclear message."""
    brief, question = response["brief"], response["question"]
    _require(isinstance(brief, dict) and set(brief) == set(BRIEF_KEYS), "SIT_BRIEF_FIELDS")
    for key, item in brief.items():
        _require(isinstance(item, dict) and set(item) == {"value", "quote"} and _note(item["value"]), "SIT_BRIEF_ITEM:" + key)
        _require(item["quote"] is None or (isinstance(item["quote"], str) and len(item["quote"].split()) > 0
                 and item["quote"].casefold() in request_text.casefold()), "SIT_BRIEF_QUOTE_NOT_IN_REQUEST:" + key)
    _require(question is None or (_note(question) and question.count("?") == 1), "SIT_BRIEF_QUESTION")
    _require(question is None or brief["mensaje"]["quote"] is None, "SIT_BRIEF_QUESTION_NOT_NEEDED")


def assumed(response):
    """The line shown to the person at the start: what the request did not say."""
    return {k: response["brief"][k]["value"] for k in BRIEF_KEYS if response["brief"][k]["quote"] is None}


def situation_context(response, bank, stage, seal):
    """Context handed to COPY, LANGUAGE_REVIEW and STRATEGY next to their own sealed request."""
    sit = _by_id(bank)[response["situation_id"]]
    note = {"COPY": COPY_FROM_SITUATION, "LANGUAGE_REVIEW": REVIEW_WITH_SITUATION,
            "STRATEGY": "Conserva la situación ya elegida (mismo situation_id); precisa momento, idea central y prioridad de textos."}[stage]
    return seal({"schema": "SALY_P5_SITUATION_CONTEXT_V1", "stage": stage, "instruction": note,
                 "situation": {k: response[k] for k in ("situation_id", "moment", "worker_today", "feeling")},
                 "brief": {k: response["brief"][k]["value"] for k in BRIEF_KEYS},
                 "bank_row": deepcopy_row(sit), "effect_authority": False})


def deepcopy_row(row):
    return json.loads(json.dumps(row))


def accept_headline_from_situation(headline, response, bank):
    """Code check: for a MOMENTO situation the headline must name something of that moment."""
    sit = _by_id(bank)[response["situation_id"]]
    if sit["kind"] != "MOMENTO":
        return []
    source = " ".join([response["moment"], response["worker_today"], sit["moment"], sit["today"], sit["name"]])
    shared = sorted(_stems(headline) & _stems(source))
    _require(bool(shared), "SIT_COPY_HEADLINE_NOT_FROM_SITUATION")
    hits = brand_hits(headline, bank)
    _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    return shared


# --- Shorter plan and plan judge (owner, 19/12/2026: the run took too long) ---------
# Measured on the owner's run 01: the plan and its judge wrote 84% of all output.
# The model may skip what code can copy exactly; code fills it before the normal
# controls run, so every control sees the same full answer as before.
JUDGE_COPY_RETURN_MAX = 2
CODE_FILLED = "Completado por código: faceta aprobada en forma compacta."

BLUEPRINT_COMPACT = """Para escribir menos: puedes omitir artistic_vision.territories (el código los copia tal cual de la Fase A) y, en direction_bindings, layer_excerpt cuando sea idéntico a source_excerpt (el código lo copia)."""

REVIEW_COMPACT = """Para escribir menos: en una faceta APLICA con status PASS devuelve solo id, status, layer_ids y evidence (una frase); el código completa los demás campos. Las facetas ADJUST, NOT_ASSESSABLE, INCIERTA, NO_APLICA o DIFERIDA van completas, como siempre.
Si una falla es del texto (titular, cuerpo, acción o condición) y no del plano, añade return_to = {"stage": "COPY", "criterion": "<VIS-…>", "facet": "<id>"} citando esa faceta ADJUST; el texto vuelve al copy. Sin return_to, las fallas vuelven al plano."""


def compact_context(stage, seal, cta_blocked_roles=()):
    cta = CTA_AND_LEGAL_LIME_BLOCKED if "lime" in cta_blocked_roles else CTA_AND_LEGAL
    note = {"ART_BLUEPRINT": BLUEPRINT_COMPACT + "\n" + cta + "\n" + AD_LAYOUT,
            "SPECIALIZED_REVIEW": REVIEW_COMPACT + "\n" + cta + "\n" + AD_LAYOUT_REVIEW}[stage]
    return seal({"schema": "SALY_P5_OUTPUT_COMPACTION_V1", "stage": stage, "instruction": note,
                 "effect_authority": False})


def expand_blueprint(response, exploration_response):
    """Fill what the plan may skip; anything else is left for the normal controls."""
    if not isinstance(response, dict):
        return response
    out = json.loads(json.dumps(response))
    vision = out.get("artistic_vision")
    if isinstance(vision, dict) and "territories" not in vision:
        vision["territories"] = [{k: t[k] for k in ("name", "approach", "benefit", "risk", "counterfactual")}
                                 for t in exploration_response["territories"]]
    for links in (out.get("direction_bindings") or {}).values():
        for link in links if isinstance(links, list) else []:
            if isinstance(link, dict) and "layer_excerpt" not in link and "source_excerpt" in link:
                link["layer_excerpt"] = link["source_excerpt"]
    return out


def expand_review(response):
    """Expand compact PASS facets; strip and return the judge's optional return_to."""
    if not isinstance(response, dict):
        return response, None
    out = json.loads(json.dumps(response))
    ret = out.pop("return_to", None)
    for facets in (out.get("criteria") or {}).values():
        for i, f in enumerate(facets if isinstance(facets, list) else []):
            if isinstance(f, dict) and set(f) == {"id", "status", "layer_ids", "evidence"} and f["status"] == "PASS":
                facets[i] = {"id": f["id"], "applicability": "APLICA", "phase": "BLUEPRINT",
                             "reason": CODE_FILLED, "trigger": CODE_FILLED,
                             "evidence_required": ["Plano y brief"], "status": "PASS",
                             "layer_ids": f["layer_ids"], "source_refs": ["brief"],
                             "evidence": f["evidence"], "action": "Conservar."}
    return out, ret


def check_judge_copy_return(ret, review_response, art_response):
    """The judge's return to the copy must cite a real ADJUST facet on a text layer."""
    _require(isinstance(ret, dict) and set(ret) == {"stage", "criterion", "facet"} and ret["stage"] == "COPY",
             "SIT_JUDGE_RETURN_FIELDS")
    facets = review_response["criteria"].get(ret["criterion"])
    _require(isinstance(facets, list), "SIT_JUDGE_RETURN_CRITERION")
    facet = next((f for f in facets if f.get("id") == ret["facet"]), None)
    _require(facet is not None and facet.get("status") == "ADJUST", "SIT_JUDGE_RETURN_NOT_ADJUST")
    text_layers = {l["id"] for l in art_response["layers"] if l.get("copy_keys")}
    _require(bool(set(facet["layer_ids"]) & text_layers), "SIT_JUDGE_RETURN_NOT_A_TEXT_LAYER")
    return facet


# --- CTA and legal (owner, 19/12/2026, run 03: the CTA got lost; the legal looked like the body) ---
# Brand direction (design tokens v0.4.9): CTA lime with navy text, or action green with white text.
# Owner, 21/12/2026: CTA variety, drawn button included (solid, accent or outline); text alone stays out (run 03).
CTA_BUTTON_MODES = ("FILLED", "ACCENT_FILLED", "OUTLINE")
CTA_AND_LEGAL = """La acción va como botón: cta_treatment FILLED (verde acción con texto blanco), OUTLINE (contorno y texto verde acción, sobre un fondo claro y legible) o ACCENT_FILLED (lima con texto navy), según la dirección de marca; nunca solo texto (EDITORIAL).
La condición legal (helper) va más chica que el cuerpo y sin más peso que el cuerpo: es la letra legal, no otro párrafo."""
# Once the campaign rules are approved, lime is blocked in the CTA: the instruction must not offer it.
CTA_AND_LEGAL_LIME_BLOCKED = CTA_AND_LEGAL.replace(
    ", OUTLINE (contorno", " u OUTLINE (contorno").replace(" o ACCENT_FILLED (lima con texto navy)", "").replace(
    "nunca solo texto (EDITORIAL)", "nunca en coral ni en lima, ni solo texto (EDITORIAL)")

# Owner, 22/12/2026: a real piece came back as a slide. These rules stop it on the plan, before any image is made.
AD_LAYOUT = """La pieza es un anuncio, no una diapositiva. El código rechaza el plano, antes de gastar en la imagen, si:
- la escena queda como franja o bloque aparte: el titular, el cuerpo o la acción debe ir sobre la escena o a su lado;
- logo, textos y botón van todos centrados en el mismo eje;
- el logo queda a menos de un cuarto de su alto del texto o botón más cercano;
- la escena no muestra lo que el territorio prometió en image_adds;
- algún texto fuera del titular pasa del 55 % del tamaño del titular: solo hay un dominante;
- el logo ocupa más del 15 % del ancho de la pieza: firma, no compite;
- la escena lleva ropa u objetos grandes en verde: compiten con el botón y el logo.
El texto sobre la foto se apoya en una zona tranquila de la propia escena, nunca en una franja blanca ni en un desvanecido a blanco."""
AD_LAYOUT_REVIEW = """Estos límites mandan sobre cualquier indicación de no contar palabras. Usa measured_load, lo que el código midió: palabras, textos, tamaños y ancho del logo. Primero di qué compite con el titular y qué se puede quitar; si algo se puede quitar sin perder la oferta o la condición, ADJUST en text_density o focal_competition. El tamaño del lienzo es un detalle de entrega: no lo pongas por delante de la carga ni de la competencia.
Si la escena solo ilustra el problema del titular, o la pieza se lee por bloques de arriba hacia abajo como una diapositiva, ADJUST en slide_pattern o text_image_relation con la capa y la acción.
La evidence nombra lo que este plano tiene: sus textos, su escena, sus medidas. Lo que cites entre « » debe estar en el plano o en el copy. El código rechaza una revisión que podría ser de otra pieza."""

IMAGE_QA_EXTRA = {
    "TEXT_LOAD": "Cuenta palabras y bloques de texto que se ven. ¿Son como máximo 30 palabras y 5 bloques, cada bloque en un solo tamaño? Escribe los dos números.",
    "ONE_DOMINANT": "¿Domina solo el titular? Nombra lo que compite con él: cifras, logo, botón, ropa u objetos del mismo verde, o un botón que toca a la persona.",
    "AD_NOT_SLIDE": "¿Se lee como un anuncio y no como una diapositiva: sin franjas blancas ni desvanecidos detrás del texto, sin cabezas cortadas, y con la escena y el texto trabajando juntos?",
    "ACTION_VISIBLE": "¿La acción se ve como botón con forma propia y se distingue del resto del texto?",
    "LEGAL_SECONDARY": "¿La condición legal se lee como letra legal: más chica y con menos peso que el cuerpo, sin competir con él?",
}


def check_cta_and_legal(art_response):
    """Code check on the plan: CTA is a button; the legal is smaller and not heavier than the body."""
    layers = {tuple(l.get("copy_keys") or []): l for l in art_response["layers"]}
    cta = next((l for l in art_response["layers"] if l.get("kind") == "cta"), None)
    _require(cta is not None, "SIT_CTA_LAYER_REQUIRED")
    _require((cta.get("cta_treatment") or {}).get("mode") in CTA_BUTTON_MODES, "SIT_CTA_MUST_BE_BUTTON")
    legal, body = layers.get(("helper",)), layers.get(("body",))
    if legal is not None and body is not None:
        _require(legal["text_layout"]["size_px"] < body["text_layout"]["size_px"]
                 and legal["font_weight"] <= body["font_weight"], "SIT_LEGAL_NOT_SECONDARY")
    return cta["cta_treatment"]["mode"]


SIDE_OVERLAP = 0.5   # share of a text or button that must sit on the scene, or run beside it
CENTER_TOLERANCE_PX = 22  # 2% of the canvas width
LOGO_CLEAR_SHARE = 0.25


def _span(a0, a1, b0, b1):
    return max(0, min(a1, b1) - max(a0, b0))


def _joined(box, scene):
    """The box sits on the scene, or runs beside it."""
    x, y, w, h = box
    sx, sy, sw, sh = scene
    across, down = _span(x, x + w, sx, sx + sw), _span(y, y + h, sy, sy + sh)
    return across * down >= SIDE_OVERLAP * w * h or (across == 0 and down >= SIDE_OVERLAP * h)


def _gap(a, b):
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    dx = max(bx - ax - aw, ax - bx - bw, 0)
    dy = max(by - ay - ah, ay - by - bh, 0)
    return (dx * dx + dy * dy) ** 0.5


# Owner, 22/12/2026: a loaded piece (37 words, 7 blocks, a figure as big as the headline) came back as PASS.
# These limits are ours, set below the two pieces the owner refused (37 and 43 words); no external rule fixes them.
WORDS_MAX = 30
HELPER_WORDS_MAX = 12
TEXTS_MAX = 5
SECOND_TEXT_MAX = 0.55
LOGO_WIDTH_MAX = 0.15
LOGO_RATIO = 1.6  # the official logo is about 1.6 times as wide as it is tall
GREEN_OBJECT = re.compile(r"\b(?:mandil|delantal|polo|blusa|camisa|camiseta|casaca|vestido|chompa|uniforme|pared|puerta|mantel|mochila)"
                          r"(?:\s+\w+){0,2}\s+verdes?\b", re.I)


def word_count(text):
    return sum(any(c.isalnum() for c in token) for token in text.split())


def check_text_load(copy):
    """Code count on the copy, before any art is made."""
    _require(len(copy) <= TEXTS_MAX, f"SIT_TOO_MANY_TEXTS:{len(copy)}/{TEXTS_MAX}")
    helper = word_count(copy.get("helper", ""))
    _require(helper <= HELPER_WORDS_MAX, f"SIT_LEGAL_TOO_LONG:{helper}/{HELPER_WORDS_MAX}")
    total = sum(word_count(t) for t in copy.values())
    _require(total <= WORDS_MAX, f"SIT_TOO_MANY_WORDS:{total}/{WORDS_MAX}")
    return total


def measured_load(art_response, copy=None, canvas_width=1080):
    """Numbers of the plan that its judge must read instead of guessing them."""
    texts = [l for l in art_response["layers"] if l["kind"] in ("text", "cta")]
    title = [l["text_layout"]["size_px"] for l in texts if set(l["copy_keys"]) & {"headline", "emphasis"}]
    other = [l["text_layout"]["size_px"] for l in texts if not set(l["copy_keys"]) & {"headline", "emphasis"}]
    logos = [min(l["box"][2], l["box"][3] * LOGO_RATIO) for l in art_response["layers"] if l["kind"] == "logo"]
    out = {"texts": len(texts), "headline_px": max(title), "second_text_share": round(max(other) / max(title), 2),
           "logo_width_share": round(max(logos, default=0) / canvas_width, 3)}
    if copy is not None:
        out.update(words=sum(word_count(t) for t in copy.values()), words_max=WORDS_MAX)
    return out


def check_ad_layout(art_response, territory, canvas_width=1080):
    """Code check on the plan: not a stacked slide, logo with air, and the scene shows what was promised."""
    layers = art_response["layers"]
    scenes = [l for l in layers if l["kind"] == "generated"]
    main = [l for l in layers if l["kind"] == "cta" or (l["kind"] == "text" and l.get("copy_keys") != ["helper"])]
    fixed = [l for l in layers if l["kind"] in ("text", "cta", "logo")]
    _require(not scenes or any(_joined(l["box"], s["box"]) for l in main for s in scenes), "SIT_SLIDE_STACKED_SCENE")

    def centered(layer):
        x, _, w, _ = layer["box"]
        align = (layer.get("text_layout") or {}).get("align", "center")
        return align == "center" and abs(x + w / 2 - canvas_width / 2) <= CENTER_TOLERANCE_PX
    _require(not all(centered(l) for l in fixed), "SIT_SLIDE_ALL_CENTERED")
    for logo in (l for l in fixed if l["kind"] == "logo"):
        near = min(_gap(logo["box"], l["box"]) for l in fixed if l["kind"] != "logo")
        _require(near >= LOGO_CLEAR_SHARE * logo["box"][3], "SIT_LOGO_CROWDED")
    load = measured_load(art_response)
    _require(load["second_text_share"] <= SECOND_TEXT_MAX, "SIT_TEXT_COMPETES_WITH_HEADLINE")
    _require(load["logo_width_share"] <= LOGO_WIDTH_MAX, "SIT_LOGO_COMPETES")
    _require(not any(GREEN_OBJECT.search(s["resource"]) for s in scenes), "SIT_SCENE_COMPETES_IN_GREEN")
    if scenes:
        promised = _stems(territory["image_adds"])
        shown = _stems(" ".join(s["resource"] for s in scenes))
        _require(len(promised & shown) >= min(2, len(promised)), "SIT_SCENE_LOST_THE_IDEA")


# Calibrated 22/12/2026 on three reviews: one written for its plan (1 of 38 rows below the share) and the same
# review placed on two other plans (12 and 15 of 38). A rubber stamp must not send a piece to the image.
REVIEW_ROW_SHARE = 0.2
REVIEW_FOREIGN_MAX = 0.25


def check_review_is_about_this_plan(review_response, art_response, copy):
    """Code check on the plan judge: its approvals quote and name this plan, not another one or one stock sentence."""
    plan = json.dumps([art_response, copy], ensure_ascii=False)
    passed = [r for rows in review_response["criteria"].values() for r in rows if r.get("status") == "PASS"]
    for row in passed:
        for quote in re.findall("«([^»]+)»", str(row.get("evidence"))):
            _require(json.dumps(quote, ensure_ascii=False)[1:-1] in plan, "SIT_REVIEW_QUOTES_ANOTHER_PIECE:" + quote[:60])
    named = _stems(json.dumps([art_response["layers"], art_response["direction"], art_response["concept"], copy],
                              ensure_ascii=False))
    foreign = 0
    for row in passed:
        words = _stems(str(row.get("evidence")))
        repeated = sum(r.get("evidence") == row.get("evidence") for r in passed) > 3
        foreign += repeated or len(words & named) < REVIEW_ROW_SHARE * max(1, len(words))
    _require(not passed or foreign <= REVIEW_FOREIGN_MAX * len(passed), "SIT_REVIEW_NOT_ABOUT_THIS_PLAN")
