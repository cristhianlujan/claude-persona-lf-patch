"""Candidate handoff adapter: strategy -> existing visual blueprint -> identity.
No new renderer, model invocation, asset production or quality approval.
"""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import sys
from saly_creative_contract_v4 import canonical, require, LOGO_SHA
from saly_visual_director_v44 import strategy_packet, accept_strategy

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "sandbox/creative_factory"))
sys.path.insert(0, str(ROOT / "sandbox_runs/saly_v04_final/sdk/visual_engine"))
from art_direction_preflight_v1 import preflight
from supabase_manifest_resolver import resolve, palette, composition, operational_ui, advertising_direction
from cta_treatment import contract as cta_contract, validate as validate_cta

STAGES = (
    ("INTAKE", "analista", "texto o brief", "brief suficiente", "creative_skill_prepare_v1 / issue #5994"),
    ("STRATEGY", "estratega creativo", "brief", "estrategia", "saly_visual_director_v44.accept_strategy"),
    ("ART_DIRECTION", "director de arte", "estrategia + identidad de consulta", "blueprint artístico", "CREATIVE_VISUAL_BLUEPRINT_V1 / preflight"),
    ("DESIGN_SYSTEM", "arquitecto de identidad", "blueprint + manifiesto", "vinculación de identidad y recursos", "supabase_manifest_resolver"),
    ("PRODUCTION", "diseñador / generador / compositor", "blueprint resuelto + recursos", "PNG + recibo", "graphical_handoff_candidate_v1 / compositor_core_v1"),
    ("QA", "juez visual y QA técnico", "PNG + brief + blueprint", "veredicto", "saly_creative_cognition_v44 / qa_checks"),
    ("REMEDIATION", "responsable de la etapa causante", "defectos y evidencia", "corrección + aprendizaje", "saly_creative_v44_pipeline / saly_creative_learning_v44"),
)

ART = """Desarrolla un concepto artístico completo a partir de la estrategia.
Explora territorios visuales diferentes y referencias si están disponibles; declara qué referencias realmente consultaste. No copies una pieza ni limites la creatividad a recetas del motor.
Selecciona y perfecciona una composición: narrativa, escena, estilo, iluminación, tipografía, color, jerarquía, ritmo, proporciones, espacio negativo, recorrido y recursos gráficos. Autocrítica antes de entregar.
Describe cada elemento en capas ordenadas de fondo a frente, con caja x,y,ancho,alto, función, tratamiento, roles de identidad y especificaciones tipográficas o de recurso. El orden de capas determina la profundidad; describe las relaciones y solapamientos intencionales. Conserva todo copy literal del brief una sola vez; logo oficial y CTA no se redibujan. Elige libremente la cantidad, disposición y tipo de recursos que aportan al mensaje.
Los roles de color y pesos de fuente de identidad se conocen como restricciones, no dictan la composición. Los recursos nuevos se solicitan a producción; no los declares disponibles. Devuelve el blueprint, no una imagen ni parámetros de una plantilla. No hagas QA independiente ni declares producción autorizada."""

def digest(x):
    return sha256(canonical(x)).hexdigest()

def seal(x):
    return {"payload": deepcopy(x), "sha256": digest(x)}

def note(x):
    return isinstance(x, str) and bool(x.strip())

def fields(x, keys, code):
    require(isinstance(x, dict) and set(x) == set(keys.split()), code)

def _identity_values(m):
    comp = composition(m)
    ui = operational_ui(m)
    advertising = advertising_direction(m)
    p = palette({"manifest": m}, advertising=advertising is not None)
    gov = m["$extensions"]["saly.governance"]
    require(gov["logo_sha256"] == LOGO_SHA and gov["dark_surface_max"] == 0
            and p["brand"] == "#00C853" and p["cta"] == "#008200", "BLUEPRINT_IDENTITY_DRIFT")
    p["on_cta"] = m["color"]["core"]["on_cta"]["$value"]["hex"]
    require(p["on_cta"] == "#FFFFFF", "BLUEPRINT_CTA_TEXT")
    weights = sorted(x["$value"] for x in m["font"]["weight"].values())
    require(weights == [400, 500, 600, 700], "BLUEPRINT_FONT_WEIGHTS")
    result = {"colors": p, "font_family": m["font"]["family"]["$value"],
            "font_weights": weights, "logo_sha256": LOGO_SHA,
            "constraints": {"dark_surface_max": 0, "campaign_secondary_max": gov["campaign_secondary_max"]},
            "manifest_revision": ui["version"] if ui else comp["version"] if comp else "BASE",
            "effect_authority": False}
    if advertising is not None:
        result["art_direction"] = deepcopy(advertising)
        result["manifest_revision"] = advertising["version"]
    return result


def verified_logo_locator(record, expected_sha):
    """Candidate snapshot of the approved registry row; bytes remain a production input."""
    import re
    fields(record,"asset_id code version_number filename provider file_id sha256 approval_status approval_reference source","BLUEPRINT_LOGO_LOCATOR_FIELDS")
    require(type(record["asset_id"]) is int and record["asset_id"]>0
            and record["code"]=="logo.primary.transparent" and type(record["version_number"]) is int
            and record["version_number"]>0 and record["filename"].endswith(".png")
            and record["provider"]=="GOOGLE_DRIVE" and record["approval_status"]=="APPROVED"
            and record["source"]=="saly.brand_assets"
            and re.fullmatch(r"[A-Za-z0-9_-]{10,}",record["file_id"] or "") is not None
            and note(record["approval_reference"]),"BLUEPRINT_LOGO_LOCATOR_INVALID")
    require(record["sha256"]==expected_sha,"BLUEPRINT_LOGO_LOCATOR_HASH")
    return {**deepcopy(record),"uri":"https://drive.google.com/file/d/"+record["file_id"]+"/view",
            "retrieval":"AUTHENTICATED_DRIVE_FILE_BYTES","bytes_verified":False}

def _advertising_identity(identity, manifest):
    """Owner-approved P5 candidate projection, not a change to shared identity."""
    colors=identity["colors"]
    # Reuse the validated palette; the two information tokens and Rewards border
    # are not yet projected by the common resolver.
    import re
    for role, group, token in (("info_bg","info","surface"),("info_fg","info","icon"),
                               ("rewards_line","saly_rewards","border")):
        node=manifest["color"]["ecosystem"][group][token]
        v=node["$value"]
        require(node["$type"]=="color" and v["colorSpace"]=="srgb"
                and re.fullmatch(r"#[0-9A-Fa-f]{6}",v["hex"]) is not None
                and v.get("alpha",1)==1 and len(v["components"])==3
                and all(abs(float(x)-int(v["hex"][i:i+2],16)/255)<=0.000001
                        for x,i in zip(v["components"],(1,3,5))), "P5_AD_COLOR_TOKEN")
        colors[role]=v["hex"].upper()
    # Coral remains in the shared manifest; it is not part of this approved ad palette.
    colors.pop("coral")
    identity["constraints"]={"scope":"P5_SOCIAL_ADVERTISING_CANDIDATE",
                             "solid_cta_roles":["cta","on_cta"],"contrast_required":True}
    identity["advertising_palette"]={
        "schema":"SALY_AD_PALETTE_V1",
        "backdrop_roles":sorted(colors),
        "guidance": {
            "brand":"Identidad transversal, verde SALY; no obliga a cubrir un porcentaje.",
            "lime":"Acento preferido en publicidad general y adelantos; también fondo si favorece el concepto.",
            "ink":"Institucional, confianza, contraste o fondo oscuro con lectura y logo protegidos.",
            "white/tech/line/secondary":"Neutros de apoyo, espacio y contraste, sin fondo obligatorio.",
            "cta/on_cta":"Acción oficial y texto blanco sobre acción sólida; mantener contrato CTA.",
            "plus_fg/plus_bg":"SALY Plus: valor adicional; verde y superficie suave.",
            "rewards_fg/rewards_bg/rewards_line":"Rewards: reconocimiento y recompensas; dorado y crema.",
            "benefits_fg/benefits_bg":"Beneficios: ventajas y experiencias; violeta y lavanda.",
            "info_fg/info_bg":"Información: educación u orientación; azul y celeste."
        },
        "instruction":"Elige colores según concepto, servicio, jerarquía y contraste; son roles orientativos, no combinaciones obligatorias. No hay límite de dos colores, cuotas porcentuales, máximo de acentos ni fondo blanco/tecnológico obligatorio. Los colores naturales de una escena no se limitan a tokens. Mantén reconocible SALY y legibles texto, CTA y logo; garantiza contraste local, especialmente sobre fondos oscuros. No impongas un color secundario si no aporta.",
        "effect_authority":False}
    return identity


def identity_context(raw, expected_sha, *, logo_asset=None, advertising_palette=False):
    """Explicit offline regression: a pinned file is not database identity."""
    require(isinstance(raw, bytes) and sha256(raw).hexdigest() == expected_sha, "BLUEPRINT_MANIFEST_HASH")
    m = json.loads(raw)
    require(operational_ui(m) is not None and composition(m) is not None, "BLUEPRINT_MANIFEST_VERSION")
    result={"scope": "CANDIDATE_MANIFEST_ONLY", "source": "PINNED_FILE_OFFLINE",
            "manifest_file_sha256": expected_sha, **_identity_values(m)}
    if advertising_palette and "art_direction" not in result:
        result=_advertising_identity(result,m)
    if logo_asset is not None:
        result["logo_locator"]=verified_logo_locator(logo_asset,result["logo_sha256"])
    return result


def resolve_identity(conn, *, version_id, context_id, expected_sha):
    """Use the existing P5 admission resolver; no fallback, no writes."""
    require(type(version_id) is int and version_id > 0 and type(context_id) is int and context_id > 0,
            "BLUEPRINT_EXPLICIT_CONTEXT_REQUIRED")
    require(isinstance(expected_sha, str) and len(expected_sha) == 64, "BLUEPRINT_EXPECTED_DB_HASH")
    r = resolve(conn, mode="EXPLORE", channel="SOCIAL", audience="ALL", device="ARTBOARD",
                target="PNG", version_id=version_id, context_id=context_id)
    require(r["standard_version_id"] == version_id and r["context_id"] == context_id
            and r["mode"] == "EXPLORE" and r["effect_authority"] is False
            and r["manifest_sha256"] == expected_sha, "BLUEPRINT_DB_RESOLUTION_DRIFT")
    return {"scope": "RESOLVED_EXPLORATORY", "source": "SUPABASE_RESOLVER",
            "standard_version_id": version_id, "context_id": context_id,
            "manifest_sha256": r["manifest_sha256"], "snapshot_sha256": digest(r["manifest"]),
            **_identity_values(r["manifest"])}


# Candidate methodology: no new governance gate, fixed aesthetic or provider.
ART_ENRICHED = """Actúa como director de arte senior. Tu trabajo es resolver la comunicación mediante una visión visual propia, no rellenar una retícula.
Primero desarrolla la idea y la experiencia perceptiva; explora territorios realmente distintos, combina conocimientos, cuestiona convenciones, compara beneficios y riesgos, considera alternativas contrafactuales y refina. La geometría se decide después de concebir la pieza.
Integra según pertinencia cinco capacidades: inteligencia creativa, sensibilidad estética, inteligencia compositiva, dirección escenográfica y traducción artística. Usa el atlas SALY y el método de la Fábrica como repertorio, no plantilla ni lista de efectos obligatorios. Una solución plana o tipográfica puede ser excelente si su intención lo justifica. No excluyas recursos por rutina ni por límites del compositor.
Resuelve la tensión, el recorrido ocular, el foco, el ritmo, la armonía, la relación de planos y los acentos que aporten al objetivo. Cuando la escena lo requiera, dirige luz, sombras, óptica, materialidad, atmósfera, expresión y perspectiva. Selecciona el lenguaje visual según el medio: una campaña publicitaria es una composición artística integral al servicio de su mensaje, no una interfaz de aplicación. En publicidad, integra antetítulos, mensajes secundarios y beneficios mediante relaciones tipográficas, espaciales y gráficas pertinentes; no los conviertas por defecto en etiquetas encapsuladas (pills), badges con checks, tarjetas o controles de UI. Distingue el acento principal, el comercial y el gráfico por su función: cada recurso debe contribuir al mensaje, a la identidad, al recorrido o a la tensión compositiva. Evalúa si un contenedor, icono, subrayado, curva u otro gesto tiene una función comunicativa, estética o compositiva concreta; si no la tiene, replantea su tratamiento. No prohíbas familias de recursos: elige libremente según la tesis, audiencia y soporte. En una interfaz operativa, conserva los componentes funcionales necesarios para la tarea, los estados y la accesibilidad. Fundamenta las decisiones pertinentes en style, hierarchy y visual_impact, y transmite al generador únicamente el tratamiento gráfico elegido.
Antes de cerrar la propuesta publicitaria, evalúa el conjunto a tamaño de lectura real: distingue saturación cromática (intensidad y extensión de color, competencia entre áreas) de saturación visual (densidad de información, cantidad y peso de focos, contenedores, iconos, texturas, contrastes y gestos). Examina respiración, agrupación semántica, proporciones, escala tipográfica, continuidad de la escena y recorrido hacia el CTA; no confundas espacio disponible con necesidad de llenarlo ni expresividad con acumulación. Compara el efecto perceptivo de mantener, integrar, reducir o retirar recursos redundantes. Detecta cuándo una acumulación de cápsulas, filas repetidas, bordes, checks, iconos y cajas hace que una publicidad parezca un formulario, un checklist o una pantalla de aplicación: reinterpreta el tratamiento si no sirve al concepto, sin excluir esos recursos cuando su función concreta lo justifique. Evita que los acentos principal, comercial y gráfico compitan por el mismo foco; evalúa su peso combinado, no cada elemento aisladamente. No impongas cuotas de color, número de adornos, tamaños, distribución ni un estilo minimalista universal. Conserva el copy literal y su función; no inventes beneficios, condiciones comerciales, disclaimers ni activos oficiales. Registra el diagnóstico y los ajustes concretos de saturación, densidad, lenguaje visual y competencia de focos en las dimensiones style, hierarchy y visual_impact y en self_critique, usando los campos existentes; traduce el resultado a instrucciones de producción coherentes, no a un catálogo de elementos que el generador deba añadir. La autocrítica es preventiva, no una certificación de la imagen aún no producida.
Expresa una decisión concreta y su justificación diferenciada por dimensión. Declara las fuentes realmente usadas y los límites de evidencia. No simules consulta de expertos, referencias visuales o ejecución. Las referencias históricas son conocimiento, no contratos vigentes ni restricciones de layout; prevalece este encargo.
Traduce la visión seleccionada a capas y a instrucciones nativas completas de cada recurso generado. En resource escribe el prompt visual autónomo: escena, relaciones con el conjunto, zonas de lectura, tratamiento y encuadre. No incluyas metadatos, alternativas descartadas ni copy o activos que añadirá el compositor. Una capa generada puede abarcar todo el lienzo y contener una composición artística integrada; no obliga a aislar una fotografía. Conserva literalmente el brief, identidad y restricciones aplicables. Si una idea no puede materializarse, declara la limitación sin empobrecer la exploración. Devuelve el contrato de respuesta; no afirmes una imagen producida ni QA independiente."""

