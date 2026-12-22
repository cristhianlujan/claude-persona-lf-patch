#!/usr/bin/env python3
"""SALY P5 guide for ChatGPT: the owner writes one phrase and GPT reads these files from main.

A chat that reads the repository through its GitHub connection cannot run the P5 library, so the
guide carries what the library would hand to each role: instructions, company profile, identity,
situation bank, art knowledge and judges. Every datum is copied from the real stage requests
(`packets`), never retyped. The long instructions written for the code have a short text for the chat in
saly_p5_chat_text_v1, pinned to the digest of the instruction it stands for: if the chain changes one, the
build stops until its text is reviewed. `check` fails if the committed files are out of date.

The chain only builds a later request after the earlier answers, so the walk uses the synthetic
answers of the chain's own tests. Fields that depend on those answers are listed in DYNAMIC and
never copied; a field that is in neither list stops the build.

  python3 scripts/saly_p5_chat_guide_v1.py write | check
"""
from copy import deepcopy
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import saly_p5_chain_v1 as chain  # noqa: E402
import saly_p5_image_check_v1 as image_check  # noqa: E402
from saly_p5_chat_text_v1 import chat_text  # noqa: E402

FOLDER = "docs/saly_p5/chatgpt/"
FILES = ("guia_1_textos.md", "guia_2_arte.md", "guia_3_imagen.md")
LOGO = "assets/saly/logo_primary_transparent_asset9.png"
LOGO_OUTLINE = "sandbox_runs/saly_v04_final/saly_p5_logo_outline_v1.json"
# ChatGPT redrew the logo in the first two real images, 22/12/2026. It can read text and run code, so the guide
# carries the outline of the official file and the few lines that place it.
LOGO_CODE = '''from PIL import Image, ImageDraw

def cerrar(entrada, salida, caja):
    """caja = [x, y, ancho] del logo en el plano de 1080 x 1350."""
    pieza = Image.open(entrada).convert("RGB")
    if abs(pieza.width / pieza.height - 0.8) > 0.01:
        raise ValueError(f"No es 4:5, mide {pieza.size}. No la recortes ni la estires: genera otra en 4:5.")
    k = max(1080 / pieza.width, 1350 / pieza.height)
    pieza = pieza.resize((round(pieza.width * k), round(pieza.height * k)), Image.LANCZOS)
    x0, y0 = (pieza.width - 1080) // 2, (pieza.height - 1350) // 2
    pieza = pieza.crop((x0, y0, x0 + 1080, y0 + 1350))
    ancho, alto = TAMANO
    s = 4 * caja[2] / ancho
    logo = Image.new("RGBA", (round(ancho * s), round(alto * s)), (0, 0, 0, 0))
    lapiz = ImageDraw.Draw(logo)
    for color, hueco, puntos in PARTES:
        xy = [tuple(float(v) * s for v in p.split(",")) for p in puntos.split()]
        lapiz.polygon(xy, fill=(0, 0, 0, 0) if hueco else color)
    logo = logo.resize((caja[2], round(caja[2] * alto / ancho)), Image.LANCZOS)
    pieza.paste(logo, (caja[0], caja[1]), logo)
    pieza.save(salida)'''


def logo_code():
    """The outline of the official logo and the code that puts it on the piece, as text."""
    d = json.loads((ROOT / LOGO_OUTLINE).read_text(encoding="utf-8"))
    parts = "\n".join(f"    ({p['color']!r}, {p['hole']}, {p['points']!r})," for p in d["parts"])
    return f"TAMANO = ({d['size'][0]}, {d['size'][1]})\nPARTES = [\n{parts}\n]\n\n{LOGO_CODE}"
PRICE = "PIEZA_DE_PRECIO"
STAGES = ("SITUATION", "IDEA", "COPY", "LANGUAGE_REVIEW", "STRATEGY", "ART_EXPLORATION_V3", "ART_SELECTION_V3",
          "LAYOUT_STUDY", "ART_BLUEPRINT", "COLD_READ", "SPECIALIZED_REVIEW")
