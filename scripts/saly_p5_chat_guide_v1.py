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
    pieza.save(salida)
    from hashlib import sha256
    with open(salida, "rb") as final:
        return sha256(final.read()).hexdigest()'''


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


def campaign_text(bank, snapshot):
    from saly_creative_situations_v1 import campaign_requirements
    moments = [m["code"] for m in snapshot["sources"]["commercial"]["value"]["moments"]]
    policy = bank["campaign_brief"]
    if policy["default_market_moment"] not in moments or any(r["moment"] not in moments for r in policy["rules"]):
        raise ValueError("Campaña sin fuente")
    mapping = {}
    for moment in moments:
        groups = {}
        for row in bank["situations"]:
            for key, rule in campaign_requirements(bank, row["id"], moment).items():
                groups.setdefault(key, dict(rule, situations=[]))["situations"].append(row["id"])
        mapping[moment] = groups
    data = dict(default=policy["default_market_moment"], campaigns=mapping,
                situations=[s["id"] for s in bank["situations"]])
    return ("## Tono heredado de campaña\n\n"
            "En la etapa 1 conserva el pedido literal. Registra en el plano situation_id y campaign. "
            "Para publicidad de mercado sin campaña expresa usa default. Si hay campaña expresa conserva su código. "
            "No asumas mercado en comunicaciones internas ni contractuales. Ante ambigüedad de alcance bloquea. "
            "Añade al tono del brief cada expected de la campaña que incluya el ID elegido en situations. "
            "Cita como origen campaña/<id> de la regla y deja quote en null para lo heredado. "
            "Sin coincidencia conserva el tono de la ficha y del pedido. Resuelve conflictos antes de seguir.\n\n"
            "Reglas del brief: " + json.dumps(data, ensure_ascii=False, sort_keys=True))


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
    # In chat, only the photograph comes from the image model.
    chain.require(COMPOSER_ROW in rows["VIS-D09.02"], "P5_CHAT_GUIDE_RUBRIC")
    rows["VIS-D09.02"] = rows["VIS-D09.02"].replace(COMPOSER_ROW, "Pide al generador texto, botón o logo que se añaden después, o elementos que chocan entre sí.")
    return _bullets(rows.values())


def delivery_contract(one, two):
    from hashlib import sha256
    script = "scripts/saly_p5_chat_delivery_v1.py"
    source = (ROOT / script).read_bytes()
    pins = [sha256(data).hexdigest() for data in (source, one.encode(), two.encode())]
    return DELIVERY.format(script=script, pins=repr(pins))


DELIVERY = '''Conserva las tres guías completas del mismo commit en guias, en orden. Lee `{script}` de ese commit como bytes en programa. Verifica antes de ejecutar:

```py
from hashlib import sha256
if [sha256(b).hexdigest() for b in (programa, guias[0].encode(), guias[1].encode())] != {pins}:
    raise ValueError("Fuentes distintas")
exec(programa)
```

Llama a `fuentes(guias, pedido, plano)` para consultar referencias. Usa pedido literal, plano, roles rol/nombre, claves de identidad y referencias guía/línea desde 1. Cubre cada obligación con criterios de origen trazable. El juez existente de la etapa 11 coteja el inventario con las fuentes y rechaza omisiones, exclusiones injustificadas y referencias ajenas. Una recomendación de uso opcional nunca exime una regla de identidad.