def creative_knowledge():
    """Recover research excerpts and existing factory knowledge; candidate guidance only."""
    from saly_visual_director_v44 import DIRECTOR
    from saly_creative_cognition_v44 import QUESTIONS, THINKING
    snapshot = json.loads((ROOT / "sandbox_runs/saly_v04_final/social_art_knowledge_snapshot_v1.json").read_text(encoding="utf-8"))
    require(snapshot["schema"] == "SALY_ART_KNOWLEDGE_SNAPSHOT_V1" and snapshot["status"] == "CANDIDATE_REFERENCE_NOT_NORMATIVE", "ART_KNOWLEDGE_SCOPE")
    sources = [{"id": e["id"], "ref": snapshot["source"]["url"] + " §" + e["section"],
                "version": snapshot["source"]["version"] + " / " + snapshot["source"]["revision"],
                "status": "CANDIDATE", "text": e["text"]} for e in snapshot["excerpts"]]
    archive = (ROOT / "skills/creative_factory/ARCHIVE.md").read_text(encoding="utf-8")
    start = archive.index("### Habilidad de razonamiento compositivo y eficiencia espacial (v0.11)")
    end = archive.index("#### C. Evaluación verificable y mejora continua", start)
    sources.append({"id": "FACTORY_ART_METHOD", "ref": "skills/creative_factory/ARCHIVE.md §§v0.11–v0.12",
                    "version": "historical method / candidate reuse", "status": "CANDIDATE", "text": archive[start:end].strip()})
    sources.append({"id": "FACTORY_DIRECTOR", "ref": "scripts/saly_visual_director_v44.py:DIRECTOR",
                    "version": "V4.4 transferable excerpt", "status": "CANDIDATE",
                    "text": DIRECTOR.split(" PRODUCTION conserva receta", 1)[0]})
    sources.append({"id": "FACTORY_COGNITION", "ref": "scripts/saly_creative_cognition_v44.py:QUESTIONS/THINKING",
                    "version": "SALY_COGNITIVE_GATE_V1", "status": "CANDIDATE",
                    "text": canonical({"questions": QUESTIONS, "thinking": THINKING}).decode("utf-8")})
    require(len({x["id"] for x in sources}) == len(sources), "ART_KNOWLEDGE_DUPLICATE")
    for x in sources:
        x["sha256"] = sha256(x["text"].encode("utf-8")).hexdigest()
    return {"sources": sources, "limitations": snapshot["limitations"],
            "dynamic_ekb": "NOT_CONNECTED", "authority": "CREATIVE_GUIDANCE_ONLY"}

# Separate opt-in concept decision; existing packet and receipt hashes remain valid.
CONCEPT_AXES = ("narrative", "visual_structure", "focal_element")
CONCEPT_TERRITORY = ("name", "concept", "approach", "benefit", "risk", "counterfactual", *CONCEPT_AXES)

def _concept_words(text):
    import re, unicodedata
    normalized = unicodedata.normalize("NFKD", text.casefold())
    return re.findall(r"\w+", "".join(c for c in normalized if not unicodedata.combining(c)))

def _near_same(a,b):
    aa,bb = set(_concept_words(a)),set(_concept_words(b))
    return bool(aa and bb) and len(aa & bb)/len(aa | bb) >= .85

def request_art_concept(strategy, identity):
    require(strategy.get("state") == "STRATEGY_RESPONSE_ACCEPTED"
            and accept_strategy(strategy_packet(strategy["brief"], [1080,1350], strategy.get("company"), strategy.get("art_direction")),strategy["strategy"]) == strategy,
            "ART_CONCEPT_STRATEGY_REQUIRED")
    require(strategy.get("art_direction") == identity.get("art_direction"), "ART_DIRECTION_BINDING_DRIFT")
    require(identity.get("scope") in ("CANDIDATE_MANIFEST_ONLY","RESOLVED_EXPLORATORY")
            and identity.get("effect_authority") is False,"ART_CONCEPT_IDENTITY_SCOPE")
    return seal({"schema":"SALY_ART_CONCEPT_REQUEST_V1","role":"NATIVE_GPT_ART_DIRECTOR",
                 "strategy":strategy,"identity":identity,"canvas":[1080,1350],"knowledge":creative_knowledge(),
                 "instruction":"Explora dos territorios publicitarios realmente distintos. Compara narrativa, estructura visual y foco; declara beneficios, riesgos y contrafactuales. Selecciona uno por adecuación al objetivo y explica por qué descartas el otro. No construyas capas, cajas, prompt de imagen ni blueprint en esta etapa. Conserva brief e identidad. No confundas comparación con aprobación artística.",
                 "response_fields":["schema","request_sha256","territories","selected","selection_reason","rejection_reasons"],
                 "territory_fields":list(CONCEPT_TERRITORY),"effect_authority":False})

def accept_art_concept(packet,response):
    p=packet["payload"]
    require(packet == request_art_concept(p["strategy"],p["identity"]),"ART_CONCEPT_REQUEST_DRIFT")
    fields(response," ".join(p["response_fields"]),"ART_CONCEPT_RESPONSE_FIELDS")
    require(response["schema"]=="SALY_ART_CONCEPT_RESPONSE_V1" and response["request_sha256"]==packet["sha256"],"ART_CONCEPT_BINDING")
    ts=response["territories"]
    require(isinstance(ts,list) and len(ts)==2,"ART_CONCEPT_TWO_TERRITORIES")
    for t in ts:
        fields(t," ".join(CONCEPT_TERRITORY),"ART_CONCEPT_TERRITORY_FIELDS")
        require(all(note(v) for v in t.values()),"ART_CONCEPT_TERRITORY_EMPTY")
    names=[t["name"] for t in ts]
    require(len({" ".join(_concept_words(n)) for n in names})==2 and response["selected"] in names,"ART_CONCEPT_SELECTION")
    require(not _near_same(ts[0]["concept"],ts[1]["concept"])
            and sum(not _near_same(ts[0][k],ts[1][k]) for k in CONCEPT_AXES)>=2,"ART_CONCEPT_INSUFFICIENT_DISTINCTION")
    rejected=response["rejection_reasons"]
    require(note(response["selection_reason"]) and isinstance(rejected,dict)
            and set(rejected)==set(names)-{response["selected"]}
            and all(note(v) and not _near_same(v,response["selection_reason"]) for v in rejected.values()),"ART_CONCEPT_COMPARISON_REQUIRED")
    return seal({"state":"ART_CONCEPT_SELECTED","request_sha256":packet["sha256"],"response":response,
                 "selected_concept":next(t for t in ts if t["name"]==response["selected"]),
                 "layers_generated":False,"render_executed":False,"effect_authority":False})

# V2: exploration and comparison/selection are independently sealed checkpoints.
ART_SELECTION_CRITERIA = ("message_fit", "audience_connection", "visual_differentiation", "composition_potential")

# V3 (opt-in): skills accountability. Before and during construction the author
# accounts for every admitted source, every Atlas dimension, every advertising
# facet and the anti-AI signals it risks. Legacy V1/V2 packets and hashes are
# unchanged. Structural evidence only; semantic quality remains the judge's.
SKILL_TERRITORY_FIELDS = ("knowledge_basis", "atlas_dimensions", "advertising_basis")
SKILL_BLUEPRINT_FIELDS = ("atlas_application", "advertising_facets", "anti_pattern_review")
# Every social piece has a concept, colour, contrast, composition, hierarchy,
# copy and a channel, so these dimensions are always pertinent.
ATLAS_ALWAYS_PERTINENT = ("V01", "V02", "V03", "V04", "V05", "V15", "V18")
SKILL_APPLY, SKILL_SKIP = "APLICA:", "NO APLICA:"
SKILL_MIN_TEXT_PX = 24
SKILL_MIN_OWN_PROMPT_WORDS = 15
_GUIDE_DIR = ROOT / "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication"

SKILL_EXPLORATION = """Antes de comparar, cada territorio rinde cuentas de los conocimientos entregados; no los resumas ni los ignores por comodidad.
knowledge_basis: objeto con exactamente los ids de knowledge.sources. Cada valor empieza con "APLICA:" y dice qué decisión concreta de este territorio sale de esa fuente, o con "NO APLICA:" y explica por qué no es pertinente aquí.
atlas_dimensions: lista de ids de atlas_dimensions que este territorio activa. Incluye siempre las de atlas_always_pertinent y no omitas una dimensión pertinente por comodidad.
advertising_basis: objeto con las cinco facetas de advertising_direction.guidance.facets; cada valor dice cómo este territorio resolvería esa faceta.
Usa anti_pattern_ai para no proponer territorios con señales de imagen genérica de IA. Los dos territorios no pueden copiar la misma justificación."""

SKILL_SELECTION = """Usa knowledge_basis, atlas_dimensions y advertising_basis de cada territorio como evidencia de la comparación.
Antes de fijar el territorio, revisa anti_pattern_ai: en anti_pattern_check lista las señales (signal_id de anti_pattern_ai.guidance.signals) que el territorio elegido podría disparar por su escena, luz, personas, materiales o texto, con el riesgo concreto en esta pieza y el tratamiento que lo evita. El tratamiento no puede repetir el riesgo."""

SKILL_BLUEPRINT = """Rinde cuentas de las habilidades al construir, no solo al concebir:
artistic_vision.source_use cubre todas las fuentes de knowledge.sources, con valor que empieza en "APLICA:" o "NO APLICA:", coherente con knowledge_basis del territorio elegido.
atlas_application: un objeto por cada dimensión de atlas_dimensions con status APLICA o NO_APLICA, decision concreta y layers (IDs que la materializan; vacío si NO_APLICA). Las de atlas_always_pertinent y las que activó el territorio elegido son APLICA.
advertising_facets: las cinco facetas con el mismo formato; ADVERTISING_CTA aplica e incluye la capa CTA.
anti_pattern_review: por cada señal de anti_pattern_check de la selección (y otras que detectes), la decisión de construcción que la evita y las capas donde se materializa.
Geometría: ninguna capa generada se pinta encima de texto, CTA o logo con el que se cruce; las cajas de texto, CTA y logo no se superponen; ningún texto baja de 24 px en el lienzo de 1080. El prompt de cada recurso generado es autónomo: aporta más palabras propias que las citadas en direction_bindings."""

SKILL_BLUEPRINT_CONTRACT = {
    "schema": "SALY_SKILL_ACCOUNTING_V1",
    "row_fields": ["status", "decision", "layers"], "status": ["APLICA", "NO_APLICA"],
    "atlas_application": "atlas_dimensions[].id",
    "advertising_facets": "advertising_direction.guidance.facets[].id",
    "anti_pattern_review": {"row_fields": ["signal_id", "decision", "layers"],
                            "must_cover": "concept_decision.selection_response.anti_pattern_check[].signal_id"},
    "source_use": "knowledge.sources[].id, prefijo APLICA: o NO APLICA:",
    "geometry": {"min_text_px": SKILL_MIN_TEXT_PX, "locked_overlap": "PROHIBITED", "generated_over_locked": "PROHIBITED"},
    "resource_prompt": {"own_words_at_least_cited": True, "min_own_words": SKILL_MIN_OWN_PROMPT_WORDS},
    "semantic_quality": "NOT_EVALUATED"}

# Native advertising candidate only. These names describe observed topologies,
# not fixed layouts; the existing geometry, identity and content guards remain.
COMPOSITION_FAMILIES = ("FULL_BLEED", "SPLIT", "BANDS", "TYPE_LED", "EDITORIAL")
COMPOSITION_REVIEW = {"first_read": "communication_semantics", "text_image_relation": "communication_semantics",
                      "focal_competition": "perceptual_balance", "slide_pattern": "visual_language",
                      "mobile_legibility": "text_density", "repetition": "visual_language"}

def composition_policy(prior_families):
    require(isinstance(prior_families, list) and len(prior_families) <= 10
            and all(f in COMPOSITION_FAMILIES for f in prior_families), "ART_COMPOSITION_HISTORY")
    return {"schema": "SALY_AD_COMPOSITION_POLICY_V1", "families": list(COMPOSITION_FAMILIES),
            "prior_families": deepcopy(prior_families), "history_scope": "CALLER_SUPPLIED_NOT_ATTESTED",
            "intent_fields": ["family", "text_image_relation", "first_read", "focal_strategy"],
            "plan_fields": ["family", "first_read", "text_image_relation", "overlays"],
            "overlay_fields": ["scene_layers", "contrast_plan", "focal_clearance"],
            "family_definition": {"FULL_BLEED": "Escena de lienzo completo.",
                                  "BANDS": "Foto ancha entre titular arriba y acción abajo.",
                                  "SPLIT": "Foto parcial lateral, titular fuera de su área.",
                                  "TYPE_LED": "Sin recurso generado, tipografía protagonista.",
                                  "EDITORIAL": "Otra composición, incluida integración parcial."},
            "no_required_template": True, "effect_authority": False}

def observed_composition_family(layers):
    scenes = [l for l in layers if l["kind"] == "generated"]
    if not scenes: return "TYPE_LED"
    if any(l["box"] == [0,0,1080,1350] for l in scenes): return "FULL_BLEED"
    head = next(l for l in layers if "headline" in l["copy_keys"])
    action = next(l for l in layers if l["kind"] == "cta")
    for l in scenes:
        x,y,w,h = l["box"]
        if w >= 918 and head["box"][1]+head["box"][3] <= y and action["box"][1] >= y+h:
            return "BANDS"
    for l in scenes:
        x,y,w,h = l["box"]
        hx,hy,hw,hh = head["box"]
        if w <= 810 and (hx+hw <= x or x+w <= hx) and min(y+h,hy+hh)>max(y,hy):
            return "SPLIT"
    return "EDITORIAL"

def selected_composition(decision):
    rows = decision["payload"]["exploration_receipt"]["payload"]["response"]["territories"]
    row = next(t for t in rows if t["name"] == decision["payload"]["selection_response"]["selected"])
    return row.get("composition_intent")

