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

def fondo_logo(entrada):
    pieza = Image.open(entrada).convert("RGB")
    if abs(pieza.width / pieza.height - 0.8) > 0.01:
        raise ValueError(f"No es 4:5, mide {pieza.size}. No la recortes ni la estires: genera otra en 4:5.")
    k = max(1080 / pieza.width, 1350 / pieza.height)
    pieza = pieza.resize((round(pieza.width * k), round(pieza.height * k)), Image.LANCZOS)
    x0, y0 = (pieza.width - 1080) // 2, (pieza.height - 1350) // 2
    return pieza.crop((x0, y0, x0 + 1080, y0 + 1350))

def raster_logo(ancho_final):
    ancho, alto = TAMANO
    s = 4 * ancho_final / ancho
    logo = Image.new("RGBA", (round(ancho * s), round(alto * s)), (0, 0, 0, 0))
    lapiz = ImageDraw.Draw(logo)
    for color, hueco, puntos in PARTES:
        xy = [tuple(float(v) * s for v in p.split(",")) for p in puntos.split()]
        lapiz.polygon(xy, fill=(0, 0, 0, 0) if hueco else color)
    return logo.resize((ancho_final, round(ancho_final * alto / ancho)), Image.LANCZOS)

def cerrar(entrada, salida, caja):
    pieza = fondo_logo(entrada)
    logo = raster_logo(caja[2])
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
    fields = [f for f in pending["request"]["payload"]["response_fields"] if f not in BINDING]
    schema = "Salidas de etapa: " + json.dumps(fields, ensure_ascii=False)
    if pending["stage"] in CHAT_STAGES:
        return "\n\n".join([f"## Etapa {number}. {title}", chat_text(pending["stage"], _instruction(pending)), *extra, schema])
    return "\n\n".join([f"## Etapa {number}. {title}", _instruction(pending),
                        "**Qué dejas resuelto:** " + _names(fields) + ".", *extra, schema])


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
    from hashlib import sha256
    outline = json.loads((ROOT / LOGO_OUTLINE).read_text(encoding="utf-8"))
    asset_sha = sha256((ROOT / LOGO).read_bytes()).hexdigest()
    chain.require(outline["source_sha256"] == asset_sha, "P5_LOGO_REFERENCE")
    reference_roles = ["white", "tech"]
    chain.require(set(reference_roles) <= set(identity["art_direction"]["backdrop_roles"]), "P5_LOGO_REFERENCE_BACKDROP")
    logo_reference = json.dumps(dict(fondos=reference_roles, activo_sha256=asset_sha), sort_keys=True)
    return "\n\n".join([
        "**Colores por rol:** " + ", ".join(f"`{k}` {v}" for k, v in identity["colors"].items()) + ".",
        "**Fondos admitidos:** " + _names(identity["art_direction"]["backdrop_roles"]) + ".",
        "**El botón nunca usa:** " + _names(identity["constraints"]["cta_blocked_roles"]) + ".",
        f"**Tipografía:** {identity['font_family']}, pesos {', '.join(map(str, identity['font_weights']))}.",
        *rules,
        "**Dirección publicitaria**\n\n" + _bullets(direction[k] for k in ("composition", "photography", "color", "freedom")),
        f"**Logo oficial:** `{LOGO}`. No lo redibujes, deformes ni cambies de color.",
        "**Referencia de contraste del logo:** " + logo_reference,
        "Referencias neutras autorizadas para contraste de la firma (no ubicaciones ni fondos exclusivos). El mínimo de cada color se deriva del menor contraste en estos roles de identidad; no uses todos los fondos generales."])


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

Consulta fuentes(guias,pedido,plano): pedido literal, plano, rol/nombre, identidad, guía/línea desde 1. Juez etapa 11 coteja cobertura; rechaza omisiones, exclusiones injustificadas u origen ajeno. Opcional no exime identidad.