# Request fields the guide carries, and those that belong to one run or only bind it.
STATIC = {"instruction", "slots", "kinds", "verdicts", "response_fields", "company", "situation_bank", "identity",
          "knowledge", "anti_pattern_ai", "advertising_direction", "atlas_dimensions", "atlas_always_pertinent",
          "composition_policy", "territory_fields", "criteria", "direction_fields", "layer_fields", "text_layout_fields",
          "layer_kinds", "cta_treatment_contract", "composition_questions", "specialization", "box_keys", "option_fields", "min_options", "max_options", "idea_fields", "headline_fields"}
DYNAMIC = {"schema", "role", "brand", "channel", "dimensions", "canvas", "order", "effect_authority", "promise", "copy",
           "findings", "claims_source_check", "brief", "art_direction", "strategy", "exploration", "concept_decision",
           "artistic_vision_fields", "producer_projection_contract", "skill_accounting_contract", "phase",
           "blueprint_sha256", "message_priority", "medium", "concept", "direction", "backdrop_role", "layers", "lenses",
           "attempt_context", "required_current_criteria", "future_facet_criteria", "facet_fields", "source_refs",
           "declared_source_use", "composition_check", "composition_plan", "territory", "recent_layouts", "layout_decision",
           "situation", "bank_row", "recent_ideas",
           "piece", "separate_context_requested", "separate_context_attested"}
TRAIT_NAMES = {"focus_at": "foco", "text_at": "textos", "headline_shape": "titular en", "edge": "apoyo en borde", "order": "orden",
               "groups": "grupos de texto:", "family": "tipo"}
BINDING = {"schema", "request_sha256"}
CHAT_STAGES = {"COPY", "LANGUAGE_REVIEW", "STRATEGY", "ART_EXPLORATION_V3", "ART_SELECTION_V3", "ART_BLUEPRINT", "SPECIALIZED_REVIEW"}


def packets():
    """Every stage request of one official situations run of a pricing piece."""
    import saly_p5_executor_v1 as executor
    from test_saly_p5_chain_v1 import P5RunTest
    answers, _ = P5RunTest("test_request_is_the_only_input").situation_fixture()
    shown = chain.official_order("Pieza", piece_kind=PRICE)[0]["commercial_context"]["commission_display"]
    for stage in ("COPY", "LANGUAGE_REVIEW"):
        answers[stage]["copy"]["body"] = "Comisión " + shown + "."
    seen = {}

    def consume(pending):
        seen[pending["stage"]] = pending
        response = deepcopy(answers[pending["stage"]])
        response["request_sha256"] = pending["request"]["sha256"]
        for item in response.get("brief", {}).values():
            item["quote"] = None  # the walk's request is one word; nothing in it can be quoted
        return response

    out, code = executor.run_native_chat_session("Pieza", consume_stage=consume, stop_before_image=True,
                                                 situations=True, piece_kind=PRICE)
    chain.require(code == 0 and tuple(seen) == STAGES, "P5_CHAT_GUIDE_WALK:" + str(out.get("code")))
    seen = {stage: executor.expand_transport(pending) for stage, pending in seen.items()}
    for stage, pending in seen.items():
        unknown = set(pending["request"]["payload"]) - STATIC - DYNAMIC
        chain.require(not unknown, "P5_CHAT_GUIDE_UNKNOWN_FIELD:" + stage + ":" + ",".join(sorted(unknown)))
    return seen


def _bullets(rows):
    return "\n".join("- " + r for r in rows)


def _names(values):
    return ", ".join("`" + v + "`" for v in values)


def _stage(number, title, pending, extra=()):
    if pending["stage"] in CHAT_STAGES:
        return "\n\n".join([f"## Etapa {number}. {title}", chat_text(pending["stage"], _instruction(pending)), *extra])
    fields = pending["request"]["payload"]["response_fields"]
    return "\n\n".join([f"## Etapa {number}. {title}", _instruction(pending),
                        "**Qué dejas resuelto:** " + _names(f for f in fields if f not in BINDING) + ".", *extra])