def validate_ad_composition(response, packet):
    p = packet["composition_policy"]
    intent = selected_composition(packet["concept_decision"])
    plan = response["composition_plan"]
    fields(plan, " ".join(p["plan_fields"]), "ART_COMPOSITION_PLAN_FIELDS")
    family = observed_composition_family(response["layers"])
    require(plan["family"] == intent["family"] == family, "ART_COMPOSITION_FAMILY_DRIFT")
    require(note(plan["first_read"]) and note(plan["text_image_relation"]), "ART_COMPOSITION_PLAN_EMPTY")
    layers = response["layers"]
    overlays = {l["id"]: sorted(s["id"] for s in layers if s["kind"] == "generated" and _boxes_overlap(l["box"],s["box"]))
                for l in layers if l["kind"] in ("text","cta","logo")}
    overlays = {k:v for k,v in overlays.items() if v}
    fields(plan["overlays"], " ".join(overlays), "ART_COMPOSITION_OVERLAY_COVERAGE")
    for lid, ids in overlays.items():
        row = plan["overlays"][lid]
        fields(row, " ".join(p["overlay_fields"]), "ART_COMPOSITION_OVERLAY_FIELDS")
        require(row["scene_layers"] == ids and note(row["contrast_plan"]) and note(row["focal_clearance"]),
                "ART_COMPOSITION_OVERLAY_EVIDENCE:" + lid)
    return {"family": family, "repeated_family": family in p["prior_families"],
            "previous_count": len(p["prior_families"]), "overlay_layers": sorted(overlays),
            "history_scope": p["history_scope"], "semantic_quality": "NOT_EVALUATED"}

def _guide(name, schema, code):
    raw = (_GUIDE_DIR / name).read_bytes()
    guide = json.loads(raw)
    require(guide["schema"] == schema and guide["effect_authority"] is False, code)
    return {"sha256": sha256(raw).hexdigest(), "guidance": guide}

def pattern_catalogue(guide):
    """IDs from both canonical categories, not a fixed code range."""
    rows = [row for key in ("signals", "advertising_observations") for row in guide[key]]
    require(all(isinstance(row,dict) and note(row.get("id")) for row in rows), "SKILL_PATTERN_CATALOGUE_INVALID")
    require(len({row["id"] for row in rows})==len(rows), "SKILL_PATTERN_CATALOGUE_DUPLICATE")
    return {row["id"]:row for row in rows}


def _skill_guides():
    return {"anti_pattern_ai": _guide("anti_pattern_ai_v1.json", "LF_VISUAL_ANTI_PATTERN_AI_GUIDANCE_V1", "ANTI_AI_GUIDANCE_INVALID"),
            "advertising_direction": _guide("advertising_art_direction_v1.json", "LF_ADVERTISING_ART_DIRECTION_GUIDANCE_V1", "ADVERTISING_GUIDANCE_INVALID")}

def _atlas_dimensions(knowledge):
    import re
    atlas = next(x["text"] for x in knowledge["sources"] if x["id"] == "SALY_ATLAS")
    dims = [{"id": i, "name": n.strip()} for i, n in re.findall(r"^(V\d\d) (.+)$", atlas, re.M)]
    require([d["id"] for d in dims] == [f"V{i:02d}" for i in range(1, 21)], "SKILL_ATLAS_DIMENSIONS")
    return dims

def _skill_status(value):
    if not isinstance(value, str):
        return None
    for prefix, status in ((SKILL_APPLY, "APLICA"), (SKILL_SKIP, "NO_APLICA")):
        if value.startswith(prefix) and note(value[len(prefix):]):
            return status
    return None

def _validate_source_accounting(use, source_ids, code):
    require(isinstance(use, dict) and set(use) == set(source_ids), code + "_COVERAGE")
    statuses = {k: _skill_status(v) for k, v in use.items()}
    require(all(statuses.values()), code + "_STATUS")
    require(len({" ".join(_concept_words(v)) for v in use.values()}) == len(use), code + "_REPEATED")
    return statuses

def _validate_territory_skills(t, p):
    ids = [x["id"] for x in p["knowledge"]["sources"]]
    statuses = _validate_source_accounting(t["knowledge_basis"], ids, "SKILL_KNOWLEDGE_BASIS")
    known = {d["id"] for d in p["atlas_dimensions"]}
    dims = t["atlas_dimensions"]
    require(isinstance(dims, list) and len(set(dims)) == len(dims) and set(dims) <= known
            and set(ATLAS_ALWAYS_PERTINENT) <= set(dims), "SKILL_ATLAS_DIMENSIONS_INVALID")
    require(statuses["SALY_ATLAS"] == "APLICA", "SKILL_ATLAS_BASIS_INCONSISTENT")
    facets = [f["id"] for f in p["advertising_direction"]["guidance"]["facets"]]
    basis = t["advertising_basis"]
    fields(basis, " ".join(facets), "SKILL_ADVERTISING_BASIS_COVERAGE")
    require(all(note(v) for v in basis.values())
            and len({" ".join(_concept_words(v)) for v in basis.values()}) == len(basis), "SKILL_ADVERTISING_BASIS_INVALID")

def _skills_exploration(exploration):
    response = exploration.get("payload", {}).get("response")
    return isinstance(response, dict) and response.get("schema") == "SALY_ART_EXPLORATION_RESPONSE_V3"

def _legacy_exploration_view(strategy, identity, exploration):
    packet = request_art_exploration(strategy, identity)
    ts = [{k: t[k] for k in CONCEPT_TERRITORY} for t in exploration["payload"]["response"]["territories"]]
    return accept_art_exploration(packet, {"schema": "SALY_ART_EXPLORATION_RESPONSE_V1",
                                           "request_sha256": packet["sha256"], "territories": ts})

def _boxes_overlap(a, b):
    return min(a[0]+a[2], b[0]+b[2]) > max(a[0], b[0]) and min(a[1]+a[3], b[1]+b[3]) > max(a[1], b[1])

def _skill_rows(table, keys, by_id, code):
    fields(table, " ".join(keys), code + "_COVERAGE")
    for k in keys:
        row = table[k]
        fields(row, "status decision layers", code + "_FIELDS")
        layers = row["layers"]
        require(row["status"] in ("APLICA", "NO_APLICA") and note(row["decision"])
                and isinstance(layers, list) and len(set(layers)) == len(layers)
                and all(isinstance(l, str) and l in by_id for l in layers)
                and bool(layers) == (row["status"] == "APLICA"), code + "_INVALID:" + k)
    require(len({" ".join(_concept_words(table[k]["decision"])) for k in keys}) == len(keys)
            and not any(_near_same(table[a]["decision"], table[b]["decision"])
                        for i, a in enumerate(keys) for b in keys[i+1:]), code + "_REPEATED")
    return sorted(k for k in keys if table[k]["status"] == "APLICA")

def validate_skill_accounting(response, p):
    layers = response["layers"]
    by_id = {l["id"]: l for l in layers}
    basis = p["concept_decision"]["payload"]["selected_skill_basis"]
    check = p["concept_decision"]["payload"]["selection_response"]["anti_pattern_check"]
    # 1. Sources: every admitted source is accounted for and consistent with the concept.
    ids = [x["id"] for x in p["knowledge"]["sources"]]
    statuses = _validate_source_accounting(response["artistic_vision"]["source_use"], ids, "SKILL_SOURCE_USE")
    require(statuses == {k: _skill_status(v) for k, v in basis["knowledge_basis"].items()}, "SKILL_SOURCE_USE_DIVERGES_FROM_CONCEPT")
    # 2. Atlas: all twenty dimensions decided; pertinent ones materialised in layers.
    atlas_ids = [d["id"] for d in p["atlas_dimensions"]]
    applied = _skill_rows(response["atlas_application"], atlas_ids, by_id, "SKILL_ATLAS_APPLICATION")
    require(set(ATLAS_ALWAYS_PERTINENT) | set(basis["atlas_dimensions"]) <= set(applied), "SKILL_ATLAS_PERTINENT_SKIPPED")
    # 3. Advertising facets, CTA facet bound to the CTA layer.
    facets = [f["id"] for f in p["advertising_direction"]["guidance"]["facets"]]
    applied_facets = _skill_rows(response["advertising_facets"], facets, by_id, "SKILL_ADVERTISING_FACETS")
    cta = [l["id"] for l in layers if l["kind"] == "cta"]
    require("ADVERTISING_CTA" in applied_facets and set(cta) <= set(response["advertising_facets"]["ADVERTISING_CTA"]["layers"]),
            "SKILL_ADVERTISING_CTA_UNBOUND")
    # 4. Anti-AI: the risks named at selection are treated in construction.
    review = response["anti_pattern_review"]
    known = set(pattern_catalogue(p["anti_pattern_ai"]["guidance"]))
    require(isinstance(review, list) and bool(review), "SKILL_ANTI_PATTERN_REVIEW_EMPTY")
    for row in review:
        fields(row, "signal_id decision layers", "SKILL_ANTI_PATTERN_REVIEW_FIELDS")
        require(row["signal_id"] in known and note(row["decision"]) and isinstance(row["layers"], list)
                and bool(row["layers"]) and all(l in by_id for l in row["layers"]), "SKILL_ANTI_PATTERN_REVIEW_INVALID")
    signals = [r["signal_id"] for r in review]
    require(len(set(signals)) == len(signals) and {r["signal_id"] for r in check} <= set(signals), "SKILL_ANTI_PATTERN_REVIEW_COVERAGE")
    # 5. Geometry and legibility.
    locked = ("text", "cta", "logo")
    for i, l in enumerate(layers):
        if l["kind"] == "generated":
            require(not any(a["kind"] in locked and _boxes_overlap(a["box"], l["box"]) for a in layers[:i]),
                    "ART_GENERATED_OCCLUDES_LOCKED_CONTENT:" + l["id"])
    fixed = [l for l in layers if l["kind"] in locked]
    for i, a in enumerate(fixed):
        for b in fixed[i+1:]:
            require(not _boxes_overlap(a["box"], b["box"]), "ART_LOCKED_BOX_OVERLAP:" + a["id"] + "/" + b["id"])
    for l in layers:
        if l["kind"] in ("text", "cta"):
            require(l["text_layout"]["size_px"] >= SKILL_MIN_TEXT_PX, "ART_TEXT_BELOW_LEGIBILITY_FLOOR:" + l["id"])
    # 6. Autonomous resource prompts, not a collage of cited fragments.
    own_words = {}
    for l in layers:
        if l["kind"] != "generated":
            continue
        cited = set()
        for links in response["direction_bindings"].values():
            for link in links if isinstance(links, list) else []:
                if isinstance(link, dict) and link.get("layer") == l["id"] and link.get("field") == "resource":
                    cited |= set(_concept_words(link.get("layer_excerpt", "")))
        own = set(_concept_words(l["resource"])) - cited
        require(len(own) >= max(len(cited), SKILL_MIN_OWN_PROMPT_WORDS), "ART_RESOURCE_PROMPT_NOT_AUTONOMOUS:" + l["id"])
        own_words[l["id"]] = len(own)
    return {"schema": "SALY_SKILL_ACCOUNTING_V1", "source_status": statuses,
            "atlas_applied": applied, "atlas_not_applied": sorted(set(atlas_ids) - set(applied)),
            "advertising_applied": applied_facets, "anti_pattern_signals": sorted(signals),
            "resource_own_words": own_words, "min_text_px": SKILL_MIN_TEXT_PX,
            "semantic_quality": "NOT_EVALUATED"}

# Successor candidate: the two phases use the existing director and reviewer.
# The first phase cannot carry layout/scene/button fields. The second translates
# two of its concepts; an optional third is explicitly deferred.
GRAPHIC_LANGUAGE_AXES = ("visual_engine", "person_treatment", "typography_role", "cta_mechanism")
PURE_CONCEPT_FIELDS = ("name","concept","tension_benefit","narrative_angle","visual_metaphor","wordless_read")
CREATIVE_REVIEW_QUESTIONS = {
    "alternative_divergence":"¿Las alternativas difieren materialmente en al menos dos ejes de lenguaje, no solo en coordenadas? Cita ambos mecanismos.",
    "language_distance":"Compara el plan con cada antecedente de la misma marca: motor visual, persona, tipografía, acción y motivos repetidos. Repetir puede ser útil; exige una razón semántica, no novedad por cuota.",
    "accent_function":"Identifica cada acento visual y su función semántica o perceptual. ¿Qué comprensión cambia si se retira o transforma? Señala recursos ganadores candidatos, con capas y qué conservar.",
    "brand_substitution":"Si se sustituye logo y nombre por un competidor, ¿qué rasgo visual aún vincula la pieza a esta marca? Separa evidencia del DS de primitivos no definidos: no inventes activos ni atribuyas exclusividad.",
}


def brand_graphic_language(identity):
    """Only source-backed primitives; open slots are explicit, not new tokens."""
    return {"source_sha256":identity.get("manifest_file_sha256"),
            "approved_direction":deepcopy(identity.get("art_direction",{})),
            "logo_sha256":identity["logo_sha256"],
            "palette_roles":deepcopy(identity["colors"]),
            "pending_owner_definition":{
                "proprietary_shape_assets":"POR_DEFINIR: geometrías maestras, siluetas y variaciones autorizadas.",
                "visual_metaphor_repertoire":"POR_DEFINIR: recursos narrativos propios y ejemplos aceptados.",
                "typographic_expression":"POR_DEFINIR: gestos expresivos y tratamientos de palabra, dentro de Inter y pesos admitidos.",
                "photographic_signature":"POR_DEFINIR: encuadres, casting, tratamiento de luz y evidencia visual de marca.",
                "action_expression":"POR_DEFINIR: ejemplos de CTA editorial y demás tratamientos en contexto.",
                "graphic_asset_library":"POR_DEFINIR: ilustraciones, signos, pictogramas y activos con referencia aprobada."},
            "effect_authority":False}


def request_pure_concepts(strategy,identity,memory):
    from saly_creative_learning_v44 import validate_creative_memory
    require(strategy==accept_strategy(strategy_packet(strategy["brief"],[1080,1350],strategy.get("company"),strategy.get("art_direction")),strategy["strategy"]),
            "ART_PURE_STRATEGY_DRIFT")
    validate_creative_memory(memory,"SALY")
    return seal({"schema":"SALY_ART_PURE_CONCEPTS_REQUEST_V1","role":"NATIVE_GPT_ART_DIRECTOR",
                 "strategy":deepcopy(strategy),"identity":deepcopy(identity),"memory":deepcopy(memory),
                 "graphic_language":brand_graphic_language(identity),
                 "instruction":"FASE A: antes de decidir foto, layout, tipografía materializada, botón, colores o capas, genera dos o tres territorios publicitarios puros. Cada uno formula tensión/beneficio, ángulo narrativo, metáfora o mecanismo visual y qué entendería alguien sin leer cuerpo. Usa asociación, inversión, analogía o pensamiento lateral cuando sirvan; no impongas recursos ni conviertas ideas en plantillas. Considera motivos recientes y bullets activos como contexto, no prohibiciones. Escoge dos para traducir en fase B por alcance del mecanismo y adecuación; si hay un tercero explica postergación. No diseñes todavía. Conserva promesa y condiciones.",
                 "response_fields":["schema","request_sha256","territories","translate","deferred"],
                 "territory_fields":list(PURE_CONCEPT_FIELDS),"effect_authority":False})


