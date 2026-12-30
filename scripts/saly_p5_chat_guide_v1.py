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
CAPS = "scripts/saly_p5_chat_contract_v1.json"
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
    # Exact official outline, transported as compressed data instead of thousands
    # of numerical points in the human guide. Existing raster and provenance remain unchanged.
    import base64,zlib
    parts=[(p["color"],p["hole"],p["points"]) for p in d["parts"]]
    payload=base64.b85encode(zlib.compress(json.dumps(parts,separators=(",",":")).encode(),9)).decode()
    return f"import base64, json, zlib\nTAMANO = ({d['size'][0]}, {d['size'][1]})\nPARTES_DATA = {payload!r}\nPARTES = json.loads(zlib.decompress(base64.b85decode(PARTES_DATA)))\n\n{LOGO_CODE}"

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


def stage_contract(pending, fields):
    """Use the official accepted response shape, not its fixture values. Chat projection
    differences are declared here at the adapter, not in the admission engine."""
    from test_saly_p5_chain_v1 import P5RunTest
    stage=pending["stage"]
    example=P5RunTest("test_request_is_the_only_input").situation_fixture()[0][stage]
    types={k:{"tipos":[type(example[k]).__name__],"contenido":bool(example[k])} for k in fields}
    # The chat renderer consumes role-keyed copy/layers and a dynamic checklist, not
    # the serialized chain layer/list and VIS-only response. These are adapter shapes.
    variations={"COPY":{"claims":["list","dict"]},
                "ART_BLUEPRINT":{"layers":["dict"],"exploration":["list","dict"],"direction":["dict","str"],
                                 "artistic_vision":["dict","str"],"atlas_application":["dict","str"]},
                "SPECIALIZED_REVIEW":{"criteria":["list"]}}
    for k,t in variations.get(stage,{}).items():
        types[k]["tipos"]=t
    for k in ("pending","issues","misreads"):
        if k in types: types[k]["contenido"]=False
    for k in ("question","remove"):
        if k in types: types[k]["tipos"]=["NoneType","str"]
    result={"salidas":types,"rol":stage}
    payload=pending["request"]["payload"]
    if stage=="SITUATION":
        result.update(vinculos=[{"salida":[k],"plano":[k]} for k in ("situation_id","brief")])
    elif stage=="IDEA":
        result.update(colecciones={"ideas":payload["idea_fields"],"headlines":payload["headline_fields"]},
                      selecciones=[{"valor":"chosen","coleccion":"ideas","clave":"name"},{"valor":"headline","coleccion":"headlines","clave":"text"}])
    elif stage=="COPY":
        result.update(slots=payload["slots"])
    elif stage=="LANGUAGE_REVIEW":
        result.update(decisiones=[{"ruta":["verdict"],"aceptados":[k for k in payload["verdicts"] if k!="RETURN_TO_COPY"]}],
                      lenguaje=True)
    elif stage=="STRATEGY":
        result.update(continuidad={k:"SITUATION/"+k for k in ("situation_id","moment","worker_today","feeling")})
    elif stage=="ART_EXPLORATION_V3":
        result.update(colecciones={"territories":payload["territory_fields"]})
    elif stage=="LAYOUT_STUDY":
        result.update(estudio="options")
    elif stage=="ART_BLUEPRINT":
        result.update(plano="layers",eleccion="layout_choice")
    elif stage=="COLD_READ":
        result.update(proyeccion=["capas","logo","foco","prevision","escena_visible"],lectura=True)
    elif stage=="SPECIALIZED_REVIEW":
        result.update(checklist="criteria",revision="composition_review",vis_diferidos=sorted(set(pending["request"]["payload"]["future_facet_criteria"])-set(pending["request"]["payload"]["required_current_criteria"])),decisiones=[{"ruta":["composition_review","veredicto"],"aceptados":["PASS"]}],
                      sin_fallas=[["composition_review","fallas"]])
    elif stage=="ART_SELECTION_V3":
        result.update(vinculos=[{"salida":["selected"],"plano":["territorio_elegido","name"]}],territorio=True)
    if stage=="LANGUAGE_REVIEW":
        result["vinculos"]=[{"salida":["copy"],"plano":["copy_aprobado"]}]
    return result