Antes del prompt coteja campaign y situation_id con el brief original. Ejecuta fuentes y dedica un criterio a cada clave campaña/ activa, con su esperado literal, vista y modo. Verifica cada recurso por separado en la lectura congelada. Una sonrisa por sí sola no demuestra un giro cómico. Vincula cada marca Contraste obligatorio por referencia guía/línea a un criterio propio con la vista y el modo indicados entre corchetes. Antes del prompt asigna a cada criterio vista (foto, texto, pieza o soporte) y modo (literal para transcripción exacta o juicio para interpretación y mediciones justificadas). Divide requisitos de vistas distintas. Coteja cobertura con las partes 1 y 2. Antes del prompt ejecuta `version = congelar(guias, pedido, criterios, plano, archivos)`. Cada criterio lleva id, origen (lista de referencias), etapa, requisito, aplicabilidad, esperado, tolerancia (nula si no procede), metodo, evidencia y correccion. Plano lleva logo [x,y,ancho], accion (color) y capas por rol con texto, lineas, peso, px, color, caja [x,y,ancho,alto], borde (left, right o center), espacio entre líneas y, para el botón, tratamiento FILLED u OUTLINE. Archivos asocia peso numérico con ruta TTF acreditada. Busca por huella. Si la combinación no existe, vuelve al plano sin sustituir la familia ni degradar el criterio.

## Prompt de imagen

