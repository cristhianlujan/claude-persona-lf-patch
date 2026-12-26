"""SALY P5 candidate: ideas that start from a validated situation, not from a metaphor.

Opt-in module, not wired into the chain yet. It gives the strategist and the art
director (Fase A) a bank of situations validated by the owner, and checks their
answers with code:

- Strategy must pick one situation of the bank and say the moment, what the person
  does today and what they feel.
- Fase A writes many short titles first, each tied to a situation, and only then
  develops two territories. When the strategy already fixed the situation, both show
  that one in two different scenes; otherwise from two situations (research on LLM idea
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
# What the photo adds must be something to look at; these openings name an abstraction instead.
NOT_VISIBLE = re.compile(r"\s*(?:(?:muestra|transmite|comunica|aporta)\s+)?(?:la|una|el|un)\s+(?:posibilidad|consecuencia|sensaci[oó]n|idea|"
                         r"tranquilidad|confianza|soluci[oó]n|oportunidad|seguridad|alivio)\b[^:]*$", re.I)

STRATEGY_SITUATION = """Antes de definir qué comunicar, elige UNA situación del banco de situaciones validado (situation_bank). No inventes situaciones fuera del banco.
Devuelve situation_id, moment (qué acaba de pasarle a la persona, en una frase concreta), worker_today (qué hace hoy para resolverlo) y feeling (qué siente en ese momento).
La idea central nace de esa situación: el imprevisto del momento, que pasa de la noche a la mañana, es un monto chico y hay que resolverlo ya.
Respeta el principio del producto: el adelanto es la billetera de emergencia para imprevistos no planificados. Nunca sugieras usarlo para cuotas, deudas, otro préstamo ni gastos planificados."""

EXPLORATION_SITUATION = """Primero escribe title_pool: al menos 8 títulos cortos (máximo 10 palabras), cada uno con el situation_id del banco del que nace. Haz que los títulos sean realmente distintos entre sí. No desarrolles todavía.
Después desarrolla exactamente dos territorios a partir de dos títulos distintos del pool, los dos de la situación que ya eligió la estrategia. Son dos escenas distintas de ese mismo momento: cambian lo que se ve, el foco y lo que aporta la imagen. El código rechaza el territorio de otra situación y el que repite la escena del otro. Cada territorio declara from_title, situation_id, level, moment_shown (qué se ve que acaba de pasar) y person_visible.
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


def accept_exploration_situations(response, bank, chosen_id=None):
    """Check the title pool and the two territories; return a short receipt.

    chosen_id is the situation the strategy fixed: both territories must show it, in two different scenes.
    """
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
    _require(chosen_id is not None or len({r["situation_id"] for r in pool}) >= MIN_TITLE_SITUATIONS, "SIT_TITLE_POOL_NARROW")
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
        _require(not NOT_VISIBLE.match(t["image_adds"]), "SIT_IMAGE_ADDS_NOT_VISIBLE")
        _require(not any(_near_same(t["image_adds"], t[k]) for k in ("from_title", "moment_shown")),
                 "SIT_IMAGE_REPEATS_THE_PROBLEM")
        levels.append(LEVELS[t["level"]])
    if chosen_id is None:
        _require(ts[0]["situation_id"] != ts[1]["situation_id"], "SIT_TERRITORIES_SAME_SITUATION")
    else:
        _require(all(t["situation_id"] == chosen_id for t in ts), "SIT_TERRITORY_CHANGES_THE_SITUATION")
        _require(ts[0]["from_title"] != ts[1]["from_title"]
                 and not any(_near_same(ts[0][k], ts[1][k]) for k in ("focal_element", "image_adds")),
                 "SIT_TERRITORIES_SAME_SCENE")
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

HELPER_WORDS_MAX = 12