def spatial_capacity():
    """Transport the existing canonical pure checks with their original constants.
    No parallel implementation or new threshold."""
    import inspect
    import saly_creative_situations_v1 as sit
    import saly_p5_layout_v1 as lay
    from saly_creative_blueprint_handoff_v1 import observed_composition_family
    pieces=["import unicodedata", "spatial_traits=traits; spatial_changed=changed; spatial_same_layout=same_layout"]
    for name in ("SIDE_OVERLAP","CHAR_WIDTH","MARGIN_MIN","HEADLINE_MIN","TEXT_MIN","EDGE_TOLERANCE","TEXT_GAP_MIN","APART","ACTION_KEYS"):
        pieces.append(name+"="+repr(getattr(sit,name)))
    pieces.append("_STOP="+repr(sorted(sit._STOP)))
    pieces.append(next(line for line in inspect.getsource(sit).splitlines() if line.startswith("EDGES = ")))
    for name in ("_norm","_words","_stems","_near_same","_note","_require","_span","_joined","_lines","_rows","check_edge_and_gaps"):
        pieces.append(inspect.getsource(getattr(sit,name)))
    for name in ("RESPONSE","DECISION","OPTION_FIELDS","SCENE_FIELDS","MIN_OPTIONS","MAX_OPTIONS","FOCUS_COVER_MAX","CHOICE"):
        pieces.append(name+"="+repr(getattr(lay,name)))
    for name in ("HISTORY_PATH","RECENT_PIECES"):
        pieces.append(name+"="+repr(getattr(lay,name)))
    for name in ("check_history","history_rows"):
        pieces.append(inspect.getsource(getattr(lay,name)))
    pieces.append(inspect.getsource(observed_composition_family))
    for name in ("_family","traits","changed","same_layout","measures","_numbers","_check_boxes","_check_texts_fit","diagnose_study","accept_study"):
        source=inspect.getsource(getattr(lay,name))
        if name=="_family":
            source=source.replace("    from saly_creative_blueprint_handoff_v1 import observed_composition_family\n","")
        pieces.append(source)
    return "\n".join(pieces)


def cold_capacity():
    import inspect
    import saly_p5_cold_read_v1 as cold
    import saly_creative_situations_v1 as sit
    return "\n".join(["RESPONSE="+repr(cold.RESPONSE),"KINDS="+repr(cold.KINDS),
                       *[inspect.getsource(getattr(sit,k)) for k in ("_note","_require")],
                       inspect.getsource(cold.accept_cold_read),inspect.getsource(cold.contradicted)])


def _stage(number, title, pending, extra=()):
    fields = [f for f in pending["request"]["payload"]["response_fields"] if f not in BINDING]
    schema = "Contrato de etapa: " + pending["stage"]
    if pending["stage"] in CHAT_STAGES:
        return "\n\n".join([f"## Etapa {number}. {title}", chat_text(pending["stage"], _instruction(pending)), *extra, schema])
    return "\n\n".join([f"## Etapa {number}. {title}", _instruction(pending),
                        "**Salida:** consulta los campos del contrato de esta etapa.", *extra, schema])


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
    reference_roles = [r for r in ("white", "tech") if r in identity["colors"]]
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


def delivery_contract(one, two, capacities):
    from hashlib import sha256
    script = "scripts/saly_p5_chat_delivery_v1.py"
    source = (ROOT / script).read_bytes()
    pins = [sha256(data).hexdigest() for data in (source, one.encode(), two.encode(), capacities.encode())]
    return DELIVERY.format(script=script, caps=CAPS,pins=repr(pins))