Por cada fuente logo/contraste/ exige criterio exclusivo de soporte/juicio con esperado exacto. Coteja campaign y situation_id con el brief. Por cada campaña/ activa exige criterio exclusivo con esperado, vista y modo originales. Usa contrastes(guias,pedido,plano): criterio exclusivo por referencia, esperado/vista/modo exactos; zonas obligatorias, regla+narrativa+marco sin debilitar. Separa vistas (foto, texto, pieza, soporte). Usa literal para transcripción exacta y juicio para interpretación o medidas justificadas. Antes de empezar, carga `catalogo_etapas(guias)`: cada actividad es una línea de instrucción vigente con su ID y texto exactos; cada etapa declara sus campos de salida provenientes del contrato de origen. Para cada actividad registra insumos (referencias a pedido o campos ya aceptados), salidas (campos de esta etapa), propuesta derivada de ellas, por qué, observación concreta e incidencias tipadas (DEFECTO o NO_VERIFICADO con detalle; lista vacía solo tras revisar). Preserva alternativas, descartes y subdecisiones en la salida. Condicional no aplicado: explica la condición y muestra el hecho que la hace inaplicable; no omitas la actividad. Ejecuta `recibo = evaluar_etapa(guias,pedido,recorrido,salida,aporte_plano,filas)` antes de pasar a otra etapa. Filas por ID: insumos, salidas, aportes (claves del aporte al plano revisadas en esta actividad, lista vacía si no hay), porque, observado, incidencias. El recibo conserva entrada, fuente, propuesta, razón, observación y decisión; si BLOCK conserva el recibo aparte y corrige el origen, invalida sucesores dependientes. El recorrido final contiene únicamente recibos PASS sucesivos, con aportes que reconstruyen exactamente el plano. Antes del prompt ejecuta `version = congelar(guias, pedido, criterios, plano, archivos, recorrido)`. Criterio: id, origen (lista), etapa, requisito, aplicabilidad, esperado, tolerancia (null si inaplicable), metodo, evidencia, correccion, vista, modo. Antes de cerrar el plano ejecuta prever_distribucion(plano,archivos,familia) y registra plano.prevision; la revisión del plano usa cajas visibles exactas, no solo reservas, compara todas las relaciones y observa el esqueleto de la distribución sin foto. No se considera una verificación de la foto todavía. Plano: logo [x,y,ancho], accion (color), capas por rol con texto, lineas, peso, px, color, caja [x,y,ancho,alto], borde (left/right/center), espacio interlineal y tratamiento FILLED/OUTLINE del botón. Archivos vincula peso numérico a ruta TTF acreditada por huella. Sin combinación vuelve al plano sin sustituir familia.

## Prompt de imagen