SITUATION_FIRST = """Antes de que se escriba cualquier texto, elige UNA situación del banco (situation_bank) para este pedido. No inventes situaciones.
Devuelve situation_id, moment (qué acaba de pasarle, en una frase concreta), worker_today (qué hace hoy para resolverlo), feeling (qué siente) y rationale (por qué esta situación sirve al pedido).
Respeta el principio del producto: el adelanto es la billetera de emergencia para imprevistos no planificados; nunca cuotas, deudas, otro préstamo ni gastos planificados.
Completa brief con objetivo, publico, tono y mensaje. Cada uno lleva value (una frase corta) y quote: el trozo literal del pedido que lo dice, o null si el pedido no lo dice y lo completaste con la ficha. No presentes como pedido algo que asumiste.
En objetivo escribe la conducta esperada: qué hará la persona después de ver la pieza y cuándo (por ejemplo, preguntar en su empresa, guardar la publicación o recordarlo cuando le pase), y dónde la hará. «Dar a conocer» o «generar confianza» no dicen qué hará. Mira en la ficha si SALY ya se lanzó: si todavía no, la conducta es algo que hoy se puede hacer sin tener una cuenta.
question va en null. Solo si el pedido no deja entender qué comunicar, escribe ahí una única pregunta concreta y la pieza se detiene hasta la respuesta. Que falten objetivo, público o tono no es motivo para preguntar."""

COPY_FROM_SITUATION = """La situación ya fue elegida (situation). El titular nace de ese momento: nombra algo concreto de la situación (lo que pasó o lo que hace la persona), no un imprevisto genérico.
El cuerpo, la acción y la condición siguen las reglas del contrato del copy.
Poco texto: toda la pieza suma como máximo 30 palabras, la condición 12, y va en un máximo de 5 textos. El código las cuenta y rechaza el copy que se pasa. Si no entra, quita ideas, no letras."""

# Owner, 22/12/2026: on Instagram and Facebook the piece carries a short condition and the post copy the full one.
# A medium without a post copy keeps the full condition inside the piece.
LEGAL_FULL = "Para trabajadores de empresas con convenio con SALY. Sujeto a disponibilidad."
HELPER_WORDS_FEED = 8
INSIDE_MEDIA = re.compile(r"\b(?:afiches?|volantes?|impres[oa]s?|flyers?|dipticos?|tripticos?|roll.?up|banner|boleta|"
                          r"whatsapp|historias?|stor(?:y|ies)|reels?|tiktok|correo|email)\b")
LEGAL_NOTE = {
    "SHORT_AND_POST": f"La pieza sale en una publicación de Instagram o Facebook. En la pieza la condición va corta, máximo {HELPER_WORDS_FEED} "
                      "palabras, y nombra el convenio y la disponibilidad; por ejemplo: «Si tu empresa tiene convenio. Sujeto a disponibilidad.» "
                      "Dice quién puede usarlo con palabras del trabajador. El código pone la condición completa al inicio del copy de la publicación.",
    "INSIDE": f"Este medio no lleva copy junto a la pieza: la condición completa va dentro, en máximo {HELPER_WORDS_MAX} palabras."}


# UX review, 22/12/2026: «Revisa tu disponible» asked for something nobody can do yet, and the button drawn on a post
# cannot be touched. The profile says whether SALY is out; until then the action asks for something possible today.
NOT_LAUNCHED = re.compile(r"\bsaly\b.{0,20}\bno (?:se )?ha (?:sido )?lanza", re.I)
LAUNCH_PIECE = re.compile(r"\b(?:lanzamiento|ya (?:se )?(?:lanzo|esta disponible))\b")
NEEDS_ACCOUNT = re.compile(r"\b(?:descarga|instala|abre|entra|ingresa|inicia|registrate|afiliate|activa|retira|cobra|pide|solicita|"
                           r"adelanta|saca|usa|recibe)\b|\b(?:disponible|saldo|app|cuenta)\b")