DELIVERY = '''Conserva las tres guías completas del mismo commit en guias, en orden. Lee `{script}` de ese commit como bytes en programa y `{caps}` como bytes en capacidades. El segundo archivo transporta contratos y funciones originales de código, no instrucciones creativas nuevas. Verifica antes de ejecutar:

```py
from hashlib import sha256
if [sha256(b).hexdigest() for b in (programa, guias[0].encode(), guias[1].encode(), capacidades)] != {pins}:
    raise ValueError("Fuentes distintas")
exec(programa)
```

Fuente: `fuentes(guias,pedido,plano)`. Hereda obligatoriedad del pedido, roles adoptados, identidad, campaña y guía/línea. Coteja campaign/situation_id con brief. Criterios exclusivos por fuente logo/contraste/, campaña/ activa y cada `contrastes(...)`: esperado/vista/modo/zonas exactos, sin debilitar.

Carga `catalogo_etapas(guias)`. Por actividad registra insumos, salidas, aportes, porque, observado, evidencia [{{tipo: entrada/salida/aporte,ruta:[clave,...],valor}}] vinculada a entrada y salida, incidencias tipadas (DEFECTO/NO_VERIFICADO con detalle), contraste={{estado: VERIFICADO/DEFECTO/NO_VERIFICADO/DIFERIDO, prueba, rival, brecha}}. VERIFICADO exige prueba que discrimina el rival; lista vacía no prueba PASS. DIFERIDO exige prueba pendiente y criterio obligatorio con origen exacto (o VIS de cierre); no es PASS de actividad. Justifica condiciones inaplicables con hecho. Conserva alternativas y descartes.

Ejecuta `evaluar_etapa(guias,pedido,recorrido,salida,aporte_plano,filas)` antes de avanzar. Filas por ID, insumos/salidas/aportes son listas de claves aceptadas. BLOCK: conserva intento, corrige origen, invalida sucesores. Recorrido final: once recibos PASS sucesivos; sus aportes reconstruyen el plano. `congelar(guias,pedido,criterios,plano,archivos,recorrido)` antes del prompt; criterios idénticos a etapa 11. Criterio: id, origen (lista), etapa, requisito, aplicabilidad, esperado, tolerancia (null si inaplicable), metodo, evidencia, correccion, vista, modo. Literal = transcripción exacta; juicio = interpretación/medidas justificadas.

Plano: escena_caja [x,y,ancho,alto] de la opción elegida, fondo_escena si es parcial (rol autorizado), logo [x,y,ancho], accion (color), capas por rol con texto, lineas, peso, px, color, caja [x,y,ancho,alto], borde left/right/center, espacio interlineal, tratamiento FILLED/OUTLINE. Archivos vincula peso a TTF oficial por huella. `prevision=prever_distribucion(plano,archivos,familia)`: cajas visibles exactas y esqueleto sin foto; no verifica foto. Sin fuente tipográfica acreditada: BLOCK.

## Prompt de imagen

Solo foto 4:5: escena, gesto, indicio de solución, proporciones, luz, foco, encuadre. Conserva las coordenadas del foco en el lienzo; si escena_caja es parcial, la composición conserva únicamente esa ventana sin reescalar ni desplazar el foco y el resto usa el fondo del plano. Protege cajas con superficie natural lisa; sin texto, logo, botón, gráficos, marcas.'''


def generated_contract(seen):
    return json.dumps({"etapas":{role:stage_contract(item,[k for k in item["request"]["payload"]["response_fields"] if k not in BINDING]) for role,item in seen.items()},
                       "espacial":spatial_capacity(),"lectura":cold_capacity()},ensure_ascii=False,sort_keys=True,separators=(",",":"))+"\n"


def build(include_contract=False):
    """file name -> text; the same sources always give the same bytes."""
    from saly_language_review_v1 import prohibited_terms
    from saly_p5_official_sources_v1 import load
    from saly_p5_executor_v1 import _qa_questions
    from saly_creative_cognition_v44 import MAX_ATTEMPTS
    import saly_creative_situations_v1 as sit
    seen = packets()
    capacities=generated_contract(seen)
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
            "Haz las etapas en orden y luego la imagen, sin pedir aprobaciones intermedias. Antes de avanzar ejecuta evaluar_etapa; solo PASS permite consumir la salida; conserva también intentos BLOCK. Cita solo entradas necesarias, con vínculo exacto.",
            "Cumple de verdad cada rol. Al revisar, busca fallas; no apruebes tu propio trabajo por defecto.",
            "Usa fuentes y validador vigentes; conserva recibos y muestra tabla si se solicita. Los intentos bloqueados conservan su diagnóstico reproducible y sus alternativas reutilizables; no repitas la generación sin corregir la causa.",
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