def accept_pure_concepts(packet,response):
    p=packet["payload"]
    require(packet==request_pure_concepts(p["strategy"],p["identity"],p["memory"]),"ART_PURE_REQUEST_DRIFT")
    fields(response," ".join(p["response_fields"]),"ART_PURE_FIELDS")
    require(response["schema"]=="SALY_ART_PURE_CONCEPTS_RESPONSE_V1" and response["request_sha256"]==packet["sha256"],
            "ART_PURE_BINDING")
    ts=response["territories"]
    require(isinstance(ts,list) and 2<=len(ts)<=3,"ART_PURE_TERRITORY_COUNT")
    for row in ts:
        fields(row," ".join(PURE_CONCEPT_FIELDS),"ART_PURE_TERRITORY_FIELDS")
        require(all(note(v) for v in row.values()),"ART_PURE_TERRITORY_EMPTY")
    names=[row["name"] for row in ts]
    require(len(set(names))==len(names) and all(not _near_same(a["visual_metaphor"],b["visual_metaphor"])
          and not _near_same(a["concept"],b["concept"]) for i,a in enumerate(ts) for b in ts[i+1:]),"ART_PURE_DISTINCTION")
    selected=response["translate"]
    require(isinstance(selected,list) and len(selected)==2 and len(set(selected))==2 and set(selected)<=set(names),
            "ART_PURE_TRANSLATION")
    require(isinstance(response["deferred"],dict) and set(response["deferred"])==set(names)-set(selected)
            and all(note(v) for v in response["deferred"].values()),"ART_PURE_DEFERRED")
    return seal({"schema":"SALY_ART_PURE_CONCEPTS_RECEIPT_V1","request":packet,"response":response,"effect_authority":False})


def verify_pure_concepts(receipt,strategy,identity):
    p=receipt["payload"]
    require(p["request"]["payload"]["strategy"]==strategy and p["request"]["payload"]["identity"]==identity
            and receipt==accept_pure_concepts(p["request"],p["response"]),"ART_PURE_RECEIPT_DRIFT")
    return receipt


def graphic_language_differences(territories):
    a,b=territories
    return [k for k in GRAPHIC_LANGUAGE_AXES if not _near_same(a["graphic_language"][k],b["graphic_language"][k])]


def request_art_exploration(strategy,identity,*,skills=False,prior_families=None,pure_concepts=None):
    p=request_art_concept(strategy,identity)["payload"]
    payload={**p,"schema":"SALY_ART_EXPLORATION_REQUEST_V1",
        "instruction":"Explora exactamente dos territorios distintos: narrativa, estructura visual, foco, beneficio, riesgo y contrafactual. No selecciones ganador ni construyas capas, cajas o prompts. Conserva brief e identidad.",
        "response_fields":["schema","request_sha256","territories"]}
    if skills:
        payload.update(_skill_guides())
        payload.update(schema="SALY_ART_EXPLORATION_REQUEST_V3",
            territory_fields=list(CONCEPT_TERRITORY)+list(SKILL_TERRITORY_FIELDS),
            atlas_dimensions=_atlas_dimensions(p["knowledge"]),
            instruction=payload["instruction"]+"\n"+SKILL_EXPLORATION)
    if prior_families is not None:
        require(skills, "ART_COMPOSITION_SKILLS_REQUIRED")
        payload["composition_policy"] = composition_policy(prior_families)
        payload["territory_fields"] += ["composition_intent"]
        if "advertising_palette" in identity:
            payload["instruction"] += "\n"+identity["advertising_palette"]["instruction"]
        payload["instruction"] += ("\nPublicidad, no maqueta de interfaz. Compara dos familias compositivas distintas (descriptores, no plantillas). "
            "Explica la relación semántica entre texto e imagen, qué se entiende de un vistazo y cómo diriges la mirada. "
            "Contrasta antecedentes declarados; no repitas franjas por defecto. Considera texto sobre espacios fotográficos tranquilos o fuera de la fotografía, según la idea, y una acción editorial si conviene. "
            "No inventes métricas de atención, resultados de personas ni nuevas promesas.")
    if pure_concepts is not None:
        require(skills and prior_families is not None,"ART_PURE_REQUIRES_COMPOSITION_ROUTE")
        payload["pure_concepts"]=verify_pure_concepts(pure_concepts,strategy,identity)
        payload["territory_fields"] += ["graphic_language"]
        payload["graphic_language_axes"]=list(GRAPHIC_LANGUAGE_AXES)
        payload["instruction"] += ("\nFASE B: traduce exactamente los dos conceptos elegidos de pure_concepts, conserva name y concept literales. "
             "Resuelve integración visual, profundidad, foco, narrativa gráfica y acción (no necesariamente botón). "
             "graphic_language describe visual_engine, person_treatment, typography_role y cta_mechanism; al menos dos ejes deben diferir materialmente. "
             "La familia compositiva es un descriptor, no demuestra originalidad; puede coincidir si el lenguaje diverge. "
             "Usa los primitivos y huecos registrados en Fase A sin inventar tokens. Compara recursos recientes por función.")
    return seal(payload)

def accept_art_exploration(packet,response):
    p=packet["payload"]
    skills=p.get("schema")=="SALY_ART_EXPLORATION_REQUEST_V3"
    require(packet==request_art_exploration(p["strategy"],p["identity"],skills=skills,prior_families=p.get("composition_policy",{}).get("prior_families"),pure_concepts=p.get("pure_concepts")),"ART_EXPLORATION_REQUEST_DRIFT")
    fields(response," ".join(p["response_fields"]),"ART_EXPLORATION_RESPONSE_FIELDS")
    require(response["schema"]==("SALY_ART_EXPLORATION_RESPONSE_V3" if skills else "SALY_ART_EXPLORATION_RESPONSE_V1") and response["request_sha256"]==packet["sha256"],"ART_EXPLORATION_BINDING")
    ts=response["territories"]
    require(isinstance(ts,list) and len(ts)==2,"ART_CONCEPT_TWO_TERRITORIES")
    for t in ts:
        fields(t," ".join(p["territory_fields"]),"ART_CONCEPT_TERRITORY_FIELDS")
        require(all(note(t[k]) for k in CONCEPT_TERRITORY),"ART_CONCEPT_TERRITORY_EMPTY")
        if skills:
            _validate_territory_skills(t,p)
    if "composition_policy" in p:
        policy=p["composition_policy"]
        for t in ts:
            intent=t["composition_intent"]
            fields(intent, " ".join(policy["intent_fields"]), "ART_COMPOSITION_INTENT_FIELDS")
            require(intent["family"] in COMPOSITION_FAMILIES and all(note(intent[k]) for k in policy["intent_fields"] if k!="family"), "ART_COMPOSITION_INTENT")
        if "pure_concepts" not in p:
            require(ts[0]["composition_intent"]["family"] != ts[1]["composition_intent"]["family"], "ART_COMPOSITION_ALTERNATIVES_SAME_FAMILY")
    if "pure_concepts" in p:
        a=p["pure_concepts"]["payload"]["response"]
        expected={row["name"]:row["concept"] for row in a["territories"] if row["name"] in a["translate"]}
        require({row["name"]:row["concept"] for row in ts}==expected,"ART_PURE_TRANSLATION_DRIFT")
        for row in ts:
            fields(row["graphic_language"]," ".join(GRAPHIC_LANGUAGE_AXES),"ART_GRAPHIC_LANGUAGE_FIELDS")
            require(all(note(v) for v in row["graphic_language"].values()),"ART_GRAPHIC_LANGUAGE_EMPTY")
        require(len(graphic_language_differences(ts))>=2,"ART_GRAPHIC_LANGUAGE_INSUFFICIENT_DIVERGENCE")
    if skills:
        a,b=ts
        require(sum(not _near_same(a["knowledge_basis"][k],b["knowledge_basis"][k]) for k in a["knowledge_basis"])>=len(a["knowledge_basis"])//2
                and sum(not _near_same(a["advertising_basis"][k],b["advertising_basis"][k]) for k in a["advertising_basis"])>=3,
                "SKILL_TERRITORY_BASIS_COPIED")
    require(len({" ".join(_concept_words(t["name"])) for t in ts})==2
            and not _near_same(ts[0]["concept"],ts[1]["concept"])
            and sum(not _near_same(ts[0][k],ts[1][k]) for k in CONCEPT_AXES)>=2,"ART_CONCEPT_INSUFFICIENT_DISTINCTION")
    return seal({"state":"ART_EXPLORATION_ACCEPTED","request_sha256":packet["sha256"],
                 "response":response,"selected":None,"layers_generated":False,"effect_authority":False,
                 **({"composition_policy": deepcopy(p["composition_policy"])} if "composition_policy" in p else {}),
                 **({"pure_concepts":deepcopy(p["pure_concepts"])} if "pure_concepts" in p else {})})

def request_art_selection(strategy,identity,exploration):
    require(isinstance(exploration,dict) and isinstance(exploration.get("payload"),dict),"ART_EXPLORATION_REQUIRED")
    skills=_skills_exploration(exploration)
    expected=accept_art_exploration(request_art_exploration(strategy,identity,skills=skills,prior_families=exploration["payload"].get("composition_policy",{}).get("prior_families"),pure_concepts=exploration["payload"].get("pure_concepts")),exploration["payload"].get("response"))
    require(exploration==expected,"ART_EXPLORATION_DRIFT")
    if skills:
        base=request_art_selection(strategy,identity,_legacy_exploration_view(strategy,identity,exploration))["payload"]
        guides=_skill_guides()
        return seal({**base,"schema":"SALY_ART_SELECTION_REQUEST_V3","exploration":exploration,
            "knowledge":request_art_concept(strategy,identity)["payload"]["knowledge"],**guides,
            "instruction":base["instruction"]+"\n"+SKILL_SELECTION+
                ("\nCompara la comprensión inicial, la relación texto-imagen y las familias. Si la familia aparece en antecedentes, explica por qué repetirla aporta algo al objetivo; si no, elige otra." if "composition_policy" in exploration["payload"] else ""),
            **({"pure_concepts":exploration["payload"]["pure_concepts"]} if "pure_concepts" in exploration["payload"] else {}),
            "response_fields":base["response_fields"]+["anti_pattern_check"],
            **({"instruction":base["instruction"]+"\n"+SKILL_SELECTION+"\nFASE B: compara divergencia de lenguaje material en los cuatro ejes, significado y antecedentes. Registra riesgos pertinentes desde ambas colecciones canónicas signals y advertising_observations, incluida reincidencia de motivos si aparece; cuestiona conservar, transformar o retirar, sin prohibir. No confundas cambio de familia con originalidad."} if "pure_concepts" in exploration["payload"] else {})})
    return seal({"schema":"SALY_ART_SELECTION_REQUEST_V1","role":"NATIVE_GPT_ART_DIRECTOR",
        "strategy":strategy,"identity":identity,"exploration":exploration,
        "criteria":list(ART_SELECTION_CRITERIA),
        "instruction":"Compara los dos territorios ya fijados frente al objetivo: adecuación al mensaje, conexión con audiencia, diferenciación y potencial compositivo en SOCIAL 4:5. Para cada criterio indica una preferencia o empate y justifica con una comparación concreta de ambos. Elige un solo territorio y explica el tradeoff decisivo y por qué descartas el otro. No cambies territorios ni construyas capas. No hay suma automática ni aprobación artística independiente.",
        "response_fields":["schema","request_sha256","comparison","selected","selection_reason","rejection_reasons"],
        "effect_authority":False})

def accept_art_selection(packet,response):
    p=packet["payload"]
    skills=p.get("schema")=="SALY_ART_SELECTION_REQUEST_V3"
    require(packet==request_art_selection(p["strategy"],p["identity"],p["exploration"]),"ART_SELECTION_REQUEST_DRIFT")
    fields(response," ".join(p["response_fields"]),"ART_SELECTION_RESPONSE_FIELDS")
    require(response["schema"]==("SALY_ART_SELECTION_RESPONSE_V3" if skills else "SALY_ART_SELECTION_RESPONSE_V1") and response["request_sha256"]==packet["sha256"],"ART_SELECTION_BINDING")
    full=p["exploration"]["payload"]["response"]["territories"]
    ts=[{k:t[k] for k in CONCEPT_TERRITORY} for t in full]
    names=[t["name"] for t in ts]
    cmp=response["comparison"]
    fields(cmp," ".join(ART_SELECTION_CRITERIA),"ART_SELECTION_COMPARISON_COVERAGE")
    for item in cmp.values():
        fields(item,"preferred evidence","ART_SELECTION_COMPARISON_FIELDS")
        require(item["preferred"] in [*names,"TIE"] and note(item["evidence"]),"ART_SELECTION_COMPARISON_INVALID")
    require(len({" ".join(_concept_words(x["evidence"])) for x in cmp.values()})==len(ART_SELECTION_CRITERIA),
            "ART_SELECTION_COMPARISON_REPEATED")
    require(response["selected"] in names,"ART_CONCEPT_SELECTION")
    # Reuse the original selection contract and keep its downstream response shape.
    cr=request_art_concept(p["strategy"],p["identity"])
    legacy=accept_art_concept(cr,{"schema":"SALY_ART_CONCEPT_RESPONSE_V1","request_sha256":cr["sha256"],
        "territories":ts,**{k:response[k] for k in ("selected","selection_reason","rejection_reasons")}})
    if skills:
        check=response["anti_pattern_check"]
        known=set(pattern_catalogue(p["anti_pattern_ai"]["guidance"]))
        require(isinstance(check,list) and bool(check),"SKILL_ANTI_PATTERN_CHECK_EMPTY")
        for row in check:
            fields(row,"signal_id risk treatment","SKILL_ANTI_PATTERN_CHECK_FIELDS")
            require(row["signal_id"] in known and note(row["risk"]) and note(row["treatment"])
                    and not _near_same(row["risk"],row["treatment"]),"SKILL_ANTI_PATTERN_CHECK_INVALID")
        require(len({r["signal_id"] for r in check})==len(check),"SKILL_ANTI_PATTERN_CHECK_DUPLICATE")
        chosen=next(t for t in full if t["name"]==response["selected"])
        return seal({**legacy["payload"],"decision_version":"V3","exploration_receipt":p["exploration"],
                     "selection_request_sha256":packet["sha256"],"selection_response":response,
                     "selected_skill_basis":{k:deepcopy(chosen[k]) for k in SKILL_TERRITORY_FIELDS}})
    return seal({**legacy["payload"],"decision_version":"V2","exploration_receipt":p["exploration"],
                 "selection_request_sha256":packet["sha256"],"selection_response":response})