ACTION_BEFORE_LAUNCH = ("SALY todavía no se lanza y el botón dibujado en una publicación no se puede tocar: la acción pide algo que el trabajador "
                        "puede hacer hoy y dice dónde, por ejemplo «Pregunta en tu empresa». No pidas revisar el disponible, abrir o descargar "
                        "la app, registrarse, retirar ni pedir el adelanto, y no digas que ya se puede usar.")


def before_launch(company, request_text):
    """True while the company profile says SALY is not out, unless the request is the launch piece itself."""
    rows = [r["statement"] for f in ((company or {}).get("profile") or {}).get("fields", {}).values() for r in f]
    return any(NOT_LAUNCHED.search(_norm(t)) for t in rows) and not LAUNCH_PIECE.search(_norm(request_text))


def check_action_is_possible(copy, company, request_text):
    """Code check on the copy: before the launch the action cannot need an account or the app."""
    action = _norm(copy.get("cta", ""))
    _require(not before_launch(company, request_text) or "empresa" in action or not NEEDS_ACCOUNT.search(action),
             "SIT_ACTION_NOT_POSSIBLE_YET")


def legal_placement(request_text):
    """Where the condition goes, from the medium the request names; without one, the piece is a feed post."""
    return "INSIDE" if INSIDE_MEDIA.search(_norm(request_text)) else "SHORT_AND_POST"


def post_copy(request_text, copy):
    """Text for the post, made only of approved texts, with the full condition first so the cut never hides it."""
    if legal_placement(request_text) == "INSIDE":
        return None
    return "\n\n".join([LEGAL_FULL, *(copy[k] for k in ("headline", "emphasis", "body", "cta") if copy.get(k))])


REVIEW_WITH_SITUATION = """La situación ya fue elegida (situation). Si el titular no nace de esa situación o la vuelve genérica, devuelve RETURN_TO_COPY con ese hallazgo."""

_STOP = set("para cuando antes despues desde hasta sobre entre donde porque aunque mientras tiene tienes".split())


def _stems(text):
    return {w[:5] for w in re.findall(r"[a-zñ]+", _norm(text)) if len(w) >= 4 and w not in _STOP}


def campaign_requirements(bank, situation_id, moment=None, internal=False):
    """Resolve the editorial policy of the bank sealed with this run."""
    policy = bank["campaign_brief"]
    row = _by_id(bank)[situation_id]
    if moment is None and not internal:
        moment = policy["default_market_moment"]
    selected = {}
    for rule in policy["rules"]:
        if (rule["moment"] == moment and row["kind"] == rule["kind"]
                and not row.get("sensitive", False)):
            _require(rule["id"] not in selected and rule["expected"].strip(), "SIT_POLICY_RULE")
            selected[rule["id"]] = rule
    return selected


def campaign_brief(response, bank, moment=None, internal=False):
    chosen = deepcopy_row(response)
    rules = campaign_requirements(bank, chosen["situation_id"], moment, internal)
    if rules:
        tone = chosen["brief"]["tono"]
        tone["value"] = " ".join([tone["value"]] + [r["expected"] for r in rules.values()])
    return chosen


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