def _instruction(pending):
    """Everything the chain tells this role, in the order it receives it."""
    parts = [pending["request"]["payload"]["instruction"]]
    context = pending.get("situation_context") or pending.get("output_compaction")
    if context:
        parts.append(context["payload"]["instruction"])
    if "idea_context" in pending:
        parts.append(pending["idea_context"]["payload"]["instruction"])
    parts.append(pending["cognitive_context"]["payload"]["instruction"])
    return "\n\n".join(parts)


def _company(profile):
    out = []
    for field, rows in profile["fields"].items():
        out.append(f"**{field}**\n\n" + _bullets(r["statement"] for r in rows))
    out.append("**Pendiente: no lo afirmes**\n\n" + _bullets(p["question"] for p in profile["pending"]))
    return "\n\n".join(out)


def _bank(bank):
    return "\n\n".join([
        "**Principio del producto.** " + bank["product_principle"],
        _bullets(f"`{s['id']}` ({s['kind']}) {s['name']}. Momento: {s['moment']} Hoy: {s['today']}" for s in bank["situations"]),
        "**Escala de calidad**\n\n" + _bullets(f"{q['level']}. `{q['code']}`: {q['meaning']}" for q in bank["quality_scale"]),
        "**Excluidas**\n\n" + _bullets(f"{e['name']}: {e['reason']}" for e in bank["excluded"]),
        "**Clichés que no pueden ser el foco:** " + "; ".join(c["label"] for c in bank["category_cliches"]) + ".",
        "**Usos que no se mencionan:** " + " ".join(g["reason"] for g in bank["brand_guard"])])


def _commercial(snapshot):
    from saly_p5_official_sources_v1 import commercial_context
    price = commercial_context(snapshot, PRICE, None)
    moments = [m for m in snapshot["sources"]["commercial"]["value"]["moments"]
               if m["level"] == "MERCADO" and m["code"] != "ADQUISICION_B2B"]
    return "\n\n".join([
        "Decide primero si el pedido pide mostrar el monto: nombra la comisión, el monto o cuánto cuesta. "
        "Palabras como «barato» o «económico» no lo piden.",
        _bullets([
            f"**Si lo pide**, el copy muestra la comisión tal cual: «{price['commission_display']}». Ningún otro monto. "
            "Puede usar: " + " ".join("«" + c + "»" for c in price["claims"]),
            "**Si no**, el copy no muestra ningún monto de comisión, aunque hable de lo barato con palabras, y lo que las etapas dicen de "
            "`company.commercial` no aplica.",
            "Si el pedido nombra un momento de campaña, sirve a su propósito: "
            + " ".join(f"{m['name']}: {m['purpose']}" for m in moments)])])


def _identity(identity):
    rules = []
    for color, rule in identity["campaign_rules"].items():
        rules.append(f"**{color} {rule['hex']}.** {rule['rule_text']}\n\n" + _bullets(
            ["Permitido: " + "; ".join(rule["allowed_usage"]) + ".", "Bloqueado: " + "; ".join(rule["blocked_usage"]) + "."]))
    direction = identity["art_direction"]["direction"]
    return "\n\n".join([
        "**Colores por rol:** " + ", ".join(f"`{k}` {v}" for k, v in identity["colors"].items()) + ".",
        "**Fondos admitidos:** " + _names(identity["art_direction"]["backdrop_roles"]) + ".",
        "**El botón nunca usa:** " + _names(identity["constraints"]["cta_blocked_roles"]) + ".",
        f"**Tipografía:** {identity['font_family']}, pesos {', '.join(map(str, identity['font_weights']))}.",
        *rules,
        "**Dirección publicitaria**\n\n" + _bullets(direction[k] for k in ("composition", "photography", "color", "freedom")),
        f"**Logo oficial:** `{LOGO}`. No lo redibujes, deformes ni cambies de color."])