def verify_art_concept(decision,strategy,identity):
    require(isinstance(decision,dict) and set(decision)=={"payload","sha256"}
            and isinstance(decision["payload"],dict),"ART_CONCEPT_DECISION_REQUIRED")
    if decision["payload"].get("decision_version") in ("V2","V3"):
        packet=request_art_selection(strategy,identity,decision["payload"].get("exploration_receipt"))
        expected=accept_art_selection(packet,decision["payload"].get("selection_response"))
    else:
        expected=accept_art_concept(request_art_concept(strategy,identity),decision["payload"].get("response"))
    require(decision==expected,"ART_CONCEPT_DECISION_DRIFT")
    return expected

def verify_concept_blueprint(decision,response):
    selected=decision["payload"]["selected_concept"]
    concepts=decision["payload"]["response"]["territories"]
    vision=response["artistic_vision"]
    require(response["concept"]==selected["concept"] and vision["selected"]==selected["name"]
            and response["exploration"]==[t["name"] for t in concepts]
            and vision["territories"]==[{k:t[k] for k in ("name","approach","benefit","risk","counterfactual")} for t in concepts],
            "ART_CONCEPT_BLUEPRINT_DRIFT")
    require(len({" ".join(_concept_words(v)) for v in vision["dimension_rationale"].values()})==6,
            "ART_CONCEPT_DIMENSION_RATIONALE_REPEATED")
    # Structural and lexical controls only, not semantic artistic approval.

def validate_staged_composition(response, direction_fields):
    """V2 staged producer contract: explicit projection evidence, not semantic QA."""
    from itertools import combinations
    direction=response["direction"]
    require(not any(_near_same(a,b) for a,b in combinations(direction.values(),2)),
            "ART_DIRECTION_INSTRUCTIONS_REPEATED")
    layers=response["layers"]
    names=[l["id"] for l in layers]
    by_id={l["id"]:l for l in layers}
    order=response["reading_order"]
    require(isinstance(order,list) and all(isinstance(k,str) for k in order)
            and len(order)==len(names) and set(order)==set(names),"ART_READING_ORDER_COVERAGE")
    # Existing compositor consumes layers in paint order. A full-canvas generated
    # scene has no certified alpha mask: it cannot paint over locked copy/logo.
    for i,l in enumerate(layers):
        if l["kind"]=="generated" and l["box"]==[0,0,1080,1350]:
            require(not any(a["kind"] in ("text","cta","logo") for a in layers[:i]),
                    "ART_FULL_SCENE_OCCLUDES_LOCKED_CONTENT")
    # Exact coincident text boxes with identical alignment are a collision.
    # Partial/intentional layering is not prohibited by this structural check.
    texts=[l for l in layers if l["kind"] in ("text","cta")]
    for a,b in combinations(texts,2):
        require(not (a["box"]==b["box"] and
            all(a["text_layout"][k]==b["text_layout"][k] for k in ("align","vertical_align"))),
            "ART_TEXT_BOX_COLLISION")
    bindings=response["direction_bindings"]
    fields(bindings," ".join(direction_fields),"ART_DIRECTION_BINDINGS_COVERAGE")
    resource_axes={l["id"]:set() for l in layers if l["kind"]=="generated"}
    resource_excerpts={k:set() for k in resource_axes}
    for axis in direction_fields:
        links=bindings[axis]
        require(isinstance(links,list) and bool(links),"ART_DIRECTION_BINDING_EMPTY:"+axis)
        for link in links:
            fields(link,"layer field source_excerpt layer_excerpt","ART_DIRECTION_BINDING_FIELDS")
            lid,field=link["layer"],link["field"]
            require(isinstance(lid,str) and lid in by_id and field in ("instruction","resource"),
                    "ART_DIRECTION_BINDING_TARGET")
            layer=by_id[lid]
            require(field!="resource" or layer["kind"]=="generated","ART_DIRECTION_BINDING_TARGET")
            source,target=link["source_excerpt"],link["layer_excerpt"]
            require(note(source) and note(target) and source in direction[axis]
                    and isinstance(layer[field],str) and target in layer[field]
                    and len(set(_concept_words(source)))>=3 and len(set(_concept_words(target)))>=3,
                    "ART_DIRECTION_BINDING_EVIDENCE:"+axis)
            if field=="resource":
                normalized=" ".join(_concept_words(target))
                require(normalized not in resource_excerpts[lid],"ART_RESOURCE_DIRECTION_REUSED_EXCERPT")
                resource_excerpts[lid].add(normalized)
                resource_axes[lid].add(axis)
    for lid,axes in resource_axes.items():
        require(bool(axes),"ART_RESOURCE_DIRECTION_UNBOUND:"+lid)
        if by_id[lid]["box"]==[0,0,1080,1350]:
            require({"scene","style","background","visual_impact"}<=axes,
                    "ART_FULL_SCENE_DIRECTION_COVERAGE:"+lid)
    return {"schema":"SALY_ART_PRODUCER_PROJECTION_V1","stack_order":names,
            "reading_order":deepcopy(order),"direction_bindings":deepcopy(bindings),
            "resource_direction_axes":{k:sorted(v) for k,v in resource_axes.items()},
            "semantic_quality":"NOT_EVALUATED"}

def skills_concept_route(strategy, identity, exploration_response=None, selection_response=None):
    """V3 staged entry for producers: exploration, then selection, then a sealed concept decision.
    Each step stops with the exact sealed request while its native response is missing."""
    er=request_art_exploration(strategy,identity,skills=True)
    if exploration_response is None:
        require(selection_response is None,"SKILLS_ROUTE_EXPLORATION_FIRST")
        return {"state":"AWAITING_EXPLORATION_RESPONSE","request":er}
    exploration=accept_art_exploration(er,exploration_response)
    sr=request_art_selection(strategy,identity,exploration)
    if selection_response is None:
        return {"state":"AWAITING_SELECTION_RESPONSE","request":sr}
    return {"state":"CONCEPT_SELECTED","decision":accept_art_selection(sr,selection_response)}

def request_blueprint(strategy, identity, *, enriched=False, anti_ai=False, advertising=False, flexible_cta=False, concept_decision=None):
    require(not flexible_cta or advertising, "CTA_FLEX_ADVERTISING_REQUIRED")
    require(not anti_ai or enriched, "ANTI_AI_ENRICHED_REQUIRED")
    require(not advertising or (enriched and anti_ai), "ADVERTISING_DIRECTION_REQUIRES_ANTI_AI")
    require(isinstance(strategy, dict) and strategy.get("state") == "STRATEGY_RESPONSE_ACCEPTED", "BLUEPRINT_STRATEGY_REQUIRED")
    brief = strategy["brief"]
    require("direction" not in brief, "BLUEPRINT_PREDETERMINED_LAYOUT")
    require(accept_strategy(strategy_packet(brief, [1080, 1350], strategy.get("company"), strategy.get("art_direction")), strategy["strategy"]) == strategy, "BLUEPRINT_STRATEGY_DRIFT")
    require(strategy.get("art_direction") == identity.get("art_direction"), "ART_DIRECTION_BINDING_DRIFT")
    require(identity.get("art_direction") is None or advertising, "ART_DIRECTION_ADVERTISING_REQUIRED")
    require(identity.get("scope") in ("CANDIDATE_MANIFEST_ONLY", "RESOLVED_EXPLORATORY") and identity.get("effect_authority") is False, "BLUEPRINT_IDENTITY_SCOPE")
    payload = {"schema": "SALY_ART_BLUEPRINT_REQUEST_V1", "role": "NATIVE_GPT_ART_DIRECTOR",
                 "instruction": ART, "strategy": strategy, "identity": identity, "canvas": [1080, 1350],
                 "response_fields": ["schema", "request_sha256", "concept", "exploration", "rationale",
                                     "direction", "backdrop_role", "layers", "self_critique"],
                 "direction_fields": ["scene", "style", "background", "typography", "hierarchy", "visual_impact"],
                 "layer_fields": ["id", "kind", "box", "instruction", "copy_keys", "color_roles", "font_weight", "text_layout", "resource"],
                 "text_layout_fields": ["size_px", "line_height_px", "tracking_px", "align", "vertical_align", "wrap"],
                 "layer_kinds": ["text", "cta", "logo", "generated"], "effect_authority": False}
    if enriched:
        payload.update(schema="SALY_ART_BLUEPRINT_REQUEST_V2", instruction=ART_ENRICHED, knowledge=creative_knowledge())
        payload["response_fields"] += ["artistic_vision"]
        payload["artistic_vision_fields"] = ["territories", "selected", "dimension_rationale", "source_use", "limitations"]
        payload["territory_fields"] = ["name", "approach", "benefit", "risk", "counterfactual"]
    if anti_ai:
        raw = (ROOT / "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/anti_pattern_ai_v1.json").read_bytes()
        guide = json.loads(raw)
        require(guide["schema"] == "LF_VISUAL_ANTI_PATTERN_AI_GUIDANCE_V1" and guide["effect_authority"] is False, "ANTI_AI_GUIDANCE_INVALID")
        payload["anti_pattern_ai"] = {"sha256": sha256(raw).hexdigest(), "guidance": guide}
        payload["instruction"] += "\n" + guide["director_instruction"]
    if advertising:
        raw = (ROOT / "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/advertising_art_direction_v1.json").read_bytes()
        guide = json.loads(raw)
        require(guide["schema"] == "LF_ADVERTISING_ART_DIRECTION_GUIDANCE_V1" and guide["effect_authority"] is False, "ADVERTISING_GUIDANCE_INVALID")
        payload["advertising_direction"] = {"sha256": sha256(raw).hexdigest(), "guidance": guide}
        payload["instruction"] += "\n" + guide["director_instruction"]
    if flexible_cta:
        payload["cta_treatment_contract"] = cta_contract(allow_accent=identity.get("art_direction") is not None)
        payload["instruction"] += "\n" + payload["cta_treatment_contract"]["instruction"] + "\nEn la capa kind=cta añade cta_treatment con exactamente los campos del contrato; no lo añadas en otras capas."
    if concept_decision is not None:
        require(enriched,"ART_CONCEPT_ENRICHED_REQUIRED")
        payload["concept_decision"]=verify_art_concept(concept_decision,strategy,identity)
        if concept_decision["payload"].get("decision_version") in ("V2","V3"):
            locator=identity.get("logo_locator")
            require(isinstance(locator,dict),"BLUEPRINT_LOGO_LOCATOR_REQUIRED")
            record={k:v for k,v in locator.items() if k not in ("uri","retrieval","bytes_verified")}
            require(locator==verified_logo_locator(record,identity["logo_sha256"]),"BLUEPRINT_LOGO_LOCATOR_DRIFT")
            payload["instruction"] += "\nEl logo se obtiene exclusivamente de identity.logo_locator (Drive autenticado); no inventes ni redibujes el activo. El constructor transmite su ubicación y hash al compositor; los bytes deben verificarse antes de producir."
            payload["response_fields"] += ["reading_order","direction_bindings"]
            payload["producer_projection_contract"]={"schema":"SALY_ART_PRODUCER_PROJECTION_V1","reading_order":"Todos los IDs de capa, en orden perceptivo; no equivale al orden de pintado de fondo a frente.","direction_bindings":{"keys":payload["direction_fields"],"link_fields":["layer","field","source_excerpt","layer_excerpt"],"fields":["instruction","resource"]}}
            payload["instruction"] += "\nDiferencia las seis instrucciones artísticas. Declara reading_order independiente de layers (orden de pintado). Una escena generada de lienzo completo va detrás del copy y logo bloqueados; las cajas de texto coincidentes no deben colisionar. En direction_bindings, por cada dimensión identifica las capas que la materializan y cita fragmentos literales específicos de la instrucción de dirección y del campo instruction o resource de esa capa. Todo recurso generado debe tener vínculos reales; si abarca el lienzo completo, vincula escena, estilo, fondo e impacto visual a fragmentos distintos del prompt. Tipografía y jerarquía pueden vincularse a instrucciones de composición. No sustituyas el prompt autónomo por etiquetas genéricas. Los vínculos comprueban trazabilidad, no garantizan calidad estética."
        if concept_decision["payload"].get("decision_version")=="V3":
            require(anti_ai and advertising,"SKILL_ACCOUNTING_REQUIRES_GUIDES")
            payload["response_fields"] += list(SKILL_BLUEPRINT_FIELDS)
            payload["atlas_dimensions"]=_atlas_dimensions(payload["knowledge"])
            payload["atlas_always_pertinent"]=list(ATLAS_ALWAYS_PERTINENT)
            payload["skill_accounting_contract"]=SKILL_BLUEPRINT_CONTRACT
            payload["instruction"] += "\n"+SKILL_BLUEPRINT
        policy=concept_decision["payload"].get("exploration_receipt",{}).get("payload",{}).get("composition_policy")
        if policy is not None:
            payload["composition_policy"]=deepcopy(policy)
            payload["response_fields"] += ["composition_plan"]
            if "art_direction" in identity:
                payload["instruction"] += ("\nRespeta identity.art_direction (fuente única v0.4.9). Elige backdrop_role "
                    "de sus cuatro roles admitidos. El texto sobre fotografía es opcional; no añadas copy para rellenar zonas.")
            if "advertising_palette" in identity:
                payload["instruction"] += "\n"+identity["advertising_palette"]["instruction"]+(
                    " Elige backdrop_role de identity.advertising_palette.backdrop_roles. "
                    "El texto sobre fotografía es opcional; no añadas copy para rellenar zonas.")
            payload["instruction"] += ("\nComposición publicitaria: construye la familia elegida conforme a sus rasgos observables. No fijes una rejilla de título, fotografía y pie por costumbre. "
                 "En composition_plan declara family, first_read, text_image_relation y overlays: por cada capa de texto, CTA o logo que cruce una escena, "
                 "declara scene_layers (IDs ordenados), contrast_plan y focal_clearance concretos. No cubras texto con la escena. Reserva espacio negativo natural o soporte tonal legible; "
                 "mantén el sujeto focal despejado. Un CTA editorial, franja o contorno es válido si favorece el medio. No conviertas la pieza en una interfaz. Si no hay cruces, overlays es {}.")
        payload["instruction"] += "\nLa selección ya está fijada. Desarrolla solo concept_decision.selected_concept. Conserva literalmente concept, exploration, los territorios y selección de artistic_vision. No maquetes la alternativa descartada. Justifica cada dimensión por su función específica."
    return seal(payload)