En 6–9 conserva fuentes, elecciones y descartes. Compara medidas completas, grupos, ejes, vacíos por función y firma con mensaje/acción/foco; cajas visibles versus reservas. Alternativa superior o vínculo sin evidencia: vuelve a distribución. Registra gesto/objeto, capa/función, literal/activo, caja y restricciones. Tipografía oficial acreditada; texto adoptado vincula incluso opcional. Congela líneas y cajas.""",
        "## Identidad", _identity(p["ART_EXPLORATION_V3"]["identity"]),
        "## Conocimiento de arte", _knowledge(p["ART_EXPLORATION_V3"]),
        _stage(6, "Exploración de arte", seen["ART_EXPLORATION_V3"]),
        _stage(7, "Selección", seen["ART_SELECTION_V3"]),
        _stage(8, "Distribución", seen["LAYOUT_STUDY"], [
            "**Cada opción define:** " + _names(p["LAYOUT_STUDY"]["option_fields"]) + ".",
            "Referencia historial: " + json.dumps({"ruta":__import__("saly_p5_layout_v1").HISTORY_PATH,"sha256":__import__("hashlib").sha256((ROOT/__import__("saly_p5_layout_v1").HISTORY_PATH).read_bytes()).hexdigest()},sort_keys=True),
            "Resuelve el histórico de la referencia del mismo commit leído, no de ejemplos de la guía. Registra historial_distribucion=historial_layout(contenido,revision), con el JSON íntegro de esa lectura y el SHA del commit; contrasta su huella con la lectura autenticada y la referencia generada. Si diverge, actualiza la fuente/guía por su ruta, no sustituyas ni vacíes el histórico. Mantén las últimas piezas según el límite de la fuente y no declares una pieza no terminada como histórica.",
            "Antes de elegir, identifica en cada territorio gesto/foco, dirección de mirada, área legible y recorrido; explica cómo cada propuesta responde a un atributo distinto del territorio y cómo cambia la jerarquía. No copies coordenadas de otro pedido ni justifiques con sinónimos la misma causa.",
            "Ejecuta diagnostico_distribucion(guias,plano,options) antes de elegir; guarda el informe completo por intento, incluyendo medidas, rasgos, comparaciones históricas, pares y defectos. Un índice viable no equivale a un conjunto viable. Recupera opciones individualmente viables, corrige o sustituye las incompatibles y vuelve a medir todo el conjunto con la misma fuente y los mismos controles. No cambies el histórico, el umbral ni la causa solo para conseguir PASS. No reintentes sin delta causal. Conserva el diagnóstico PASS exacto en preflight_distribucion del aporte de etapa 8; el código lo reproduce.",
            "Distribuciones={elegida,opciones:[{name,born_from,gives_up,boxes}],decisiones:{nombre:{razon,medida,valor,dimensiones,medidas,tradeoff}}}. options idéntico a opciones. scene y focus según estudio original; medidas completas reproducidas; cuatro dimensiones del marco y pérdida concreta por alternativa. Guarda copy_aprobado en 4, territorio_elegido en 7 (SCENE_FIELDS, mismo nombre), layers=capas y escena_visible como campos descriptivos sin motivos. analisis_opciones por opción y analisis_visible para cajas visibles: grupos (roles cubiertos una vez), vacios (mayor caja vacía), dimensiones (del marco). Cada entrada: observado, funcion, rival, estado SUSTENTADO/DEFECTO/NO_VERIFICADO, evidencia [{ruta,valor}] exacta de medidas/cajas/marco. Firma agrupada: relación medida con ancla; firma sola: función del marco evidenciada. Elegida sin sustento: reexplora. Descartadas pueden fallar. Contrasta exclusiones, reserva/visible y fondo por componente de logo."]),
        _stage(9, "Plano", seen["ART_BLUEPRINT"]),
        "**Contraste obligatorio [foto/juicio;protagonista_visual,lectura_rival]** En foto aislada identifica qué acción o conflicto domina, qué evidencia lo diferencia y qué elemento contextual compite. El gesto distingue conflicto y desenlace y responde al titular. Si domina otra situación, o una lectura rival explica igual lo visible, reexplora. La presencia de todos los objetos no prueba jerarquía.",
        "**Contraste obligatorio [foto/juicio;aporte_foto,desenlace]** El gesto u objeto visible aporta la información adoptada por la exploración, y el indicio de salida previsto se distingue del conflicto sin inventar beneficios. El criterio se deriva de los elementos elegidos, no de objetos predefinidos.",
        "Conserva escena_caja y foco del estudio elegido, también si la foto ocupa una parte del lienzo. Si escena_caja es parcial, define fondo_escena={rol,color} con un rol de fondo admitido por identidad y vincula esa superficie a la revisión; no sustituyas la familia al montar. En esta guía de foto publicitaria no se admite escena nula. Los textos que queden fuera de escena deben conservar continuidad óptica, no convertirse en franjas. Antes de aprobar el plano, registra prevision=prever_distribucion(plano,archivos,familia) y revisa grupos, espacios y firma con cajas visibles exactas. Conserva campaña/situación; titular no suple gesto. Foco delimita protagonista, no toda foto. Distancia/alineación/reserva no prueban grupo ni integración.",
        "Sigue con la parte 3: `" + FOLDER + FILES[2] + "`."]) + "\n"
    three = notice + "\n\n".join([
        "# Guía P5 para ChatGPT, parte 3: revisión e imagen",
        _stage(10, "Lectura en frío", seen["COLD_READ"], [
            "Usa solo pieza_prevista, con textos, cajas visibles, tamaños y escena visible prevista. Ejecuta el contrato de lectura en frío original; foto es la clave del foco del lector. Distingue lectura anticipada de imagen comprobada. No uses decisiones, racionales ni autocrítica como evidencia. Aquí todo ocurre en la misma conversación, así que esta lectura no es de otra persona: dilo en el cierre. Escríbela antes de "
            "revisar y no la cambies después."]),
        _stage(11, "Revisión del plano", seen["SPECIALIZED_REVIEW"], [
            "**Preguntas de composición**\n\n" + _bullets(p["SPECIALIZED_REVIEW"]["composition_questions"].values()),
            "**Lista de fallas**\n\n" + _rubric(p["SPECIALIZED_REVIEW"])]),
        'Evidencia VIS: {"VIS-D03.01":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia"],"VIS-D03.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:espacio","pieza:analisis_perceptivo"],"VIS-D03.03":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia","pieza:espacio"],"VIS-D08.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:analisis_perceptivo","pieza:funcion_marca","pieza:asociacion_marca","pieza:orden_atencion","pieza:competencia_visual","pieza:legibilidad_marca","pieza:zonas_seguras"]}',
        """## Puerta antes de generar