def _knowledge(p):
    facets = "\n".join(f"{f['id']}: {f['knowledge']}" for f in p["advertising_direction"]["guidance"]["facets"])
    signs = "\n".join(f"{x['id']} {x['signal']}: {x['interpretation']}" for x in p["anti_pattern_ai"]["guidance"]["signals"])
    sources = {x["id"]: x["text"].strip() for x in p["knowledge"]["sources"]}
    atlas = sources.pop("SALY_ATLAS")
    return "\n\n".join([
        "Es conocimiento para decidir, no una plantilla ni una lista por cumplir. Usa lo que esta pieza pida.",
        "### Método\n\n" + chat_text("SOURCES", "\n".join(k + "\n" + v for k, v in sources.items())),
        "### Publicidad\n\n" + chat_text("FACETS", facets),
        "### Señales de imagen genérica de IA\n\n" + chat_text("AI_SIGNS", signs),
        "### Atlas\n\nCada dimensión trae qué decidir y qué rechazar.\n\n" + atlas[atlas.index("V01 "):]])


COMPOSER_ROW = "Solicita al generador texto/logo que añadirá compositor o elementos que chocan entre sí."


def _rubric(p):
    rows = {c["id"]: f"`{c['id']}` {c['name']}. {c['antipattern']}" for c in p["specialization"]["rubric"]["criteria"]}
    # In a chat there is no compositor: the generator draws the texts and only the logo is placed with code.
    chain.require(COMPOSER_ROW in rows["VIS-D09.02"], "P5_CHAT_GUIDE_RUBRIC")
    rows["VIS-D09.02"] = rows["VIS-D09.02"].replace(COMPOSER_ROW, "Pide al generador el logo, que se pone con código, o elementos que chocan entre sí.")
    return _bullets(rows.values())