def situation_context(response, bank, stage, seal, request_text, company=None):
    """Context handed to COPY, LANGUAGE_REVIEW and STRATEGY next to their own sealed request."""
    sit = _by_id(bank)[response["situation_id"]]
    note = {"COPY": COPY_FROM_SITUATION, "LANGUAGE_REVIEW": REVIEW_WITH_SITUATION,
            "STRATEGY": "Conserva la situación ya elegida (mismo situation_id); precisa momento, idea central y prioridad de textos. En success_signal escribe algo que se pueda contar y que muestre la conducta del objetivo (guardados, toques al botón, preguntas a la empresa); si falta el dato para fijar una meta, dilo y no inventes un número."}[stage]
    if stage != "STRATEGY":
        note += "\n" + LEGAL_NOTE[legal_placement(request_text)]
        if before_launch(company, request_text):
            note += "\n" + ACTION_BEFORE_LAUNCH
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
- la escena lleva ropa u objetos grandes en verde, del tono que sea, o en coral: compiten con el botón y el logo;
- un texto, botón o logo queda a menos del 4 % del ancho del lienzo de cualquier borde (43 px en 1080);
- el titular mide menos del 6,5 % del ancho del lienzo (70 px en 1080) o algún texto menos del 2,6 % (28 px en 1080): en un celular se vería de menos de 10 px;
- los textos y el botón suman más del 35 % del área del lienzo;
- un texto no cabe en su caja con su tamaño e interlínea;
- titular, apoyo, botón y condición no comparten un mismo borde, izquierdo, derecho o eje central, con 8 px de tolerancia; queda fuera de esa regla lo que va al lado de otro en la misma fila;
- hay menos de 24 px entre dos textos seguidos, o el apoyo queda más lejos del titular que el botón del apoyo: el espacio crece entre grupos y no dentro de ellos;
- una decisión de advertising_facets habla de cosas que este plano no tiene.
Decide las proporciones mirando el lienzo completo, no caja por caja: qué parte ocupan la escena, los textos y el espacio libre, y cómo se reparten arriba, al centro y abajo.
El texto sobre la foto se apoya en una zona tranquila de la propia escena, nunca en una franja blanca ni en un desvanecido a blanco."""
AD_LAYOUT_REVIEW = """Estos límites mandan sobre cualquier indicación de no contar palabras. Usa measured_load, lo que el código midió: palabras, textos, tamaños, ancho del logo y, en proportion, cuánto del lienzo ocupa cada bloque.
Juzga la proporción sobre todo el lienzo: escena frente a textos, reparto arriba, al centro y abajo, márgenes, y espacio que sobra o falta. Un bloque chico para su función, o una zona vacía que no ayuda a leer, es ADJUST con la capa y la medida. En focal_competition escribe el número text_area_pct y en mobile_legibility el número smallest_text_phone_px; el código rechaza la revisión que no los trae. Primero di qué compite con el titular y qué se puede quitar; si algo se puede quitar sin perder la oferta o la condición, ADJUST en text_density o focal_competition. El tamaño del lienzo es un detalle de entrega: no lo pongas por delante de la carga ni de la competencia.
Si la escena solo ilustra el problema del titular, o la pieza se lee por bloques de arriba hacia abajo como una diapositiva, ADJUST en slide_pattern o text_image_relation con la capa y la acción.
La evidence nombra lo que este plano tiene: sus textos, su escena, sus medidas. Lo que cites entre « » debe estar en el plano o en el copy. El código rechaza una revisión que podría ser de otra pieza."""

IMAGE_QA_EXTRA = {
    "TEXT_LOAD": "Cuenta palabras y bloques de texto que se ven. ¿Son como máximo 30 palabras y 5 bloques, cada bloque en un solo tamaño? Escribe los dos números.",
    "ONE_DOMINANT": "¿Domina solo el titular? Nombra lo que compite con él: cifras, logo, botón, ropa u objetos del mismo verde, o un botón que toca a la persona.",
    "AD_NOT_SLIDE": "¿Se lee como un anuncio y no como una diapositiva: sin franjas blancas ni desvanecidos detrás del texto, sin cabezas cortadas, y con la escena y el texto trabajando juntos?",
    "ACTION_VISIBLE": "¿La acción se ve como botón con forma propia y se distingue del resto del texto?",
    "LEGAL_SECONDARY": "¿La condición legal se lee como letra legal: más chica y con menos peso que el cuerpo, sin competir con él?",
    # First two real images of the gas piece, 22/12/2026: these four defects passed the review.
    "LOGO_FAITHFUL": "Pon la zona del logo, ampliada, al lado del logo oficial. ¿Coinciden el grosor de las letras, la separación entre ellas y el ancho y la curva de la sonrisa? Que se parezca no basta: un logo redibujado es un defecto.",
    "TYPE_AND_EDGE": "¿Todos los textos usan la misma familia de letra pedida, y cada línea se apoya en el borde que fijó el plano? Nombra la línea que empieza o termina en otro borde.",
    "STORY_VISIBLE": "Tapa los textos: ¿qué objeto o gesto muestra que el problema del titular ocurrió y se resolvió? Destápalos: ¿alguien preguntaría para qué necesita el producto si en la foto ya está todo bien? ¿Alguna frase del titular dice que sigue pasando algo que en la foto ya se resolvió?",
    "REAL_SCALE": "¿Los tamaños y la física son creíbles entre sí: lo que se sirvió cabe en su recipiente, las manos agarran de verdad, nada flota ni se funde con otra cosa?",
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
TEXTS_MAX = 5
SECOND_TEXT_MAX = 0.55
LOGO_WIDTH_MAX = 0.15
LOGO_RATIO = 1.6  # the official logo is about 1.6 times as wide as it is tall
_OBJECT = (r"\b(?:mandil|delantal|polo|blusa|camisa|camiseta|casaca|vestido|chompa|uniforme|pared|puerta|mantel|mochila)"
           r"(?:\s+\w+){0,2}\s+")
GREEN_OBJECT = re.compile(_OBJECT + r"(?:verdes?|esmeraldas?|jade|lima)\b", re.I)
CORAL_OBJECT = re.compile(_OBJECT + r"coral(?:es)?\b", re.I)  # the campaign rule caps coral at 10% of the piece
# Shares of the canvas, so they hold on any format. Ours too, calibrated on the owner's comments and the plans at hand.
MARGIN_MIN = 0.04
HEADLINE_MIN = 0.065
TEXT_MIN = 0.0255  # 28 px on 1080: about 10 px on a phone
TEXT_AREA_MAX = 0.35
PHONE_WIDTH = 390
CHAR_WIDTH = 0.5  # Inter averages half its size per character; measured on two bold headlines
FACET_SHARE = 0.3  # words of a decision found in its plan: 0.67 or more in its own, up to 0.25 when copied from another


def word_count(text):
    return sum(any(c.isalnum() for c in token) for token in text.split())


def check_text_load(copy, request_text=None):
    """Code count on the copy, before any art is made."""
    _require(len(copy) <= TEXTS_MAX, f"SIT_TOO_MANY_TEXTS:{len(copy)}/{TEXTS_MAX}")
    helper = word_count(copy.get("helper", ""))
    short = request_text is not None and legal_placement(request_text) == "SHORT_AND_POST"
    limit = HELPER_WORDS_FEED if short else HELPER_WORDS_MAX
    _require(helper <= limit, f"SIT_LEGAL_TOO_LONG:{helper}/{limit}")
    total = sum(word_count(t) for t in copy.values())
    _require(total <= WORDS_MAX, f"SIT_TOO_MANY_WORDS:{total}/{WORDS_MAX}")
    return total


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


def _lines(text, layer):
    """Lines the text needs in its box, with the average width of Inter."""
    layout = layer["text_layout"]
    room = layer["box"][2] - 2 * ((layer.get("cta_treatment") or {}).get("padding_x_px") or 0)
    char = layout["size_px"] * CHAR_WIDTH + layout["tracking_px"]
    lines, used = 1, 0
    for word in text.split():
        size = len(word) * char
        if size > room:
            return None
        if used and used + char + size > room:
            lines, used = lines + 1, size
        else:
            used += size + (char if used else 0)
    return lines if lines == 1 or layout["wrap"] else None


def measured_proportion(art_response, canvas=(1080, 1350)):
    """How the whole canvas is shared out, so nobody judges the proportion block by block."""
    width, height = canvas
    fixed = [l for l in art_response["layers"] if l["kind"] in ("text", "cta", "logo")]
    words = [l for l in fixed if l["kind"] != "logo"]
    boxes, scenes = [l["box"] for l in fixed], [l["box"] for l in art_response["layers"] if l["kind"] == "generated"]
    thirds = [(name, round(height * i / 3), round(height * (i + 1) / 3)) for i, name in enumerate(("top", "middle", "bottom"))]
    return {"canvas": list(canvas),
            "scene_pct": _pct(_covered(scenes, 0, 0, width, height), width * height),
            "text_area_pct": _pct(_covered([l["box"] for l in words], 0, 0, width, height), width * height),
            "blocks_by_third_pct": {n: _pct(_covered(boxes, 0, a, width, b), width * (b - a)) for n, a, b in thirds},
            "smallest_margin_pct": _pct(min(min(x, y, width - x - w, height - y - h) for x, y, w, h in boxes), width),
            "smallest_text_phone_px": round(min(l["text_layout"]["size_px"] for l in words) * PHONE_WIDTH / width, 1),
            "blocks": {l["id"]: {"width_pct": _pct(l["box"][2], width), "height_pct": _pct(l["box"][3], height),
                                 "area_pct": _pct(l["box"][2] * l["box"][3], width * height),
                                 **({"text_pct_of_width": _pct(l["text_layout"]["size_px"], width)} if l["kind"] != "logo" else {})}
                       for l in fixed}}


def check_proportion(art_response, copy, canvas=(1080, 1350)):
    """Code check on the plan: margins, sizes and text area against the canvas, and every text fits its box."""
    width, height = canvas
    seen = measured_proportion(art_response, canvas)
    words = [l for l in art_response["layers"] if l["kind"] in ("text", "cta")]
    for l in art_response["layers"]:
        if l["kind"] in ("text", "cta", "logo"):
            x, y, w, h = l["box"]
            _require(min(x, y, width - x - w, height - y - h) >= MARGIN_MIN * width, "SIT_TOO_CLOSE_TO_THE_EDGE:" + l["id"])
    title = max(l["text_layout"]["size_px"] for l in words if set(l["copy_keys"]) & {"headline", "emphasis"})
    _require(title >= HEADLINE_MIN * width, "SIT_HEADLINE_SMALL_FOR_CANVAS")
    for l in words:
        _require(l["text_layout"]["size_px"] >= TEXT_MIN * width, "SIT_TEXT_SMALL_ON_PHONE:" + l["id"])
        lines = _lines(" ".join(copy[k] for k in l["copy_keys"]), l)
        _require(lines is not None and lines * l["text_layout"]["line_height_px"] <= l["box"][3],
                 "SIT_TEXT_DOES_NOT_FIT:" + l["id"])
    _require(seen["text_area_pct"] <= 100 * TEXT_AREA_MAX, "SIT_TEXT_FILLS_THE_CANVAS")


# UI review, 22/12/2026: in the second real image three texts leaned on the right edge and one on the left, 21 px from the
# headline and 32 px from the button. Which edge is used stays free; the tolerance and the gap are ours, not a norm.
EDGE_TOLERANCE = 0.0075   # share of the width: 8 px on 1080
TEXT_GAP_MIN = 0.0222     # 24 px on 1080
APART = 0.08              # share of the height from which two texts are separate groups on purpose
ACTION_KEYS = ("cta", "helper")
EDGES = {"left": lambda b: b[0], "center": lambda b: b[0] + b[2] / 2, "right": lambda b: b[0] + b[2]}


def _rows(items):
    """Texts from top to bottom; what runs beside the first text of a row does not count."""
    rows = []
    for item in sorted(items, key=lambda i: (i["box"][1], i["box"][0])):
        b = item["box"]
        beside = next((i for i, r in enumerate(rows) if _span(b[1], b[1] + b[3], r["box"][1], r["box"][1] + r["box"][3])
                       >= SIDE_OVERLAP * min(b[3], r["box"][3])), None)
        if beside is None:
            rows.append(item)
        elif b[0] < rows[beside]["box"][0]:
            rows[beside] = item
    return rows


def check_edge_and_gaps(items, canvas=(1080, 1350)):
    """Code check: one edge for the stacked texts, and space that grows between groups, not inside them.

    items: {"key", "box", "align"}; align None when the edge the text leans on is not decided yet.
    """
    width, height = canvas
    rows = _rows(items)
    shared = [e for e, at in EDGES.items() if all(r["align"] in (None, e) for r in rows)
              and max(at(r["box"]) for r in rows) - min(at(r["box"]) for r in rows) <= EDGE_TOLERANCE * width]
    _require(bool(shared), "SIT_TEXTS_WITHOUT_ONE_EDGE")
    inside, to_action = [], None
    for a, b in zip(rows, rows[1:]):
        gap = b["box"][1] - a["box"][1] - a["box"][3]
        if {a["key"], b["key"]} == {"headline", "emphasis"}:
            continue  # one title in two parts
        _require(gap >= TEXT_GAP_MIN * width, f"SIT_TEXTS_TOO_CLOSE:{a['key']}:{b['key']}")
        if a["key"] not in ACTION_KEYS and b["key"] not in ACTION_KEYS and gap <= APART * height:
            inside.append(gap)
        elif a["key"] not in ACTION_KEYS and b["key"] == "cta":
            to_action = gap
    _require(not inside or to_action is None or max(inside) <= to_action, "SIT_GAPS_BREAK_THE_GROUPS")
    return shared


def check_text_edge(art_response, canvas=(1080, 1350)):
    return check_edge_and_gaps([{"key": l["copy_keys"][0], "box": l["box"],
                                 "align": None if l["kind"] == "cta" else l["text_layout"]["align"]}
                                for l in art_response["layers"] if l["kind"] in ("text", "cta")], canvas)


def check_decisions_are_about_this_plan(art_response, copy):
    """Code check: an advertising decision copied from another piece names things this plan does not have."""
    plan = _stems(json.dumps([art_response["layers"], art_response["direction"], art_response["concept"], copy],
                             ensure_ascii=False))
    for name, row in art_response["advertising_facets"].items():
        words = _stems(row["decision"]) if row["status"] == "APLICA" else set()
        _require(not words or len(words & plan) >= FACET_SHARE * len(words), "SIT_DECISION_OF_ANOTHER_PIECE:" + name)


def check_review_reads_the_measures(review_response, art_response, canvas=(1080, 1350)):
    """Code check on the plan judge: it writes the two measures of this plan it had to look at."""
    seen = measured_proportion(art_response, canvas)
    for question, key in (("focal_competition", "text_area_pct"), ("mobile_legibility", "smallest_text_phone_px")):
        numbers = re.findall(r"\d+(?:[.,]\d+)?", str(review_response["composition_review"][question].get("evidence")))
        _require(any(float(n.replace(",", ".")) == seen[key] for n in numbers), f"SIT_REVIEW_WITHOUT_MEASURE:{question}:{key}")


def measured_load(art_response, copy=None, canvas_width=1080):
    """Numbers of the plan that its judge must read instead of guessing them."""
    texts = [l for l in art_response["layers"] if l["kind"] in ("text", "cta")]
    title = [l["text_layout"]["size_px"] for l in texts if set(l["copy_keys"]) & {"headline", "emphasis"}]
    other = [l["text_layout"]["size_px"] for l in texts if not set(l["copy_keys"]) & {"headline", "emphasis"}]
    logos = [min(l["box"][2], l["box"][3] * LOGO_RATIO) for l in art_response["layers"] if l["kind"] == "logo"]
    out = {"texts": len(texts), "headline_px": max(title), "second_text_share": round(max(other) / max(title), 2),
           "logo_width_share": round(max(logos, default=0) / canvas_width, 3)}
    if copy is not None:
        out.update(words=sum(word_count(t) for t in copy.values()), words_max=WORDS_MAX,
                   proportion=measured_proportion(art_response))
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
    _require(not any(CORAL_OBJECT.search(s["resource"]) for s in scenes), "SIT_SCENE_COMPETES_IN_CORAL")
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