Solo foto 4:5: escena, gesto, indicio de solución, proporciones, luz, foco, encuadre. Protege cajas con superficie natural lisa; sin texto, logo, botón, gráficos, marcas.'''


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
            "Haz las etapas en orden y luego la imagen, sin pedir aprobaciones intermedias. Antes de avanzar ejecuta evaluar_etapa; solo PASS permite consumir la salida; conserva también intentos BLOCK. Cada etapa usa lo decidido en las anteriores.",
            "Cumple de verdad cada rol. Al revisar, busca fallas; no apruebes tu propio trabajo por defecto.",
            "Las instrucciones y salidas vienen de las fuentes vigentes. Registra resultados y usa el validador existente para verificar continuidad y evidencia; conserva recibos; muestra la tabla completa cuando se solicite.",
            "Si un revisor devuelve el trabajo, corrige y repite esa etapa, hasta tres veces.",
            "Trabaja internamente. Muestra etapas, alternativas o planos solo si se solicitan. Respeta cualquier parada solicitada.",
            "Distingue las comprobaciones ejecutadas en el chat de la cadena P5 completa. No publiques ni guardes nada fuera del chat."]),
        """## Checklist dinámico del pedido

Checklist nuevo por pedido. Identifica requisitos literales, supuestos y reglas. En 1–5 deriva criterios de situación, idea, textos, canal y conducta elegida; excluye alternativas descartadas.

Cada criterio: ID, fuente exacta, etapa, requisito, aplicabilidad razonada, esperado, tolerancia con fuente, método, evidencia, corrección. Criticidad heredada, nunca asignada. Vinculan pedido, reglas y plano; opcional solo si la fuente lo permite y no se adopta. Prevalece exigencia más estricta. Fundamenta exclusiones antes del plano. Sin fuente o con conflicto, bloquea; solo autoridad cambia la regla en nueva revisión.""",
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
        _stage(1, "Situación", seen["SITUATION"], ['Antes del titular deriva narrativa={protagonista,conflicto,contexto,lectura_esperada,lectura_rival,funciones} de moment, worker_today, feeling y pedido. Conserva referencia del banco; protagonista permanece, desencadenante solo contextualiza.']),
        _stage(2, "Idea y titulares", seen["IDEA"], [
            "Registra las ideas y titulares probados con el elegido."]),
        _stage(3, "Copy", seen["COPY"], ["**Espacios de texto**\n\n" + _bullets(
            f"`{k}`: {v['role']} Máximo {v['max_chars']} caracteres. {'Obligatorio.' if v['required'] else 'Opcional.'}"
            for k, v in p["COPY"]["slots"].items())]),
        _stage(4, "Revisión de lenguaje", seen["LANGUAGE_REVIEW"], ['Completa funciones por rol adoptado. Lee titular y conjunto sin foto: qué comunica y rival plausible. Si pierde protagonista, vuelve a idea/copy. El conjunto consolida la intención, no cada texto aislado.', '**Contraste obligatorio [texto/juicio;lectura_textual,aporte_textos]** Los textos consolidados preservan la situación protagonista, no solo sus objetos o contexto; descartan una lectura rival relevante, sin repetir funciones.']),
        _stage(5, "Estrategia", seen["STRATEGY"]),
        "Separa tono/recurso heredados, mensaje, acción, condición e identidad. Hereda contraste por componente de firma desde identidad; no inventes mínimos.",
        'Marco de diseño: {"campos":["objetivo","publico","relacion_marca","reconocimiento","canal","formato","funcion_logo"],"dimensiones":["estrategica","perceptiva","espacial","funcional"]}',
        "Deriva marco={campo:{valor,fuente,estado},seguridad:{fuente,justificacion,exclusiones}}; fuente referencia pedido o guía/línea, estado hecho/supuesto (desconocido no equivale a marca nueva). Función logo según objetivo/público, no posición. Exclusiones [x,y,w,h] provienen del canal acreditado (no inventar porcentajes); sin fuente para interfaz requerida, BLOCK. Feed 4:5 usa márgenes de arte; sin superposición declarada, justifica lista vacía. Otro formato no soportado: BLOCK.",
        campaign_text(p["SITUATION"]["situation_bank"], snapshot),
        "Sigue con la parte 2: `" + FOLDER + FILES[1] + "`."]) + "\n"
    two = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 2: arte",
        "Lienzo: 1080 × 1350 px, vertical 4:5, para redes sociales.",
        """## Continuidad del checklist

En 6–9 continúa el mismo recorrido validado por etapa. En distribución compara cada alternativa con todas sus medidas, no una sola cifra. Extrae grupos percibidos, ejes ópticos, espacio negativo y la función que cumple cada hueco; contrasta vínculo de firma con el mensaje/acción/foco, no inferirlo por compartir fila. Dibuja cajas visibles estimadas y coteja con reservas; si hay alternativa superior o evidencia insuficiente de vínculo, devuelve a distribución. En 6–9 amplía registro: gestos/objetos, capa→función, literal/activo, caja, restricciones. Conserva fuentes al deduplicar; justifica exclusiones antes de imagen. Identidad SALY vigente, tipografías acreditadas o BLOCK. Texto elegido vincula aunque opcional; congela líneas y reserva cajas para montaje.""",
        "## Identidad", _identity(p["ART_EXPLORATION_V3"]["identity"]),
        "## Conocimiento de arte", _knowledge(p["ART_EXPLORATION_V3"]),
        _stage(6, "Exploración de arte", seen["ART_EXPLORATION_V3"]),
        _stage(7, "Selección", seen["ART_SELECTION_V3"]),
        _stage(8, "Distribución", seen["LAYOUT_STUDY"], [
            "**Cada opción define:** " + _names(p["LAYOUT_STUDY"]["option_fields"]) + ".",
            "**Últimas piezas, que no se repiten:**\n\n" + _bullets(
                f"{r['piece']}: " + ", ".join(f"{TRAIT_NAMES[k]} {v}" for k, v in r["traits"].items())
                for r in p["LAYOUT_STUDY"]["recent_layouts"]),
            "Registra distribuciones={elegida,opciones:[{name,boxes}],decisiones:{nombre:{razon,medida,valor,dimensiones,medidas,tradeoff}}}; dimensiones explica por cada clave del marco: función estratégica, recorrido/competencia, vínculo/vacíos, contraste y seguridad. medidas contiene medidas_distribucion completa reproducida, tradeoff identifica concretamente lo que cada opción gana y cede. Compara las medidas y exclusiones por opción; la elegida coincide con plano. Prueba firma según intención; sin esquina fija. Reserva fondo que satisfaga cada referencia de contraste."]),
        _stage(9, "Plano", seen["ART_BLUEPRINT"]),
        "**Contraste obligatorio [foto/juicio;protagonista_visual,lectura_rival]** En foto aislada identifica qué acción o conflicto domina, qué evidencia lo diferencia y qué elemento contextual compite. El gesto distingue conflicto y desenlace y responde al titular. Si domina otra situación, o una lectura rival explica igual lo visible, reexplora. La presencia de todos los objetos no prueba jerarquía.",
        "Antes de aprobar el plano, registra prevision=prever_distribucion(plano,archivos,familia) y revisa grupos, espacios y firma con cajas visibles exactas. Conserva campaña/situación; titular no suple gesto. Foco delimita protagonista, no toda foto. Distancia/alineación/reserva no prueban grupo ni integración.",
        "Sigue con la parte 3: `" + FOLDER + FILES[2] + "`."]) + "\n"
    three = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 3: revisión e imagen",
        _stage(10, "Lectura en frío", seen["COLD_READ"], [
            "Aquí todo ocurre en la misma conversación, así que esta lectura no es de otra persona: dilo en el cierre. Escríbela antes de "
            "revisar y no la cambies después."]),
        _stage(11, "Revisión del plano", seen["SPECIALIZED_REVIEW"], [
            "**Preguntas de composición**\n\n" + _bullets(p["SPECIALIZED_REVIEW"]["composition_questions"].values()),
            "**Lista de fallas**\n\n" + _rubric(p["SPECIALIZED_REVIEW"])]),
        'Evidencia VIS: {"VIS-D03.01":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia"],"VIS-D03.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:espacio"],"VIS-D03.03":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia","pieza:espacio"],"VIS-D08.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:funcion_marca","pieza:asociacion_marca","pieza:orden_atencion","pieza:competencia_visual","pieza:legibilidad_marca","pieza:zonas_seguras"]}',
        """## Puerta antes de generar

Cruza lectura, rúbrica, plano y checklist antes de generar; las comprobaciones que requieren PNG quedan vinculadas al cierre de imagen, no se declaran verificadas antes del render.

Omisión, contradicción o prueba inviable: BLOCK, corrige origen hasta tres veces.

Congela pedido, criterios y plano antes del prompt. Traza cada criterio a generación, montaje o revisión. Conserva versión entre intentos. Ante nuevo pedido archiva y revalida.""",
        '**Contraste obligatorio [pieza/juicio;lectura_conjunta,jerarquia]** La lectura conjunta conserva la situación protagonista y los aportes de texto y foto; lo que se mira primero y se recuerda no desplaza el mensaje por un detalle contextual.\n\n**Contraste obligatorio [pieza/juicio;agrupacion,espacio]** La firma pertenece al recorrido; vacíos útiles, vínculo perceptible obligatorio.\n\n**Contraste obligatorio [pieza/juicio;funcion_marca,asociacion_marca]** Firma cumple objetivo y relación con público; asociación marca-solución perceptible, sin asumir rechazo/recordación medidos.\n\n**Contraste obligatorio [pieza/juicio;orden_atencion,competencia_visual]** Orden observado y peso de marca responden al propósito y recorrido elegido; no compiten injustificadamente.\n\n**Contraste obligatorio [pieza/juicio;legibilidad_marca,zonas_seguras]** Logo/textos legibles en contexto y elementos críticos fuera de exclusiones del canal, según marco y soporte reproducido; comprueba exclusiones por rol. Cada color de firma cumple su referencia cuantitativa.',
        delivery_contract(one, two),
        "## Generación\n\nFoto generada es borrador; sin `pieza.png` compuesto no hay entrega.\n\n" + _bullets([
            "Mantén los borradores internos. No los adjuntes ni enlaces. Si la interfaz los previsualiza automáticamente, distingue esa vista de la entrega.",
            "Genera solo la foto. Rechaza letras, botones o marcas incrustadas.",
            "Ejecuta el bloque de abajo y llama a `montaje = componer(version, intento, foto, ruta, archivos, cerrar)`. Usa rutas distintas para foto y pieza.png. El retorno de cerrar por sí solo nunca autoriza la entrega.",
            "Ejecuta al obtener foto, reproduce puntos exactos; si contiene logo generado, rechaza, no lo tapes.",
            "Si no puedes abrir o componer el archivo, bloquea la entrega e indica la causa.",
            f"Revisa `pieza.png` en privado. Tienes hasta {MAX_ATTEMPTS} imágenes por pieza: si la revisión encuentra un "
            "defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos."])
        + "\n\n```python\n" + logo_code() + "\n\n# cerrar(\"generada.png\", \"pieza.png\", [x, y, ancho])\n```",
        "## Revisión de la imagen\n\n1. Extrae antes de consultar esperados, sin veredicto. Zonas declaradas por contrastes y Evidencia VIS: texto aislado (transcripción, lectura, aportes); foto aislada (acción dominante, objetos, gestos, emoción, conflicto/desenlace, rival cotidiano); pieza (lectura, atención, competencia, asociación, firma/vacíos y seguridad). Soporte: medidas y recibos; hechos distribucion/plano y distribucion/render desde montaje[\"distribucion\"] y montaje[\"render\"], zona=ID, observado=json.dumps(valor,sort_keys=True,ensure_ascii=False). Render mide cajas, foco declarado se verifica visualmente. Guarda lectura=observar(montaje,hechos) con huella; cada ID: vista,zona,observado,incidencias. Registra cada incidencia adversa o insuficiencia como {tipo: DEFECTO o NO_VERIFICADO, detalle: hecho concreto}; no conviertas el defecto en texto favorable ni borres incidencias para lograr PASS. Lista vacía solo tras una revisión sin incidencias. Para firma y espacio describe grupos por proximidad relativa, ejes, recorrido, qué queda desconectado, vacío con función y vacío sin función; compara el render con medidas y alternativas del plano. No sustituyas el vínculo por solape, tamaño o contraste. Si hay duda, registra NO_VERIFICADO y corrige origen. Mismo contexto, no independencia.\n2. Sin editar contrasta cada criterio/VIS con esperado congelado, método, tolerancia y referencias de su vista (una para literal). Compara alternativas y cuatro dimensiones; verifica rival/protagonista. No PASS por defecto. En zonas declaradas pasa hallazgos={id_hecho:{razon,coincide,brecha}} para cada referencia; conjunción determina veredicto. True: prueba, brecha None; False: defecto (rival igualmente plausible, contexto dominante o firma huérfana/vacío inútil); None: evidencia faltante. Si incompleta, repite extracción/evaluación. El juez interpreta; código valida vínculos, estados y literales.\n3. Guarda por ID en resultados/juicio VIS. Exige PASS de entrega(version,intento,ruta,resultados,montaje,juicio,foto,archivos,cerrar,lectura). Nueva lectura por intento. Excepciones bloquean. Preguntas previas:\n\n" + _bullets(_qa_questions(True).values()),
        "Compara la imagen con el plano, parte por parte: escribe para el foco, el logo, cada texto y el botón "
        "[x, y, ancho, alto] como quedó y como estaba planeado. Es un defecto si falta, si se corrió más de "
        f"{round(image_check.MOVED_MAX * 100)} % del lado del lienzo o si creció más de {image_check.SIZE_RANGE[1]:g} veces. "
        "Si toda la pieza subió o bajó junta, en el mismo orden y sin acercarse a los bordes, descuenta ese movimiento: mira qué parte se separó de las demás.".replace("1.6", "1,6"),
        "Mide cada texto sobre su fondo real: al menos 4,5 a 1, "
        f"o 3 a 1 si el texto mide {round(image_check.LARGE_TEXT_PX * 1080 / image_check.PHONE_WIDTH)} px o más en la pieza. "
        "Sin medida: NO VERIFICADO. Para firma usa render.contraste_logo: núcleo opaco por color, fondo antes de montar y color final; guarda cada valor en soporte:contraste_logo_<hex> como JSON ordenado. Un faltante o valor inferior bloquea, aunque visualmente parezca legible.",
        "Di qué tres partes se miran primero, en orden, y si coincide con el orden del plano.",
        "Empieza por la carga y la competencia, con números: palabras, bloques, tamaño del segundo texto frente al titular, "
        "ancho del logo y qué compite. No escribas PASS sin la medida o el hecho que lo prueba. Si algo se puede quitar sin "
        "perder la oferta, la acción o la condición, es un defecto.",
        "Transcribe todos los textos tal como se ven y compáralos con el copy aprobado, letra por letra. Un texto distinto, "
        "ausente o extra es un defecto. Si hay defectos, márcala como no aceptada y di en una línea qué cambiarías, en el "
        "plano o en el prompt. No la presentes como lista.",
        "Corrige un defecto principal por intento: ausencias, legibilidad, narrativa, tipografía/borde, posición, atención. Si falla narrativa vuelve a 9 y cambia escena. Conserva aciertos y compara intentos.",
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