def accept_blueprint(packet, response, strategy, identity):
    enriched = packet["payload"].get("schema") == "SALY_ART_BLUEPRINT_REQUEST_V2"
    require(packet == request_blueprint(strategy, identity, enriched=enriched, anti_ai="anti_pattern_ai" in packet["payload"], advertising="advertising_direction" in packet["payload"], flexible_cta="cta_treatment_contract" in packet["payload"], concept_decision=packet["payload"].get("concept_decision")), "BLUEPRINT_PACKET_CHANGED")
    p = packet["payload"]
    fields(response, " ".join(p["response_fields"]), "BLUEPRINT_RESPONSE_FIELDS")
    require(response["schema"] == ("SALY_ART_BLUEPRINT_RESPONSE_V2" if enriched else "SALY_ART_BLUEPRINT_RESPONSE_V1") and response["request_sha256"] == packet["sha256"], "BLUEPRINT_RESPONSE_BINDING")
    require(all(note(response[k]) for k in ("concept", "rationale", "self_critique")), "BLUEPRINT_ART_MISSING")
    require(isinstance(response["exploration"], list) and len(response["exploration"]) >= 2
            and all(note(x) for x in response["exploration"]) and len(set(response["exploration"])) == len(response["exploration"]), "BLUEPRINT_EXPLORATION")
    fields(response["direction"], " ".join(p["direction_fields"]), "BLUEPRINT_DIRECTION_FIELDS")
    require(all(note(x) for x in response["direction"].values()), "BLUEPRINT_DIRECTION_EMPTY")
    vision = response.get("artistic_vision")
    admitted = []
    if enriched:
        fields(vision, " ".join(p["artistic_vision_fields"]), "ART_VISION_FIELDS")
        territories = vision["territories"]
        require(isinstance(territories, list) and len(territories) == len(response["exploration"]), "ART_TERRITORY_COVERAGE")
        for territory in territories:
            fields(territory, " ".join(p["territory_fields"]), "ART_TERRITORY_FIELDS")
            require(all(note(v) for v in territory.values()), "ART_TERRITORY_EMPTY")
        require([t["name"] for t in territories] == response["exploration"] and vision["selected"] in response["exploration"], "ART_TERRITORY_SELECTION")
        fields(vision["dimension_rationale"], " ".join(p["direction_fields"]), "ART_DIMENSION_RATIONALE")
        require(all(note(v) for v in vision["dimension_rationale"].values()), "ART_DIMENSION_RATIONALE_EMPTY")
        by_id = {x["id"]: x for x in p["knowledge"]["sources"]}
        use = vision["source_use"]
        require(isinstance(use, dict) and bool(use) and set(use) <= set(by_id) and all(note(v) for v in use.values()), "ART_SOURCE_USE")
        require(isinstance(vision["limitations"], list) and all(note(v) for v in vision["limitations"]), "ART_LIMITATIONS")
        admitted = [{**deepcopy(by_id[k]), "reported_use": v} for k,v in sorted(use.items())]
        if "concept_decision" in p:
            verify_concept_blueprint(p["concept_decision"],response)
    # The registered manifest takes precedence; only earlier V4 snapshots
    # retain their explicitly pinned historical projection.
    backdrops=identity.get("art_direction",{}).get("backdrop_roles")
    if backdrops is None:
        backdrops=identity.get("advertising_palette",{}).get("backdrop_roles",("white","tech")) if "composition_policy" in p else ("white","tech")
    require(response["backdrop_role"] in backdrops, "BLUEPRINT_BACKDROP")
    brief = strategy["brief"]
    copy_keys = set(brief) - {"objective", "audience"}
    staged="producer_projection_contract" in p
    # JSON objects are unordered; only the declared strategy priority is semantic.
    brief_items=[(k,brief[k]) for k in ("objective","audience",*strategy["strategy"]["message_priority"])] if staged else list(brief.items())
    literal = "\n".join(f"{key}: {value}" for key, value in brief_items) + "\nFormato 1080 × 1350"
    source_text = canonical(identity).decode("utf-8")
    sources = [{"id": "IDENTITY", "business_code": "SALY", "ref": identity["source"],
                "version": identity["manifest_revision"], "status": "CANDIDATE", "text": source_text,
                "sha256": sha256(source_text.encode()).hexdigest()}]
    sources += [{**{k: x[k] for k in ("id", "ref", "version", "status", "text", "sha256")}, "business_code": "SALY"} for x in admitted]
    requirements = [{"id": key, "source": "REQUEST", "quote": value} for key, value in brief_items]
    requirements += [{"id": "format", "source": "REQUEST", "quote": "1080 × 1350"},
                     {"id": "identity", "source": "IDENTITY", "quote": identity["logo_sha256"]}]
    layers = response["layers"]
    require(isinstance(layers, list) and bool(layers), "BLUEPRINT_LAYERS")
    components, regions, seen_ids, seen_copy, pending = [], [], set(), [], []
    logo_count = cta_count = 0
    for layer in layers:
        flex = "cta_treatment_contract" in p and layer.get("kind") == "cta"
        fields(layer, " ".join(p["layer_fields"] + (["cta_treatment"] if flex else [])), "BLUEPRINT_LAYER_FIELDS")
        lid, kind, box, keys = layer["id"], layer["kind"], layer["box"], layer["copy_keys"]
        require(note(lid) and lid not in seen_ids and kind in p["layer_kinds"] and note(layer["instruction"]), "BLUEPRINT_LAYER")
        seen_ids.add(lid)
        require(isinstance(box, list) and len(box) == 4 and all(type(x) is int for x in box)
                and min(box[:2]) >= 0 and min(box[2:]) > 0 and box[0]+box[2] <= 1080 and box[1]+box[3] <= 1350, "BLUEPRINT_GEOMETRY")
        require(isinstance(keys, list) and all(isinstance(k, str) and k in copy_keys for k in keys), "BLUEPRINT_COPY_KEY")
        require(isinstance(layer["color_roles"], list) and all(isinstance(k, str) and k in identity["colors"] for k in layer["color_roles"]), "BLUEPRINT_COLOR_ROLE")
        if kind in ("text", "cta"):
            require(keys and type(layer["font_weight"]) is int and layer["font_weight"] in identity["font_weights"]
                    and layer["resource"] is None and layer["color_roles"], "BLUEPRINT_TEXT_SPEC")
            typography = layer["text_layout"]
            fields(typography, " ".join(p["text_layout_fields"]), "BLUEPRINT_TYPOGRAPHY_FIELDS")
            require(type(typography["size_px"]) is int and 0 < typography["size_px"] <= box[3]
                    and type(typography["line_height_px"]) is int and typography["size_px"] <= typography["line_height_px"] <= box[3]
                    and type(typography["tracking_px"]) in (int, float) and -typography["size_px"]/4 <= typography["tracking_px"] <= typography["size_px"]
                    and typography["align"] in ("left", "center", "right", "justify")
                    and typography["vertical_align"] in ("top", "center", "bottom") and type(typography["wrap"]) is bool,
                    "BLUEPRINT_TYPOGRAPHY_GEOMETRY")
            require((kind == "cta") == ("cta" in keys), "BLUEPRINT_CTA_ROLE")
            if kind == "cta":
                require(keys == ["cta"], "BLUEPRINT_CTA_IDENTITY")
                if flex:
                    validate_cta(layer["cta_treatment"], box, typography, layer["color_roles"], allow_accent=identity.get("art_direction") is not None)
                else:
                    require(set(layer["color_roles"]) == {"cta", "on_cta"}, "BLUEPRINT_CTA_IDENTITY")
                cta_count += 1
            pending.append({"layer": lid, "need": "FONT_FILE", "weight": layer["font_weight"]})
        else:
            require(not keys and layer["font_weight"] is None and layer["text_layout"] is None and note(layer["resource"]), "BLUEPRINT_ASSET_SPEC")
            if kind == "logo":
                require(layer["resource"] == "OFFICIAL_LOGO", "BLUEPRINT_LOGO_ROLE")
                logo_count += 1
                logo_need={"layer":lid,"need":"LOGO_BYTES","sha256":identity["logo_sha256"]}
                if "logo_locator" in identity:
                    logo_need["locator"]=deepcopy(identity["logo_locator"])
                pending.append(logo_need)
            else:
                pending.append({"layer": lid, "need": "GENERATED_RESOURCE", "description": layer["resource"]})
        seen_copy.extend(keys)
        owner = "NATIVE" if kind == "generated" else "COMPOSITOR"
        components.append({"name": lid, "owner": owner, "freedom": "FREE" if owner == "NATIVE" else "LOCK",
                           "instruction": layer["instruction"], "copy": [brief[k] for k in keys],
                           "source_ids": ["REQUEST", "IDENTITY"], "requirements": keys or ["objective", "identity"]})
        regions.append({"name": lid, "owner": owner, "box": box, "coverage": "BOX", "ops": []})
    require(set(seen_copy) == copy_keys and len(seen_copy) == len(copy_keys), "BLUEPRINT_COPY_COVERAGE")
    require(logo_count == 1 and cta_count == 1, "BLUEPRINT_LOGO_CTA_COVERAGE")
    layout = {"canvas": [1080, 1350], "backdrop": {"kind": "COLOR", "source_id": response["backdrop_role"]}, "regions": regions}
    lock = {"hierarchy": [c["name"] for c in components], "intent": brief["objective"],
            "art": response["concept"], "composition_layout": layout, "layer_specs": deepcopy(layers)}
    accounting=None
    if "skill_accounting_contract" in p:
        accounting=validate_skill_accounting(response,p)
    composition_check=validate_ad_composition(response,p) if "composition_policy" in p else None
    if staged:
        projection=validate_staged_composition(response,p["direction_fields"])
        # Legacy hierarchy remains the component coverage index. Explicit reading
        # and stacking orders are distinct, locked fields for this staged route.
        lock.update(stack_order=projection["stack_order"],reading_order=projection["reading_order"],
                    direction_bindings=projection["direction_bindings"])
    guided = ["Preserve selected artistic narrative and brand hierarchy"]
    free = ["Explore scene and graphic treatments before freezing the selected blueprint"]
    bp = {"schema_version": "CREATIVE_VISUAL_BLUEPRINT_V1", "mode": "PLAN_ONLY", "brand": "SALY",
          **lock, "guided": guided, "free": free, "design_lock": {"LOCK": lock, "GUIDED": guided, "FREE": free}}
    all_ids = [r["id"] for r in requirements]
    plan = {"business_code": "SALY", "literal_request": literal, "blueprint": bp,
            "presentation": {"mode": "FULL_SCENE", "destination": "SOCIAL 1080 × 1350"},
            "direction": {k: {"instruction": v, "rationale": vision["dimension_rationale"][k] if enriched else response["rationale"], "requirements": all_ids} for k,v in response["direction"].items()},
            "components": components, "sources": sources, "requirements": requirements}
    checked = preflight(plan)
    artifact = {"state": "BLUEPRINT_STRUCTURAL_PASS_SEMANTIC_PENDING", "request_sha256": packet["sha256"],
                 "strategy": strategy, "identity": identity, "art_response": response, "plan": plan,
                 "preflight": checked, "resource_requirements": pending, "next_stage": "DESIGN_SYSTEM",
                 "render_executed": False, "effect_authority": False}
    if staged:
        artifact["producer_projection"]=projection
    if accounting is not None:
        artifact["skill_accounting"]=accounting
    if composition_check is not None:
        artifact["composition_check"]=composition_check
    if enriched:
        artifact.update(effective_request=deepcopy(packet), artistic_vision=deepcopy(vision),
                        admitted_sources=admitted, source_use_status="AUTHOR_REPORTED_NOT_INDEPENDENTLY_VERIFIED",
                        native_resource_requests=[seal({"layer": l["id"], "box": l["box"],
                            "prompt": l["resource"] + (("\nDirección artística de la pieza: " +
                                identity["art_direction"]["direction"]["composition"] + " " +
                                identity["art_direction"]["direction"]["photography"] + " " +
                                identity["art_direction"]["direction"]["color"] +
                                " Aplicar solo los elementos pertinentes al encargo de esta capa y al tratamiento ya seleccionado; conservar el literal y dejar al compositor el logo y CTA.")
                                if "art_direction" in identity else ""),
                            "placement_instruction": l["instruction"],
                            **({"art_direction": deepcopy(identity["art_direction"])} if "art_direction" in identity else {}),
                            "status": "PREPARED_NOT_SENT", "effect_authority": False})
                            for l in layers if l["kind"] == "generated"])
    return seal(artifact)


# Preventive adaptation of the existing native visual judge role; no final-image
# assessment, new provider, independent-attestation claim or production authority.
REVIEW_LENSES = ("text_density", "communication_semantics", "visual_language",
                 "perceptual_balance", "production_instructions")
BLUEPRINT_JUDGE = """Revisa el blueprint antes de entregarlo a identidad y producción. Eres el rol evaluador, no el autor. Evalúa el encargo, audiencia, canal, escala y función de cada elemento; no leas la autocrítica ni justificación del director como evidencia. Adapta el criterio al medio: publicidad editorial, interfaz funcional u otro según corresponda. Busca solamente problemas materiales o mejoras pertinentes; una solución válida puede pasar sin correcciones.
Densidad textual: analiza volumen y agrupación, longitud de líneas, jerarquía, redundancia semántica y superficie prevista para lectura; no impongas número máximo de palabras ni elimines copy obligatorio. Semántica comunicativa: comprueba intención, significado explícito e implícito, tono, coherencia de mensaje y CTA, y fidelidad al brief sin inventar beneficios. Lenguaje visual: interpreta señales sutiles en instrucciones, geometría y relaciones entre capas (filas repetidas, cápsulas, cajas, checks, iconos, bordes, microetiquetas, tarjetas, llamados simultáneos); identifica si en conjunto comunican formulario, checklist o interfaz cuando el objetivo exige publicidad. No penalices esos recursos por nombre o presencia si cumplen una función pertinente; no fuerces minimalismo. Balance perceptual: estima saturación cromática y visual prevista, escala, peso de focos, ritmo, respiración y competencia de acentos. Instrucciones de producción: detecta indicaciones ambiguas, contradictorias, genéricas o que inducen al generador a añadir UI, copy, claims o marcas no pedidos. Sugiere instrucciones positivas, concretas y sutiles que preserven la tesis del director; no impongas una receta ni reescribas el brief.
Por cada lente, devuelve PASS, ADJUST (defecto material que impide entregar) o NOT_ASSESSABLE si falta evidencia del plan. Cita las capas reales relevantes, describe evidencia del blueprint y propone acción concreta o qué conservar. Para ADJUST identifica el problema y su efecto, y cómo corregirlo sin prescribir una estética arbitraria. Si no puede evaluarse, señala la evidencia que falta. No inventes una imagen observada: esta es una predicción sobre el plan; saturación efectiva, legibilidad raster y juicio visual final quedan fuera. Devuelve únicamente los campos solicitados."""