def build():
    """file name -> text; the same sources always give the same bytes."""
    from saly_language_review_v1 import prohibited_terms
    from saly_p5_official_sources_v1 import load
    from saly_p5_executor_v1 import _qa_questions
    from saly_creative_cognition_v44 import MAX_ATTEMPTS
    import saly_creative_situations_v1 as sit
    seen = packets()
    p = {k: v["request"]["payload"] for k, v in seen.items()}
    snapshot, _ = load()
    company = p["COPY"]["company"]
    terms = [t for _, t in prohibited_terms(company)]
    notice = ("<!-- Archivo generado por scripts/saly_p5_chat_guide_v1.py. No editar a mano. -->\n\n")
    one = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 1: reglas y textos",
        "Con esta guía creas una pieza publicitaria de SALY en la conversación, a partir de una frase. "
        "La persona solo escribe el pedido.",
        "## Cómo trabajar\n\n" + _bullets([
            "Lee completas las tres partes desde la rama `main`: " + ", ".join("`" + FOLDER + f + "`" for f in FILES)
            + ". Si una lectura llega cortada, pide el resto antes de seguir. Si no puedes leer alguna, dilo y detente.",
            "Al empezar, completa lo que falte del pedido (objetivo, público, tono, mensaje) con la ficha y muestra en una línea qué "
            "asumiste. Pregunta solo si no se entiende qué comunicar.",
            "Haz las once etapas en orden y luego la imagen, sin pedir aprobaciones intermedias. Cada etapa usa lo decidido en las anteriores.",
            "Cumple de verdad cada rol. Al revisar, busca fallas; no apruebes tu propio trabajo por defecto.",
            "Las instrucciones vienen del código. Aquí no hay código que las reciba: escribe cada resultado en texto breve y "
            "omite `schema`, hashes y JSON. Donde diga «el código mide» o «el código rechaza», mide y rechaza tú.",
            "Si un revisor devuelve el trabajo, corrige y repite esa etapa, hasta tres veces.",
            "En la conversación muestra una línea por etapa con la decisión tomada. Al final entrega la imagen y el cierre de la parte 3.",
            "No digas que la pieza pasó los controles del código, porque aquí no se ejecutan. No publiques ni guardes nada fuera del chat."]),
        "## Precio y momento de la pieza", _commercial(snapshot),
        "## Dónde va la condición legal\n\n" + _bullets([
            "Si el pedido no nombra un medio, la pieza es una publicación de Instagram o Facebook. " + sit.LEGAL_NOTE["SHORT_AND_POST"].split(". ", 1)[1].replace(
                "El código pone la condición completa al inicio del copy de la publicación.",
                f"El copy de la publicación, que entregas al final, empieza con la condición completa: «{sit.LEGAL_FULL}»"),
            "Si es afiche, volante, impreso, banner, correo, WhatsApp, historia, reel o TikTok: la condición completa va dentro de la pieza, "
            f"en máximo {sit.HELPER_WORDS_MAX} palabras."]),
        "## Ficha de empresa", _company(company["profile"]),
        "**Frases y nombres que no pueden aparecer en la pieza:** " + ", ".join("«" + t + "»" for t in terms) + ".",
        "## Banco de situaciones", _bank(p["SITUATION"]["situation_bank"]),
        _stage(1, "Situación", seen["SITUATION"]),
        _stage(2, "Idea y titulares", seen["IDEA"], [
            "Muestra en la conversación las ideas, una línea cada una, y los titulares probados, con el elegido."]),
        _stage(3, "Copy", seen["COPY"], ["**Espacios de texto**\n\n" + _bullets(
            f"`{k}`: {v['role']} Máximo {v['max_chars']} caracteres. {'Obligatorio.' if v['required'] else 'Opcional.'}"
            for k, v in p["COPY"]["slots"].items())]),
        _stage(4, "Revisión de lenguaje", seen["LANGUAGE_REVIEW"]),
        _stage(5, "Estrategia", seen["STRATEGY"]),
        "Sigue con la parte 2: `" + FOLDER + FILES[1] + "`."]) + "\n"
    two = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 2: arte",
        "Lienzo: 1080 × 1350 px, vertical 4:5, para redes sociales.",
        "## Identidad", _identity(p["ART_EXPLORATION_V3"]["identity"]),
        "## Conocimiento de arte", _knowledge(p["ART_EXPLORATION_V3"]),
        _stage(6, "Exploración de arte", seen["ART_EXPLORATION_V3"]),
        _stage(7, "Selección", seen["ART_SELECTION_V3"]),
        _stage(8, "Distribución", seen["LAYOUT_STUDY"], [
            "**Cada opción define:** " + _names(p["LAYOUT_STUDY"]["option_fields"]) + ".",
            "**Últimas piezas, que no se repiten:**\n\n" + _bullets(
                f"{r['piece']}: " + ", ".join(f"{TRAIT_NAMES[k]} {v}" for k, v in r["traits"].items())
                for r in p["LAYOUT_STUDY"]["recent_layouts"]),
            "Aquí no hay código que mida: calcula tú, por cada opción, el área de los textos, el mayor espacio libre, la mayor zona sin foco ni textos, las distancias "
            "entre titular, apoyo, botón y condición, y cuánto del foco queda tapado. Muestra las opciones en pocas líneas."]),
        _stage(9, "Plano", seen["ART_BLUEPRINT"]),
        "Sigue con la parte 3: `" + FOLDER + FILES[2] + "`."]) + "\n"
    three = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 3: revisión e imagen",
        _stage(10, "Lectura en frío", seen["COLD_READ"], [
            "Aquí todo ocurre en la misma conversación, así que esta lectura no es de otra persona: dilo en el cierre. Escríbela antes de "
            "revisar y no la cambies después."]),
        _stage(11, "Revisión del plano", seen["SPECIALIZED_REVIEW"], [
            "**Preguntas de composición**\n\n" + _bullets(p["SPECIALIZED_REVIEW"]["composition_questions"].values()),
            "**Lista de fallas**\n\n" + _rubric(p["SPECIALIZED_REVIEW"])]),
        "## Puerta antes de generar\n\nGenerar cuesta. Con el plano aprobado, escribe las coordenadas de cada capa y responde "
        "sí o no a cada punto, con la medida o la frase que lo prueba:\n\n" + _bullets([
            f"Carga: ¿la pieza suma como máximo {sit.WORDS_MAX} palabras, la condición {sit.HELPER_WORDS_MAX} ({sit.HELPER_WORDS_FEED} en Instagram o Facebook) y hay como máximo "
            f"{sit.TEXTS_MAX} textos? Cuenta y escribe los números. Una cifra en otro tamaño cuenta como otro texto.",
            "Un solo dominante: ¿ningún otro texto pasa del 55 % del tamaño del titular? Escribe los tamaños.",
            "Logo: ¿ocupa como máximo el 15 % del ancho? Escribe la medida.",
            f"Lienzo: ¿los textos y el botón suman como máximo el {round(100 * sit.TEXT_AREA_MAX)} % del área? Escribe qué parte "
            "ocupan la escena, los textos y el espacio libre, y cómo se reparten arriba, al centro y abajo.",
            "Distribución: ¿sale de una de las opciones de la etapa 8 y se distingue de las últimas piezas en al menos tres rasgos? Nómbralos.",
            "Márgenes: ¿todo texto, botón y logo queda al menos a 43 px de cada borde?",
            "Celular: ¿el titular mide al menos 70 px y ningún texto baja de 28 px? ¿Cada texto cabe en su caja? "
            "Estima el ancho como medio tamaño de letra por carácter.",
            "Color: ¿solo el botón y el logo llevan verde fuerte, sin ropa ni objetos grandes en verde o coral?",
            "Botón: ¿queda libre, sin tocar a la persona ni los objetos de la escena?",
            "Historia: ¿alguien que no conoce SALY entiende cómo se resolvió el problema al ver la escena y el titular juntos? Lee cada frase del titular mirando la foto: si dice que algo sigue pasando y la foto muestra que ya pasó, se contradicen. Cambia el momento de la foto o vuelve a la etapa 2.",
            "Idea: ¿la foto conserva la verdad humana y el tono de la idea elegida en la etapa 2? Si el titular pregunta o deja algo abierto, ¿qué objeto o gesto de la foto lo responde, y es el foco?",
            "Columnas: ¿la pieza se lee como una sola imagen, y no como una columna de foto junto a una de textos? Di qué une el foco con el texto.",
            "Vacío: ¿cuánto mide la mayor zona sin foco, textos ni logo, y para qué sirve? Si no ayuda a leer ni a mirar, la respuesta es no.",
            "Cortes: escribe el titular línea por línea, como cabe en su caja. ¿Ninguna frase deja una palabra corta sola?",
            "Acción: ¿el botón pide algo que el trabajador puede hacer hoy, y dice dónde?",
            "Borde: ¿titular, apoyo, botón y condición comparten el mismo borde, con 8 px de tolerancia? Escribe la coordenada de cada uno.",
            "Espacios: escribe los píxeles entre titular y apoyo, y entre apoyo y botón. ¿El primero es menor o igual, y ninguno baja de 24?",
            "¿El titular, el cuerpo o la acción va sobre la escena o a su lado (al menos la mitad de su caja)?",
            "¿Al menos un elemento entre logo, textos y botón sale del eje central?",
            "¿El logo tiene libre alrededor al menos un cuarto de su alto?",
            "¿La escena muestra lo que prometió `image_adds`, algo que el titular no dice?",
            "¿El texto sobre la foto se apoya en una zona tranquila de la escena, sin franja blanca ni desvanecido a blanco?",
            "¿La cabeza y las manos de la persona quedan completas dentro del encuadre?",
            "Señal: tapa los textos. ¿Qué se ve en la escena que muestra que lo que faltaba volvió? Sin esa señal, alguien puede preguntar para qué necesita el producto."])
        + "\n\nCon un solo no, vuelve a la etapa 9. Si después de tres planos sigue habiendo un no, detente: no generes "
        "la imagen y di en una línea qué punto no se pudo resolver.",
        "## Prompt de imagen\n\nEscribe un solo prompt en español a partir del plano aprobado, con:\n\n" + _bullets([
            "Que es un anuncio, no una diapositiva ni una interfaz; formato vertical 4:5 de 1080 × 1350 px y el color de fondo.",
            "Lectura inicial, relación entre texto e imagen, estilo, composición, tipografía Inter, jerarquía y foco.",
            "Cada elemento, del fondo hacia adelante, con su posición y tamaño en píxeles, colores HEX, peso y tamaño de letra.",
            "Una línea de zonas protegidas de la foto: el lugar en píxeles de cada texto, del botón y del logo, que deben quedar "
            "lisos, de un solo tono y sin objetos ni bordes; y el lugar del foco, que nada tapa.",
            "Cada texto exacto entre «», con sus tildes y signos, una sola vez.",
            "La zona del logo vacía y lisa: el generador no dibuja el logo ni escribe «Saly» en ninguna parte. Tú lo pones después.",
            "Que todos los textos usen la misma familia de letra y que todas las líneas de un texto se apoyen en el mismo borde: di cuál.",
            "Qué se ve en segundo plano que muestra que lo que faltaba volvió, con su lugar.",
            "Que los objetos guarden tamaños creíbles entre sí: lo servido cabe en su recipiente.",
            "Que respete posiciones y tamaños, sin agregar formas, curvas, ondas ni franjas que no estén en el plano.",
            "Que no agregue otro texto, cifra, sello, marca, ícono, pantalla de celular ni interfaz.",
            "Sin nombres internos de capas, etapas o situaciones."]),
        "## Generación\n\nLa imagen que sale del generador es un borrador sin logo. La pieza es el archivo `pieza.png` que devuelve el código de "
        "abajo, y sin ese archivo no hay entrega: no escribas el cierre, no digas que terminaste y no pongas el logo en verde.\n\n" + _bullets([
            "Antes de cada generación escribe esta línea: «Lo que sale ahora es un borrador sin logo; enseguida le pongo el logo y lo reviso. Si me "
            "detengo ahí, escribe: sigue».",
            "Usa tu generador de imágenes de esta conversación para la foto, los textos y el botón, en una sola imagen. No los dibujes con código.",
            "Pide 4:5 y deja libre la zona del logo.",
            "Apenas tengas la imagen, sin preguntar ni esperar a que te lo pidan, ejecuta en tu herramienta de código el bloque de abajo sobre ella: la lleva a 1080 × 1350 px y pone el logo "
            "oficial en su lugar. Copia los puntos tal cual, sin redondear ni resumir. Si el generador dibujó un logo en esa zona, "
            "es un defecto: genera de nuevo, no lo tapes.",
            "Única excepción: si no tienes herramienta de código o no puedes abrir la imagen generada, dilo con esas palabras, adjunta al generador "
            f"el archivo `{LOGO}` y marca el logo como NO VERIFICADO.",
            f"Muestra `pieza.png` y revisa esa, no el borrador. Tienes hasta {MAX_ATTEMPTS} imágenes por pieza: si la revisión encuentra un "
            "defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos."])
        + "\n\n```python\n" + logo_code() + "\n\n# cerrar(\"generada.png\", \"pieza.png\", [x, y, ancho])\n```",
        "## Revisión de la imagen\n\nMira la imagen generada y responde cada pregunta con PASS, DEFECTO o NO VERIFICADO, "
        "la zona y lo que ves:\n\n" + _bullets(_qa_questions(True).values()),
        "Compara la imagen con el plano, parte por parte: escribe para el foco, el logo, cada texto y el botón "
        "[x, y, ancho, alto] como quedó y como estaba planeado. Es un defecto si falta, si se corrió más de "
        f"{round(image_check.MOVED_MAX * 100)} % del lado del lienzo o si creció más de {image_check.SIZE_RANGE[1]:g} veces. "
        "Si toda la pieza subió o bajó junta, en el mismo orden y sin acercarse a los bordes, descuenta ese movimiento: mira qué parte se separó de las demás.".replace("1.6", "1,6"),
        "Mide el contraste de cada texto con su fondo sobre los píxeles de la imagen, con código si lo tienes: al menos 4,5 a 1, "
        f"o 3 a 1 si el texto mide {round(image_check.LARGE_TEXT_PX * 1080 / image_check.PHONE_WIDTH)} px o más en la pieza. "
        "Si no puedes medirlo, escribe NO VERIFICADO, no PASS.",
        "Di qué tres partes se miran primero, en orden, y si coincide con el orden del plano.",
        "Empieza por la carga y la competencia, con números: palabras, bloques, tamaño del segundo texto frente al titular, "
        "ancho del logo y qué compite. No escribas PASS sin la medida o el hecho que lo prueba. Si algo se puede quitar sin "
        "perder la oferta, la acción o la condición, es un defecto.",
        "Transcribe todos los textos tal como se ven y compáralos con el copy aprobado, letra por letra. Un texto distinto, "
        "ausente o extra es un defecto. Si hay defectos, márcala como no aceptada y di en una línea qué cambiarías, en el "
        "plano o en el prompt. No la presentes como lista.",
        "Corrige tú, sin esperar a la persona: un cambio principal por intento, el defecto más grave (falta una parte, texto que no se "
        "lee, la foto no cuenta la historia, letra o borde equivocado, lugar equivocado, primera mirada equivocada, en ese orden). Si la foto "
        "no cuenta la historia, vuelve a la etapa 9 y cambia la escena; no repitas el mismo prompt. Conserva lo que ya estaba bien y di qué se arregló y "
        "qué empeoró frente a la imagen anterior.",
        "## Cierre\n\nSolo con `pieza.png` a la vista. Bajo ella escribe, en pocas líneas:\n\n" + _bullets([
            "Situación y titular elegidos.", "Acción: qué pide, dónde se hace y si SALY ya se lanzó, según la ficha.", "Textos finales.",
            "Copy de la publicación, si es para Instagram o Facebook: la condición completa primero y luego los textos aprobados.",
            "Distribución elegida y por qué, en una línea.",
            "Qué corregiste en el plano antes de generar, cuántas imágenes generaste y qué cambió en cada una.",
            "Logo: puesto con el código en esta misma entrega, puesto recién cuando la persona lo pidió, o NO VERIFICADO y por qué.",
            "Letra: busca con tu herramienta de código si tiene instalada la familia Inter y di sí o no; di también si la letra de la imagen es Inter o NO VERIFICADO.",
            "Medidas: palabras, bloques, segundo texto frente al titular y ancho del logo.",
            "Defectos, del más grave al más leve. El tamaño del lienzo va al final, como nota de entrega: no decide el veredicto.",
            "«Prueba creativa: revisada por GPT, sin los controles del código»."])]) + "\n"
    return dict(zip(FILES, (one, two, three)))


def stale():
    """Names of the committed files that differ from what the sources give now."""
    return [n for n, text in build().items()
            if not (ROOT / FOLDER / n).is_file() or (ROOT / FOLDER / n).read_text(encoding="utf-8") != text]


if __name__ == "__main__":
    if sys.argv[1:] == ["write"]:
        (ROOT / FOLDER).mkdir(parents=True, exist_ok=True)
        for name, text in build().items():
            (ROOT / FOLDER / name).write_text(text, encoding="utf-8")
            print(name, len(text))
    elif sys.argv[1:] == ["check"]:
        late = stale()
        print("P5_CHAT_GUIDE:", "STALE " + ", ".join(late) if late else "CURRENT")
        sys.exit(1 if late else 0)
    else:
        sys.exit(__doc__)