Pide exclusivamente la fotografía 4:5. Describe la escena elegida, el gesto, la señal visible de solución, proporciones, luz, foco y encuadre. Protege las cajas del plano con superficies naturales lisas sin objetos ni bordes. Prohíbe textos, logo, botones, gráficos y marcas.'''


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
            "Trabaja internamente. Muestra etapas, alternativas o planos solo si se solicitan. Respeta cualquier parada solicitada.",
            "Distingue las comprobaciones ejecutadas en el chat de la cadena P5 completa. No publiques ni guardes nada fuera del chat."]),
        """## Checklist dinámico del pedido

Empieza vacío en cada pedido. Antes de redactar, separa los requisitos literales con identificadores propios. Distingue supuestos y reglas vigentes. En cada etapa 1–5 añade los criterios derivados de la situación, idea, textos, condiciones por canal y conducta elegidas. Descarta alternativas sin convertirlas en obligaciones.

Por criterio registra ID, origen y etapa, requisito, aplicabilidad razonada, resultado esperado, tolerancia con fuente si existe, método, evidencia exigida, corrección y referencia exacta. Nunca asignes criticidad. Se hereda de la fuente vigente. El pedido, las reglas aplicables y el plano aprobado vinculan. Solo admite opcionalidad expresa de origen mientras no se adopte esa opción. Ante varias fuentes prevalece la exigencia más estricta. Registra las exclusiones y su fundamento antes del plano. Sin fuente o ante conflicto, bloquea y resuelve en origen. Solo la autoridad de la regla puede cambiarla en una revisión nueva.""",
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
            "Registra las ideas y titulares probados con el elegido."]),
        _stage(3, "Copy", seen["COPY"], ["**Espacios de texto**\n\n" + _bullets(
            f"`{k}`: {v['role']} Máximo {v['max_chars']} caracteres. {'Obligatorio.' if v['required'] else 'Opcional.'}"
            for k, v in p["COPY"]["slots"].items())]),
        _stage(4, "Revisión de lenguaje", seen["LANGUAGE_REVIEW"]),
        _stage(5, "Estrategia", seen["STRATEGY"]),
        "Conserva por separado el conflicto original, la intención, el tono y el recurso elegido. Traza cada obligación a su fuente y define qué indicio la demostraría y qué lectura alternativa la refutaría. Una solución genérica no acredita el conflicto. Exige humor solo si lo pide la fuente o la idea elegida lo adopta.",
        campaign_text(p["SITUATION"]["situation_bank"], snapshot),
        "Sigue con la parte 2: `" + FOLDER + FILES[1] + "`."]) + "\n"
    two = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 2: arte",
        "Lienzo: 1080 × 1350 px, vertical 4:5, para redes sociales.",
        """## Continuidad del checklist

En cada etapa 6–9 amplía el mismo registro. Traduce la idea elegida en gestos u objetos observables. Vincula cada capa a su función, texto literal o activo, caja y restricciones aplicables. Conserva las fuentes al unificar duplicados. Justifica exclusiones antes de ver la imagen. La identidad procede de la fuente aprobada de SALY. Usa sus valores vigentes y solo archivos tipográficos acreditados. La ausencia de una fuente tipográfica detiene la composición. Cada texto elegido se vuelve vinculante aunque su espacio fuera opcional. Congela sus líneas y reserva en la foto las cajas vacías para el montaje posterior.""",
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
            "entre titular, apoyo, botón y condición, y cuánto del foco queda tapado. Registra las opciones."]),
        _stage(9, "Plano", seen["ART_BLUEPRINT"]),
        "**Contraste obligatorio [foto/juicio]** Antes de aprobar el plano registra un criterio obligatorio de lectura de la foto sola. Identifica el gesto que distingue el conflicto de una escena cotidiana sin ese problema y responde al titular. Separa el desenlace del problema. Si la lectura ordinaria explica igual de bien la foto, vuelve a explorar. Comprueba aparte el recurso creativo comprometido. El texto no rescata una señal visual ausente.",
        "Antes de explorar, lleva cada obligación del tono heredado a un gesto comprobable en la vista indicada. Descarta la propuesta si el recurso solo aparece en el texto cuando se exige en la foto. Mantén el código de campaña y la situación del brief.",
        "Sigue con la parte 3: `" + FOLDER + FILES[2] + "`."]) + "\n"
    three = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 3: revisión e imagen",
        _stage(10, "Lectura en frío", seen["COLD_READ"], [
            "Aquí todo ocurre en la misma conversación, así que esta lectura no es de otra persona: dilo en el cierre. Escríbela antes de "
            "revisar y no la cambies después."]),
        _stage(11, "Revisión del plano", seen["SPECIALIZED_REVIEW"], [
            "**Preguntas de composición**\n\n" + _bullets(p["SPECIALIZED_REVIEW"]["composition_questions"].values()),
            "**Lista de fallas**\n\n" + _rubric(p["SPECIALIZED_REVIEW"])]),
        """## Puerta antes de generar

En 10–11 contrasta lectura, rúbrica, plano y criterios. Usa las preguntas de revisión posteriores como fuente según corresponda. No fijes cantidad ni valores por ejemplo. Separa pruebas del plano y del archivo final.

Comprueba en ambos sentidos que cada requisito y decisión vigente tenga cobertura y cada criterio tenga fuente. Bloquea ante omisiones, contradicciones, criterios incompletos o pruebas obligatorias inviables. Resuelve en la etapa de origen. Verifica coordenadas, cortes de línea, proporciones y límites vigentes con medidas. Exige coherencia temporal entre titular y escena. Si falta algo, vuelve a revisar el plano hasta tres veces y detente si persiste.

Antes del prompt congela la versión del checklist completo con el pedido y el plano. Comprueba que cada criterio llegue al prompt, al montaje o a la revisión correspondiente. Reutiliza la misma versión en todos los intentos. Cambiar la escena para cumplirla no permite rebajar exigencias. Si el usuario cambia el pedido, conserva la anterior y repite la cobertura y revisión de la nueva versión.""",
        delivery_contract(one, two),
        "## Generación\n\nLa imagen que sale del generador es un borrador sin logo. La pieza es el archivo `pieza.png` que devuelve el código de "
        "abajo, y sin ese archivo no hay entrega: no escribas el cierre, no digas que terminaste y no pongas el logo en verde.\n\n" + _bullets([
            "Mantén los borradores internos. No los adjuntes ni enlaces. Si la interfaz los previsualiza automáticamente, distingue esa vista de la entrega.",
            "Genera solo la foto. Rechaza letras, botones o marcas incrustadas.",
            "Ejecuta el bloque de abajo y llama a `montaje = componer(version, intento, foto, ruta, archivos, cerrar)`. Usa rutas distintas para foto y pieza.png. El retorno de cerrar por sí solo nunca autoriza la entrega.",
            "Apenas tengas la imagen, sin preguntar ni esperar a que te lo pidan, ejecuta en tu herramienta de código el bloque de abajo sobre ella: la lleva a 1080 × 1350 px y pone el logo "
            "oficial en su lugar. Copia los puntos tal cual, sin redondear ni resumir. Si el generador dibujó un logo en esa zona, "
            "es un defecto: genera de nuevo, no lo tapes.",
            "Si no puedes abrir o componer el archivo, bloquea la entrega e indica la causa.",
            f"Revisa `pieza.png` en privado. Tienes hasta {MAX_ATTEMPTS} imágenes por pieza: si la revisión encuentra un "
            "defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos."])
        + "\n\n```python\n" + logo_code() + "\n\n# cerrar(\"generada.png\", \"pieza.png\", [x, y, ancho])\n```",
        "## Revisión de la imagen\n\n1. El mismo juez de la etapa 11 extrae primero sin consultar los esperados ni redactar veredictos. En foto original registra objetos, gestos, emoción, conflicto discernible y lectura cotidiana alternativa. En texto transcribe los bloques aislados. En pieza registra lectura inmediata y relaciones visibles del PNG final. En soporte registra medidas, recibos y decisiones de proceso. Distingue ausencia visible de imposibilidad de observar. Guarda por separado `lectura = observar(montaje, hechos)` con hechos por ID propio y solo vista, zona y observado (descripción concreta). Conserva su huella antes de comparar. Es una separación de pasos en el mismo contexto, sin independencia garantizada.\n2. Reabre la lectura sin editar. Para cada criterio y cada regla VIS usa `comparar(lectura, esperado, referencias, razon, coincide, brecha)`. Toma esperado de criterios o de reglas en la versión congelada. En VIS las reglas describen defectos, coincide significa que se cumple el objetivo sin ese defecto. Referencias es una lista de ID de hechos de la vista exigida (uno en literal). Razona qué prueba o refuta el requisito frente a la alternativa, con método y tolerancia de fuente. Si otra explicación común basta para la misma foto, falla la distinción. Usa True solo con prueba suficiente y brecha None, False con defecto concreto o None con lo que falta verificar. Nunca precargues aprobaciones. Si falta observación repite la extracción completa y reevalúa. La coherencia semántica la decide el juez, el código verifica vínculos, estados y literales.\n3. Guarda cada retorno por ID en resultados o juicio VIS. Solo entrega si `entrega(version, intento, ruta, resultados, montaje, juicio, foto, archivos, cerrar, lectura)` devuelve PASS. Cada nuevo intento requiere nueva lectura. Cualquier excepción bloquea. Estas preguntas orientan la selección previa:\n\n" + _bullets(_qa_questions(True).values()),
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
        "## Cierre\n\nSolo con `pieza.png` a la vista. Exige PASS con evidencia de este intento para cada obligación congelada. Un faltante, DEFECTO o NO VERIFICADO obligatorio bloquea. Reevalúa todo tras corregir. Agotados los intentos, informa pendientes sin adjuntar imágenes. Con PASS muestra y enlaza solo el mismo PNG revisado. Resume debajo:\n\n" + _bullets([
            "Situación y titular elegidos.", "Acción: qué pide, dónde se hace y si SALY ya se lanzó, según la ficha.", "Textos finales.",
            "Copy de la publicación, si es para Instagram o Facebook: la condición completa primero y luego los textos aprobados.",
            "Distribución elegida y por qué, en una línea.",
            "Qué corregiste en el plano antes de generar, cuántas imágenes generaste y qué cambió en cada una.",
            "Logo aplicado y verificado en el archivo entregado.",
            "Letra: acredita por capa familia, peso, tamaño y huella del archivo realmente usado en el montaje reproducido.",
            "Medidas: palabras, bloques, segundo texto frente al titular y ancho del logo.",
            "Defectos, del más grave al más leve. El tamaño del lienzo va al final, como nota de entrega: no decide el veredicto.",
            "«Prueba creativa: revisada por GPT, sin ejecutar la cadena P5 completa»."])]) + "\n"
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