def request_blueprint_review(artifact, *, attempt_context=None, specialized=False):
    p = artifact["payload"]
    require(artifact == seal(p) and p["state"] == "BLUEPRINT_STRUCTURAL_PASS_SEMANTIC_PENDING"
            and p["effect_authority"] is False, "BLUEPRINT_REVIEW_SUBJECT_INVALID")
    plan = p["plan"]
    # Exclude the author's rationale, alternatives and self-critique.
    payload = {"schema": "SALY_BLUEPRINT_PREVENTIVE_REVIEW_REQUEST_V1",
                 "role": "NATIVE_GPT_VISUAL_JUDGE", "phase": "PRE_PRODUCTION_BLUEPRINT",
                 "instruction": BLUEPRINT_JUDGE, "blueprint_sha256": artifact["sha256"],
                 "brief": deepcopy(p["strategy"]["brief"]),
                 "message_priority": deepcopy(p["strategy"]["strategy"]["message_priority"]),
                 "medium": deepcopy(plan["presentation"]),
                 "identity": deepcopy(p["identity"]),
                 "concept": p["art_response"]["concept"],
                 "direction": deepcopy(p["art_response"]["direction"]),
                 "backdrop_role": p["art_response"]["backdrop_role"],
                 "canvas": deepcopy(plan["blueprint"]["composition_layout"]["canvas"]),
                 "layers": deepcopy(plan["blueprint"]["layer_specs"]),
                 "lenses": list(REVIEW_LENSES),
                 "response_fields": ["schema", "request_sha256", "criteria"],
                 "criterion_fields": ["status", "layer_ids", "evidence", "action"],
                 "effect_authority": False}
    if "art_direction" in p["identity"]:
        payload["instruction"] += "\nEvalúa la coherencia del tratamiento elegido con la dirección artística recibida; verifica libertad de composición y uso cromático sin exigir geometrías repetidas."
    if attempt_context is not None:
        payload["attempt_context"] = deepcopy(attempt_context)
    if specialized:
        import runpy
        adapter = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/adapter.py"))
        effective = p.get("effective_request", {}).get("payload", {})
        payload = adapter["specialize"](payload, p["art_response"], anti_ai=effective.get("anti_pattern_ai"), advertising=effective.get("advertising_direction"))
        if "cta_treatment_contract" in effective:
            payload["cta_treatment_contract"] = deepcopy(effective["cta_treatment_contract"])
            payload["instruction"] += "\n" + effective["cta_treatment_contract"]["instruction"] + "\nEvalúa ADVERTISING_CTA contra este contrato explícito actual; no contra el límite histórico de radio 14px. Valida pertinencia, contraste previsto y consistencia del tratamiento."
    else:
        require("anti_pattern_ai" not in p.get("effective_request", {}).get("payload", {}), "ANTI_AI_SPECIALIZED_REVIEW_REQUIRED")
    if "composition_check" in p:
        require(specialized,"ART_COMPOSITION_SPECIALIZED_REVIEW_REQUIRED")
        if "advertising_palette" in p["identity"]:
            payload["instruction"] += ("\nJuzga el color según identidad.advertising_palette: propósito semántico, "
                "reconocimiento de SALY, contraste de texto/acción/logo y competencia focal. "
                "No penalices cantidad de colores, proporciones o fondo oscuro por sí mismos; tampoco exijas lima ni secundarios por cuota.")
        payload["composition_check"]=deepcopy(p["composition_check"])
        payload["composition_plan"]=deepcopy(p["art_response"]["composition_plan"])
        payload["composition_questions"]={"first_read":"¿Qué entiende un trabajador sin contexto de un vistazo? ¿Identifica oferta, acción y elegibilidad?",
            "text_image_relation":"¿La imagen aporta significado o solo decora? ¿Texto e imagen trabajan juntos sin repetirse?",
            "focal_competition":"¿Hay foco único, jerarquía y respiración? Evalúa el ruido y la relación entre elementos.",
            "slide_pattern":"¿Parece una presentación o interfaz por franjas o cajas? Si esta estructura es pertinente, justifícala por el mensaje.",
            "mobile_legibility":"¿Son legibles mensaje y condiciones a ancho móvil simulado? Revisa contrastes previstos y áreas que se cruzan.",
            "repetition":"¿La familia coincide con antecedentes aportados? Si sí, ¿existe una razón comunicativa concreta? Si no hay antecedentes, no afirmes diversidad histórica."}
        payload["response_fields"] += ["composition_review"]
        payload["instruction"] += ("\nResponde composition_review con las seis claves de composition_questions; por cada una usa status, layer_ids, evidence, action; "
             "PASS, ADJUST o NOT_ASSESSABLE. Es una hipótesis de lectura rápida sobre el plano, no una prueba de cinco segundos con personas. "
             "Ayúdate de la relación texto-imagen: si se pierde comprensión o hay estructura de diapositiva injustificada, ADJUST. "
             "Si hay repetición, exige evidencia de necesidad específica o ADJUST. Si falta historial, evalúa solo diversidad de las alternativas y declara el límite.")
    exploration=p.get("effective_request",{}).get("payload",{}).get("concept_decision",{}).get("payload",{}).get("exploration_receipt",{}).get("payload",{})
    if "pure_concepts" in exploration:
        require(specialized,"ART_CREATIVE_SPECIALIZED_REVIEW_REQUIRED")
        pure=exploration["pure_concepts"]["payload"]
        payload["creative_comparison"]={
            "concepts":deepcopy(pure["response"]["territories"]),
            "alternatives":[{k:deepcopy(t[k]) for k in ("name","concept","graphic_language","visual_structure","composition_intent")}
                            for t in exploration["response"]["territories"]],
            "memory":deepcopy(pure["request"]["payload"]["memory"]),
            "brand_graphic_language":deepcopy(pure["request"]["payload"]["graphic_language"])}
        payload["creative_questions"]=deepcopy(CREATIVE_REVIEW_QUESTIONS)
        for row in effective["anti_pattern_ai"]["guidance"]["advertising_observations"]:
            payload["creative_questions"][row["id"]]=row["signal"]+": "+row["interpretation"]+" Contrasta antecedentes y el plan; deja evidencia incluso si no aparece."
        payload["response_fields"] += ["creative_review"]
        payload["instruction"] += ("\nComo evaluador creativo separado del autor, responde creative_review por cada creative_questions "
            "con status, layer_ids, evidence y action; contrasta alternativas y plan concretos, no la autocrítica del autor. "
            "Evalúa en particular recurrencia de cada patrón publicitario canónico, también cuando está ausente con razón. "
            "No exijas originalidad absoluta ni formas nuevas; ADJUST ante repetición inercial o recursos sin aporte. "
            "NOT_ASSESSABLE si falta evidencia indispensable; si no hay historial, declara alcance y compara alternativas. "
            "Evalúa sustitución de marca como contrafactual, no como prueba humana. Conserva activos oficiales y declara huecos de primitivos. "
            "Cita capas y una acción de preservación o corrección; identifica recursos ganadores candidatos, no promociones ni resultados comerciales.")
    return seal(payload)

def accept_blueprint_review(artifact, packet, response, *, attempt_context=None, specialized=False):
    require(packet == request_blueprint_review(artifact, attempt_context=attempt_context, specialized=specialized), "BLUEPRINT_REVIEW_PACKET_DRIFT")
    fields(response, " ".join(packet["payload"]["response_fields"]), "BLUEPRINT_REVIEW_FIELDS")
    schema = "SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2" if specialized else "SALY_BLUEPRINT_PREVENTIVE_REVIEW_RESPONSE_V1"
    require(response["schema"] == schema
            and response["request_sha256"] == packet["sha256"], "BLUEPRINT_REVIEW_BINDING")
    criteria = response["criteria"]
    if specialized:
        import runpy
        adapter = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/adapter.py"))
        criteria = adapter["project"](packet["payload"], response)
    fields(criteria, " ".join(REVIEW_LENSES), "BLUEPRINT_REVIEW_COVERAGE")
    layer_ids = {l["id"] for l in packet["payload"]["layers"]}
    for name, row in criteria.items():
        fields(row, "status layer_ids evidence action", "BLUEPRINT_REVIEW_CRITERION_FIELDS")
        require(row["status"] in ("PASS", "ADJUST", "NOT_ASSESSABLE")
                and note(row["evidence"]) and note(row["action"]), "BLUEPRINT_REVIEW_CRITERION_INVALID:" + name)
        ids = row["layer_ids"]
        require(isinstance(ids, list) and all(isinstance(x, str) and x in layer_ids for x in ids)
                and len(ids) == len(set(ids)), "BLUEPRINT_REVIEW_LAYER_REF:" + name)
        # A material adjustment must reference actual layers, not merely a preference.
        require(specialized or row["status"] != "ADJUST" or bool(ids), "BLUEPRINT_REVIEW_ADJUST_EVIDENCE:" + name)
    if "composition_questions" in packet["payload"]:
        extra=response["composition_review"]
        fields(extra," ".join(COMPOSITION_REVIEW),"ART_COMPOSITION_REVIEW_COVERAGE")
        for key,lens in COMPOSITION_REVIEW.items():
            row=extra[key]
            fields(row,"status layer_ids evidence action","ART_COMPOSITION_REVIEW_FIELDS")
            require(row["status"] in ("PASS","ADJUST","NOT_ASSESSABLE") and note(row["evidence"]) and note(row["action"])
                    and isinstance(row["layer_ids"],list) and all(isinstance(i,str) and i in layer_ids for i in row["layer_ids"])
                    and len(row["layer_ids"])==len(set(row["layer_ids"])) and bool(row["layer_ids"]),"ART_COMPOSITION_REVIEW_EVIDENCE:"+key)
            current=criteria[lens]
            order={"PASS":0,"NOT_ASSESSABLE":1,"ADJUST":2}
            current["status"]=max(current["status"],row["status"],key=order.get)
            current["layer_ids"]=sorted(set(current["layer_ids"]+row["layer_ids"]))
            current["evidence"] += "; "+key+": "+row["evidence"]
            current["action"] += "; "+key+": "+row["action"]
    if "creative_questions" in packet["payload"]:
        extra=response["creative_review"]
        fields(extra," ".join(packet["payload"]["creative_questions"]),"ART_CREATIVE_REVIEW_COVERAGE")
        current=criteria["visual_language"]
        order={"PASS":0,"NOT_ASSESSABLE":1,"ADJUST":2}
        for key,row in extra.items():
            fields(row,"status layer_ids evidence action","ART_CREATIVE_REVIEW_FIELDS")
            require(row["status"] in order and note(row["evidence"]) and note(row["action"])
                    and isinstance(row["layer_ids"],list) and bool(row["layer_ids"])
                    and len(set(row["layer_ids"]))==len(row["layer_ids"]) and set(row["layer_ids"])<=layer_ids,
                    "ART_CREATIVE_REVIEW_EVIDENCE:"+key)
            current["status"]=max(current["status"],row["status"],key=order.get)
            current["layer_ids"]=sorted(set(current["layer_ids"]+row["layer_ids"]))
            current["evidence"]+="; "+key+": "+row["evidence"]
            current["action"]+="; "+key+": "+row["action"]
    adjustments = [k for k, v in criteria.items() if v["status"] == "ADJUST"]
    missing = [k for k, v in criteria.items() if v["status"] == "NOT_ASSESSABLE"]
    state = "RETURN_TO_ART_DIRECTION" if adjustments else "REVIEW_INCOMPLETE" if missing else "BLUEPRINT_REVIEW_PASS"
    receipt = {"state": state, "blueprint_sha256": artifact["sha256"],
                 "request_sha256": packet["sha256"], "response": deepcopy(response),
                 "adjustments": adjustments, "missing_evidence": missing,
                 "next_stage": "DESIGN_SYSTEM" if state == "BLUEPRINT_REVIEW_PASS" else "ART_DIRECTION",
                 "review_scope": "PLAN_ONLY", "review_provenance": "SUPPLIED_RESPONSE_NOT_INDEPENDENTLY_ATTESTED",
                 "final_visual_qa": False, "effect_authority": False}
    if specialized:
        receipt.update(projected_criteria=criteria, specialization_sha256=packet["payload"]["specialization"]["sha256"])
    return seal(receipt)


# This bounded, caller-carried candidate history is replayed, not trusted as a
# counter. No global run authority or independent-review attestation is implied.
BLUEPRINT_REVIEW_MAX_ATTEMPTS = 3

def review_blueprint_cycle(artifact, strategy, identity, history, response=None, *, specialized=False):
    require(isinstance(history, list) and len(history) < BLUEPRINT_REVIEW_MAX_ATTEMPTS,
            "BLUEPRINT_REVIEW_ATTEMPT_LIMIT")
    anti_ai = "anti_pattern_ai" in artifact["payload"].get("effective_request", {}).get("payload", {})
    require(not anti_ai or specialized, "ANTI_AI_SPECIALIZED_REVIEW_REQUIRED")
    advertising = "advertising_direction" in artifact["payload"].get("effective_request", {}).get("payload", {})
    flexible_cta = "cta_treatment_contract" in artifact["payload"].get("effective_request", {}).get("payload", {})
    request = request_blueprint(strategy, identity, enriched=True, anti_ai=anti_ai, advertising=advertising, flexible_cta=flexible_cta, concept_decision=artifact["payload"].get("effective_request",{}).get("payload",{}).get("concept_decision"))
    require(artifact == accept_blueprint(request, artifact["payload"]["art_response"], strategy, identity),
            "BLUEPRINT_ARTIFACT_DRIFT")
    previous = None
    receipts = []
    for index, row in enumerate(history, 1):
        fields(row, "art_response review_response", "BLUEPRINT_REVIEW_HISTORY_FIELDS")
        prior_art = accept_blueprint(request, row["art_response"], strategy, identity)
        context = {"attempt": index, "max_attempts": BLUEPRINT_REVIEW_MAX_ATTEMPTS,
                   "previous_receipt_sha256": previous["sha256"] if previous else None}
        packet = request_blueprint_review(prior_art, attempt_context=context, specialized=specialized)
        previous = accept_blueprint_review(prior_art, packet, row["review_response"], attempt_context=context, specialized=specialized)
        require(previous["payload"]["state"] != "BLUEPRINT_REVIEW_PASS", "BLUEPRINT_REVIEW_ALREADY_PASSED")
        receipts.append(previous)
    attempt = len(history) + 1
    context = {"attempt": attempt, "max_attempts": BLUEPRINT_REVIEW_MAX_ATTEMPTS,
               "previous_receipt_sha256": previous["sha256"] if previous else None}
    packet = request_blueprint_review(artifact, attempt_context=context, specialized=specialized)
    result = {"state": "AWAITING_JUDGE_RESPONSE", "attempt": attempt,
              "max_attempts": BLUEPRINT_REVIEW_MAX_ATTEMPTS,
              "blueprint_sha256": artifact["sha256"], "review_request": packet,
              "history": deepcopy(history), "receipts": receipts,
              "next_stage": "PREVENTIVE_JUDGE", "effect_authority": False}
    if response is None:
        return seal(result)
    receipt = accept_blueprint_review(artifact, packet, response, attempt_context=context, specialized=specialized)
    result["receipts"].append(receipt)
    result["history"].append({"art_response": deepcopy(artifact["payload"]["art_response"]),
                              "review_response": deepcopy(response)})
    result["remaining_attempts"] = BLUEPRINT_REVIEW_MAX_ATTEMPTS - attempt
    if receipt["payload"]["state"] == "BLUEPRINT_REVIEW_PASS":
        result.update(state="BLUEPRINT_REVIEW_PASS", next_stage="DESIGN_SYSTEM")
    else:
        criteria = receipt["payload"].get("projected_criteria", response["criteria"])
        findings = {k: deepcopy(v) for k,v in criteria.items() if v["status"] != "PASS"}
        result["findings"] = findings
        result["preserve"] = {k: deepcopy(v) for k,v in criteria.items() if v["status"] == "PASS"}
        if attempt == BLUEPRINT_REVIEW_MAX_ATTEMPTS:
            result.update(state="BLUEPRINT_REVIEW_EXHAUSTED", next_stage=None,
                          stop_reason="THREE_EVALUATIONS_WITHOUT_PASS")
        else:
            result.update(state="RETURN_TO_ART_DIRECTION", next_stage="ART_DIRECTION",
                          correction_request=seal({
                              "role": "NATIVE_GPT_ART_DIRECTOR",
                              "instruction": "Corrige los hallazgos materiales y completa la evidencia faltante; conserva el brief, la identidad y las decisiones válidas. Devuelve una nueva respuesta completa al request artístico original para volver a evaluar todo el blueprint. No añadas contenido ni cambies el objetivo.",
                              "original_art_request": request,
                              "previous_art_response": deepcopy(artifact["payload"]["art_response"]),
                              "judge_findings": findings, "preserve": result["preserve"],
                              "next_attempt": attempt+1, "effect_authority": False}))
    return seal(result)