Cruza lectura, rúbrica, plano y checklist antes de generar; composition_review contiene veredicto PASS, fallas [], lectura idéntica a etapa 10 y medidas idénticas a prevision.medidas y analisis idéntico a analisis_visible; las comprobaciones que requieren PNG quedan vinculadas al cierre de imagen, no se declaran verificadas antes del render.

Omisión, contradicción o prueba inviable: BLOCK, corrige origen hasta tres veces.

Congela pedido, criterios y plano antes del prompt. Traza cada criterio a generación, montaje o revisión. Conserva versión entre intentos. Ante nuevo pedido archiva y revalida.""",
        '**Contraste obligatorio [pieza/juicio;lectura_conjunta,jerarquia]** La lectura conjunta conserva la situación protagonista y los aportes de texto y foto; lo que se mira primero y se recuerda no desplaza el mensaje por un detalle contextual.\n\n**Contraste obligatorio [pieza/juicio;agrupacion,espacio,analisis_perceptivo]** La firma pertenece al recorrido; vacíos útiles, vínculo perceptible obligatorio.\n\n**Contraste obligatorio [pieza/juicio;funcion_marca,asociacion_marca]** Firma cumple objetivo y relación con público; asociación marca-solución perceptible, sin asumir rechazo/recordación medidos.\n\n**Contraste obligatorio [pieza/juicio;orden_atencion,competencia_visual]** Orden observado y peso de marca responden al propósito y recorrido elegido; no compiten injustificadamente.\n\n**Contraste obligatorio [pieza/juicio;legibilidad_marca,zonas_seguras]** Logo/textos legibles en contexto y elementos críticos fuera de exclusiones del canal, según marco y soporte reproducido; comprueba exclusiones por rol. Cada color de firma cumple su referencia cuantitativa.',
        delivery_contract(one, two, capacities),
        "## Generación\n\nLa foto generada es un borrador sin logo; compón `pieza.png` y sin ese archivo no hay entrega. Aplica el logo sin preguntar ni esperar a que te lo pidan.\n\n" + _bullets([
            "Mantén los borradores internos. No los adjuntes ni enlaces. Si la interfaz los previsualiza automáticamente, distingue esa vista de la entrega.",
            "Genera solo la foto. Rechaza letras, botones o marcas incrustadas.",
            "Ejecuta el bloque de abajo y llama a `montaje = componer(version, intento, foto, ruta, archivos, cerrar)`. Usa rutas distintas para foto y pieza.png. El retorno de cerrar por sí solo nunca autoriza la entrega.",
            "Ejecuta al obtener foto, reproduce puntos exactos; si contiene logo generado, rechaza, no lo tapes.",
            "Si no puedes abrir o componer el archivo, bloquea la entrega e indica la causa.",
            f"Revisa `pieza.png` en privado. Tienes hasta {MAX_ATTEMPTS} imágenes por pieza: si la revisión encuentra un "
            "defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos."])
        + "\n\n```python\n" + logo_code() + "\n\n# cerrar(\"generada.png\", \"pieza.png\", [x, y, ancho])\n```",
        "## Revisión de la imagen\n\n1. Extrae sin esperados ni veredicto: texto aislado (transcripción, lectura, aportes); foto (acción dominante, objetos, gestos, emoción, conflicto/desenlace, rival); pieza (atención, competencia, agrupación, firma, asociación, vacíos y seguridad). Soporte: montaje[\"distribucion\"] y montaje[\"render\"] como hechos distribucion/plano y distribucion/render, observado=json.dumps(valor,sort_keys=True,ensure_ascii=False). Foco: comprueba visualmente. Hechos por ID: vista,zona,observado,incidencias,atributos. Atributos por criterio/VIS: valor observado (presencia/ausencia, literal, medida o null), evidencia concreta, limitacion (null o descripción). Incidencias globales solo integridad; cada defecto de criterio en su atributo. No uses veredictos como observación. Guarda `lectura=observar(montaje,hechos)` inmutable. En pieza:analisis_perceptivo, observado=JSON del análisis visto (grupos/vacios/dimensiones), respaldado por render, no copies plan. Describe vínculo real, recorrido, competencia y función de cada vacío; proximidad, contraste o tamaño no prueban integración. Sin sustento: BLOCK. Mismo contexto.\n2. Contrasta cada criterio/VIS con esperado congelado, método, tolerancia y referencias de su vista (una para literal). `comparar(..., atributo=ID, hallazgos={id_hecho:{razon,coincide,brecha}})`; la conjunción y atributos determinan veredicto. True exige prueba; False defecto; null evidencia ausente. Revisa alternativas, cuatro dimensiones, protagonista y rival. No edites extracción para aprobar. El juez interpreta; código valida enlaces, estados y literales.\n3. Resultados/juicio VIS por ID; `entrega(version,intento,ruta,resultados,montaje,juicio,foto,archivos,cerrar,lectura)` debe dar PASS. Nueva extracción por intento. Excepción: BLOCK. Preguntas previas:\n\n" + _bullets(_qa_questions(True).values()),
        "Compara foco, logo, textos y botón: "
        "[x, y, ancho, alto] real versus plano. Defecto: ausente, desplazado más de "
        f"{round(image_check.MOVED_MAX * 100)} % del lado del lienzo o si creció más de {image_check.SIZE_RANGE[1]:g} veces. "
        "Descuenta desplazamiento conjunto si conserva orden y márgenes; detecta separación relativa.".replace("1.6", "1,6"),
        "Texto sobre fondo real: 4,5 a 1, "
        f"o 3 a 1 si el texto mide {round(image_check.LARGE_TEXT_PX * 1080 / image_check.PHONE_WIDTH)} px o más en la pieza. "
        "Sin medida: NO VERIFICADO. Firma: render.contraste_logo (núcleo por color, fondo y final); soporte:contraste_logo_<hex> JSON ordenado. Valor inferior o faltante bloquea.",
        "Di qué tres partes se miran primero, en orden, y si coincide con el orden del plano.",
        "Carga y competencia: palabras, bloques, segundo texto/titular, "
        "ancho de logo, competencia. PASS requiere prueba. Defecto si se puede quitar sin "
        "perder oferta, acción o condición.",
        "Transcribe y compara letra por letra con copy aprobado. Distinto, "
        "ausente o extra: defecto. No aceptar; explica corrección de "
        "plano o prompt.",
        "Corrige un defecto principal por intento: ausencias, legibilidad, narrativa, tipografía/borde, posición, atención. Si falla narrativa vuelve a 9 y cambia escena. Conserva aciertos y compara intentos.",
        "## Cierre\n\nSolo con `pieza.png` a la vista y PASS de toda obligación congelada. DEFECTO, faltante o NO VERIFICADO obligatorio bloquea. Reevalúa tras corregir; agotados intentos, informa pendientes sin imagen. PASS: adjunta solo PNG revisado. Resume:\n\n" + _bullets([
            "Situación y titular elegidos.", "Acción: qué pide, dónde se hace y si SALY ya se lanzó, según la ficha.", "Textos finales.",
            "Copy de la publicación, si es para Instagram o Facebook: la condición completa primero y luego los textos aprobados.",
            "Distribución elegida y por qué, en una línea.",
            "Qué corregiste en el plano antes de generar, cuántas imágenes generaste y qué cambió en cada una.",
            "Logo aplicado y verificado en el archivo entregado.",
            "Letra: acredita por capa familia, peso, tamaño y huella del archivo realmente usado en el montaje reproducido.",
            "Medidas: palabras, bloques, segundo texto frente al titular y ancho del logo.",
            "Defectos, del más grave al más leve. El tamaño del lienzo va al final, como nota de entrega: no decide el veredicto.",
            "«Prueba creativa: revisada por GPT, sin ejecutar la cadena P5 completa»."])]) + "\n"
    result=dict(zip(FILES, (one, two, three)))
    if include_contract: result[CAPS]=capacities
    return result


def stale():
    """Names of the committed files that differ from what the sources give now."""
    return [n for n, text in build(include_contract=True).items()
            if not (ROOT / (n if n==CAPS else FOLDER+n)).is_file() or (ROOT / (n if n==CAPS else FOLDER+n)).read_text(encoding="utf-8") != text]


if __name__ == "__main__":
    if sys.argv[1:] == ["write"]:
        (ROOT / FOLDER).mkdir(parents=True, exist_ok=True)
        for name, text in build(include_contract=True).items():
            (ROOT / (name if name==CAPS else FOLDER+name)).write_text(text, encoding="utf-8")
            print(name, len(text))
    elif sys.argv[1:] == ["check"]:
        late = stale()
        print("P5_CHAT_GUIDE:", "STALE " + ", ".join(late) if late else "CURRENT")
        sys.exit(1 if late else 0)
    else:
        sys.exit(__doc__)