def verify_review_cycle(artifact, strategy, identity, cycle):
    history = cycle["payload"]["history"]
    require(isinstance(history, list) and 1 <= len(history) <= BLUEPRINT_REVIEW_MAX_ATTEMPTS,
            "BLUEPRINT_REVIEW_HISTORY_REQUIRED")
    require(history[-1]["art_response"] == artifact["payload"]["art_response"], "BLUEPRINT_REVIEW_FINAL_ART_DRIFT")
    specialized = cycle["payload"]["review_request"]["payload"]["schema"] == "SALY_BLUEPRINT_SPECIALIZED_REVIEW_REQUEST_V2"
    checked = review_blueprint_cycle(artifact, strategy, identity, history[:-1], history[-1]["review_response"], specialized=specialized)
    require(cycle == checked, "BLUEPRINT_REVIEW_CYCLE_DRIFT")
    require(checked["payload"]["state"] == "BLUEPRINT_REVIEW_PASS", "BLUEPRINT_REVIEW_NOT_PASS")
    return checked


def bind_reviewed_identity(artifact, strategy, identity, cycle):
    return bind_identity_snapshot(artifact, strategy, identity, reviewed_cycle=cycle)

def bind_identity(artifact, strategy, raw_manifest, manifest_sha):
    return bind_identity_snapshot(artifact, strategy, identity_context(raw_manifest, manifest_sha))


def bind_identity_snapshot(artifact, strategy, identity, *, preventive_review=None, reviewed_cycle=None):
    p = artifact["payload"]
    enriched = p["art_response"]["schema"] == "SALY_ART_BLUEPRINT_RESPONSE_V2"
    anti_ai = "anti_pattern_ai" in p.get("effective_request", {}).get("payload", {})
    advertising = "advertising_direction" in p.get("effective_request", {}).get("payload", {})
    flexible_cta = "cta_treatment_contract" in p.get("effective_request", {}).get("payload", {})
    request = request_blueprint(strategy, identity, enriched=enriched, anti_ai=anti_ai, advertising=advertising, flexible_cta=flexible_cta, concept_decision=p.get("effective_request",{}).get("payload",{}).get("concept_decision"))
    require(artifact == accept_blueprint(request, p["art_response"], strategy, identity), "BLUEPRINT_ARTIFACT_DRIFT")
    require(not anti_ai or reviewed_cycle is not None, "ANTI_AI_REVIEW_CYCLE_REQUIRED")
    checked_cycle = None if reviewed_cycle is None else verify_review_cycle(artifact, strategy, identity, reviewed_cycle)
    require(checked_cycle is None or preventive_review is None, "BLUEPRINT_REVIEW_AMBIGUOUS")
    if preventive_review is not None:
        checked_review = accept_blueprint_review(artifact, request_blueprint_review(artifact),
                                                 preventive_review["payload"]["response"])
        require(preventive_review == checked_review, "BLUEPRINT_REVIEW_RECEIPT_DRIFT")
        require(checked_review["payload"]["state"] == "BLUEPRINT_REVIEW_PASS", "BLUEPRINT_REVIEW_NOT_PASS")
    plan = p["plan"]
    layers = plan["blueprint"]["layer_specs"]
    bound = [{"layer": layer["id"], "box": deepcopy(layer["box"]),
              "colors": {k: identity["colors"][k] for k in layer["color_roles"]},
              "font_family": identity["font_family"] if layer["font_weight"] is not None else None,
              "font_weight": layer["font_weight"], "text_layout": deepcopy(layer["text_layout"]), "resource": layer["resource"]} for layer in layers]
    for layer, binding in zip(layers, bound):
        if "cta_treatment" in layer:
            binding["cta_treatment"] = deepcopy(layer["cta_treatment"])
        if layer["kind"]=="logo" and "logo_locator" in identity:
            binding["resource_locator"]=deepcopy(identity["logo_locator"])
    result = {"state": "IDENTITY_BOUND_RESOURCES_PENDING", "blueprint_sha256": artifact["sha256"],
                 "identity_source": deepcopy(identity), "plan": deepcopy(plan), "bindings": bound,
                 "backdrop_color": identity["colors"][p["art_response"]["backdrop_role"]],
                 "resource_requirements": deepcopy(p["resource_requirements"]),
                 "production_adapter": "PENDING_RESOLVED_LAYER_OPS_AND_RESOURCE_BYTES",
                 "next_stage": "PRODUCTION", "production_ready": False, "render_executed": False,
                 "effect_authority": False}
    if enriched:
        result.update(artistic_vision=deepcopy(p["artistic_vision"]), effective_request=deepcopy(p["effective_request"]),
                      admitted_sources=deepcopy(p["admitted_sources"]), source_use_status=p["source_use_status"],
                      native_resource_requests=deepcopy(p["native_resource_requests"]))
    if "composition_check" in p:
        result["composition"]={"check":deepcopy(p["composition_check"]),"plan":deepcopy(p["art_response"]["composition_plan"])}
    if preventive_review is not None:
        result["preventive_review"] = deepcopy(preventive_review)
    if checked_cycle is not None:
        result["preventive_review"] = deepcopy(checked_cycle["payload"]["receipts"][-1])
        result["preventive_review_cycle"] = deepcopy(checked_cycle)
    return seal(result)


def verify_reviewed_render_binding(bound):
    """Replay the existing accepted-art/review/binding chain before rendering.
    Content binding only: a supplied cognitive response is not native attestation.
    """
    p = bound["payload"]
    require(bound == seal(p), "ARTBOARD_BINDING_HASH")
    packet = p.get("effective_request")
    cycle = p.get("preventive_review_cycle")
    require(isinstance(packet, dict) and isinstance(cycle, dict), "ARTBOARD_CTA_REVIEW_REQUIRED")
    request_payload = packet.get("payload")
    cycle_payload = cycle.get("payload")
    require(isinstance(request_payload, dict) and isinstance(cycle_payload, dict)
            and packet == seal(request_payload) and cycle == seal(cycle_payload), "ARTBOARD_CTA_REVIEW_REQUIRED")
    history = cycle_payload.get("history")
    require(isinstance(history, list) and 1 <= len(history) <= BLUEPRINT_REVIEW_MAX_ATTEMPTS
            and all(isinstance(row, dict) and set(row) == {"art_response", "review_response"} for row in history),
            "ARTBOARD_CTA_REVIEW_HISTORY_REQUIRED")
    require(cycle_payload.get("state") == "BLUEPRINT_REVIEW_PASS", "ARTBOARD_CTA_REVIEW_REQUIRED")
    require("cta_treatment_contract" in request_payload and "strategy" in request_payload
            and "identity" in request_payload, "ARTBOARD_CTA_REQUEST_REQUIRED")
    strategy, identity = request_payload["strategy"], request_payload["identity"]
    artifact = accept_blueprint(packet, history[-1]["art_response"], strategy, identity)
    expected = bind_reviewed_identity(artifact, strategy, identity, cycle)
    require(bound == expected, "ARTBOARD_REVIEWED_BINDING_DRIFT")
    return expected

# Return actual exploratory composition to the existing art director.
# A visual author response is not an independent judgment, a native carrier
# receipt, or authority to publish. A revised blueprint loses its old review.
def request_art_refinement(bound, png, receipt):
    from saly_creative_cognition_v44 import png_dimensions
    verify_reviewed_render_binding(bound)
    p = bound["payload"]
    require(isinstance(png, bytes) and png_dimensions(png) == [1080, 1350],
            "ART_REFINEMENT_PREVIEW_DIMENSIONS")
    require(isinstance(receipt, dict)
            and receipt.get("state") == "CANDIDATE_RENDERED_TECHNICAL_ONLY"
            and receipt.get("effect_authority") is False
            and receipt.get("semantic_qa") == "NOT_RUN"
            and receipt.get("artistic_scene_complete") is True
            and receipt.get("blueprint_sha256") == p["blueprint_sha256"]
            and receipt.get("binding_sha256") == bound["sha256"]
            and receipt.get("png_sha256") == sha256(png).hexdigest()
            and receipt.get("dimensions") == [1080, 1350], "ART_REFINEMENT_PREVIEW_BINDING")
    layers = p["plan"]["blueprint"]["layer_specs"]
    audit = receipt.get("layers")
    require(isinstance(audit, list) and len(audit) == len(layers)
            and all(isinstance(a, dict) and a.get("id") == l["id"]
                    and a.get("box") == l["box"] and a.get("clipped") is False
                    and a.get("font_ready") is True and a.get("image_ready") is True
                    for a,l in zip(audit,layers)), "ART_REFINEMENT_PREVIEW_LAYER_DRIFT")
    return seal({"schema": "SALY_ART_REFINEMENT_REQUEST_V1",
                 "role": "NATIVE_GPT_ART_DIRECTOR",
                 "instruction": "Observa el PNG exacto como una pieza publicitaria completa, no como capas independientes. Compara la experiencia real con la tesis, el brief y la identidad. Identifica si escena, tipografía, profundidad, acentos, contraste y recorrido comercial funcionan conjuntamente. Si la propuesta requiere cambios, reformula la visión o la geometría y devuelve una respuesta artística completa al request original; no cambies el copy ni la identidad. Si falta la imagen o evidencia, no declares conformidad. Distingue observación de hipótesis causal. No emitas QA independiente ni autorices publicación.",
                 "preview_sha256": receipt["png_sha256"],
                 "technical_receipt_sha256": digest(receipt),
                 "binding_sha256": bound["sha256"],
                 "blueprint_sha256": p["blueprint_sha256"],
                 "original_art_request": deepcopy(p["effective_request"]),
                 "art_response": deepcopy(p["preventive_review_cycle"]["payload"]["history"][-1]["art_response"]),
                 "previous_review_cycle_sha256": p["preventive_review_cycle"]["sha256"],
                 "response_fields": ["schema", "request_sha256", "decision", "findings", "revised_art_response"],
                 "finding_fields": ["layer_ids", "observation", "impact", "action"],
                 "effect_authority": False})


def accept_art_refinement(bound, png, receipt, packet, response):
    require(packet == request_art_refinement(bound, png, receipt), "ART_REFINEMENT_PACKET_DRIFT")
    fields(response, "schema request_sha256 decision findings revised_art_response", "ART_REFINEMENT_FIELDS")
    require(response["schema"] == "SALY_ART_REFINEMENT_RESPONSE_V1"
            and response["request_sha256"] == packet["sha256"], "ART_REFINEMENT_RESPONSE_BINDING")
    decision = response["decision"]
    findings = response["findings"]
    require(decision in ("KEEP", "REFINE", "NOT_ASSESSABLE") and isinstance(findings, list)
            and bool(findings), "ART_REFINEMENT_DECISION")
    ids = {l["id"] for l in packet["payload"]["art_response"]["layers"]}
    for f in findings:
        fields(f, "layer_ids observation impact action", "ART_REFINEMENT_FINDING_FIELDS")
        require(isinstance(f["layer_ids"], list) and bool(f["layer_ids"])
                and all(isinstance(x, str) and x in ids for x in f["layer_ids"])
                and len(set(f["layer_ids"])) == len(f["layer_ids"])
                and all(note(f[k]) for k in ("observation", "impact", "action")),
                "ART_REFINEMENT_FINDING_EVIDENCE")
    result = {"state": "DIRECTOR_PREVIEW_OBSERVED_FINAL_QA_REQUIRED" if decision == "KEEP"
                        else "DIRECTOR_PREVIEW_EVIDENCE_INCOMPLETE",
              "request_sha256": packet["sha256"], "preview_sha256": packet["payload"]["preview_sha256"],
              "previous_review_cycle_sha256": packet["payload"]["previous_review_cycle_sha256"],
              "response": deepcopy(response), "review_transferred": False,
              "independent_qa": False, "production_ready": False, "effect_authority": False}
    revised = response["revised_art_response"]
    if decision == "REFINE":
        original = packet["payload"]["original_art_request"]
        q = original["payload"]
        require(isinstance(revised, dict) and revised != packet["payload"]["art_response"],
                "ART_REFINEMENT_NO_CHANGE")
        artifact = accept_blueprint(original, revised, q["strategy"], q["identity"])
        require(artifact["sha256"] != packet["payload"]["blueprint_sha256"], "ART_REFINEMENT_NO_CHANGE")
        result.update(state="ART_DIRECTION_REVISED_REVIEW_REQUIRED", revised_blueprint=artifact,
                      next_stage="PREVENTIVE_JUDGE", prior_review_budget_reconciliation_required=True)
    else:
        require(revised is None, "ART_REFINEMENT_UNEXPECTED_REVISION")
        result["next_stage"] = "FINAL_QA" if decision == "KEEP" else "ART_DIRECTION"
    return seal(result)

