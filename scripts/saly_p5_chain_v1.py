#!/usr/bin/env python3
"""SALY P5 chain library: one text request walks the existing chain, then becomes one image prompt.

Used by the governed P5 executor (scripts/saly_p5_executor_v1.py), which runs in GitHub
Actions on the profile executor's Issue/OIDC/Edge lane and keeps the run in Supabase.
This module has no CLI, database or network. The company profile and the logo come from
the pinned order file. New governed runs use a database identity snapshot; historical
V1 replays keep the original 0.4.8 file pin. Every
stage answer is validated by the existing accept_* function of that stage; nothing here
replaces or relaxes a control. A failing answer is not stored.

Stages: COPY, LANGUAGE_REVIEW, STRATEGY, ART_EXPLORATION_V3, ART_SELECTION_V3,
ART_BLUEPRINT and SPECIALIZED_REVIEW (up to 3 attempts), then IMAGE_PROMPT, which is
deterministic: it turns the approved, identity-bound plan into one prompt for GPT's
native image generator and checks it before handing it over.
"""
import hashlib
import json
import re
import runpy
import sys
from copy import deepcopy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from saly_creative_contract_v4 import require, canonical  # noqa: E402
from saly_creative_blueprint_handoff_v1 import (  # noqa: E402
    identity_context, request_art_exploration, accept_art_exploration, request_art_selection,
    accept_art_selection, request_blueprint, accept_blueprint, review_blueprint_cycle,
    bind_reviewed_identity, seal, p5_database_identity, verify_reviewed_render_binding, BLUEPRINT_REVIEW_MAX_ATTEMPTS)
from saly_visual_director_v44 import strategy_packet, accept_strategy  # noqa: E402
from saly_copywriter_v1 import accept_copy, ORDER_LIMITS, SLOT_LIMITS  # noqa: E402
from saly_language_review_v1 import language_review_packet, accept_language_review  # noqa: E402

ORDER_PATH = "sandbox_runs/saly_v04_final/saly_p5_objective_order_v2_company.json"
IDENTITY_PATH = "sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
BRIDGE_PATH = "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"
STATE = "SALY_P5_RUN_STATE_V1"
PROMPT = "SALY_P5_IMAGE_PROMPT_V1"
# The request is the only input; the copy step picks the audience from the request and the profile.
AUDIENCE_FROM_REQUEST = "La que indica el pedido; elígela entre los públicos de la ficha de empresa."
ANSWER_KEYS = ("copy_response", "language_review_response", "strategy_response",
               "exploration_response", "selection_response")
STAGE_NAMES = dict(zip(ANSWER_KEYS, ("COPY", "LANGUAGE_REVIEW", "STRATEGY",
                                     "ART_EXPLORATION_V3", "ART_SELECTION_V3")))
# Words that must never reach the image generator, from the profile's prohibited claims and
# the chain's internal vocabulary.
FORBIDDEN = (r"\bSTEPS\b", r"\bINSTANT\b", r"one-shot", r"sin intereses", r"sin tr[aá]mites",
             r"request_sha256", r"copy_keys", r"color_roles", r"blueprint", r"\bfixture\b",
             r"\bon_cta\b", r"\bsecondary\b", r"\bink\b", r"\bFILLED\b")


def _bridge():
    return runpy.run_path(str(ROOT / BRIDGE_PATH))


def _read(path):
    raw = (ROOT / path).read_bytes()
    return raw, hashlib.sha256(raw).hexdigest()


def order_from_request(text):
    """Build the existing V2 objective order from the literal request (only input)."""
    require(isinstance(text, str) and text == text.strip() and text
            and len(text) <= ORDER_LIMITS["objective"], "P5_REQUEST_TEXT")
    raw, _ = _read(ORDER_PATH)
    pinned = json.loads(raw)
    order = {k: deepcopy(pinned[k]) for k in ("schema_version", "scope", "logo_asset",
                                             "effect_authority", "company_profile")}
    order["commercial_order"] = {"objective": text, "audience": AUDIENCE_FROM_REQUEST}
    return order


def chain_packet(state):
    """Same packet the harness builds from an order file (bridge.copy_chain_request)."""
    sources = state["sources"]
    require(_read(ORDER_PATH)[1] == sources["order_sha256"], "P5_ORDER_SOURCE_CHANGED")
    order = order_from_request(state["request"])
    if "identity_snapshot" in sources:
        snapshot = sources["identity_snapshot"]
        require(snapshot.get("manifest_sha256") == sources["identity_sha256"]
                and hashlib.sha256(canonical(snapshot)).hexdigest() == sources.get("identity_snapshot_sha256"),
                "P5_IDENTITY_SNAPSHOT_CHANGED")
        identity = p5_database_identity(snapshot, logo_asset=order["logo_asset"])
    else:
        # Historical and offline V1 states keep their immutable 0.4.8 file pin.
        raw, sha = _read(IDENTITY_PATH)
        require(sha == sources["identity_sha256"], "P5_IDENTITY_SOURCE_CHANGED")
        identity = identity_context(raw, sha, logo_asset=order["logo_asset"])
    return _bridge()["copy_chain_request"](order, identity)


def replay(state):
    """Re-validate every stored answer in order; return the next pending stage."""
    require(state.get("schema") == STATE, "P5_STATE_SCHEMA")
    packet = chain_packet(state)
    p = packet["payload"]
    identity = p["identity"]
    a = state["answers"]
    cr = p["copy_request"]
    if "copy_response" not in a:
        return {"stage": "COPY", "request": cr}
    written = accept_copy(cr, a["copy_response"])
    lr = language_review_packet(cr, written)
    if "language_review_response" not in a:
        return {"stage": "LANGUAGE_REVIEW", "request": lr}
    reviewed = accept_language_review(lr, a["language_review_response"])
    require(a["language_review_response"]["verdict"] != "RETURN_TO_COPY", "P5_RETURNED_TO_COPY")
    sr = strategy_packet(reviewed["brief"], [1080, 1350], identity.get("company"), identity.get("art_direction"))
    if "strategy_response" not in a:
        return {"stage": "STRATEGY", "request": sr}
    strategy = accept_strategy(sr, a["strategy_response"])
    er = request_art_exploration(strategy, identity, skills=True)
    if "exploration_response" not in a:
        return {"stage": "ART_EXPLORATION_V3", "request": er}
    exploration = accept_art_exploration(er, a["exploration_response"])
    sel = request_art_selection(strategy, identity, exploration)
    if "selection_response" not in a:
        return {"stage": "ART_SELECTION_V3", "request": sel}
    decision = accept_art_selection(sel, a["selection_response"])
    require(decision["payload"].get("decision_version") == "V3", "SALY_CHAIN_SKILLS_ROUTE_REQUIRED")
    blueprint = request_blueprint(strategy, identity, enriched=True, anti_ai=True, advertising=True,
                                  flexible_cta=True, concept_decision=decision)
    # The harness path must give the very same blueprint request.
    require(blueprint == _bridge()["chain_blueprint"](packet, {k: a[k] for k in ANSWER_KEYS}),
            "P5_HARNESS_PATH_DRIFT")
    history, cycle = [], None
    for i, row in enumerate(state["attempts"]):
        art = accept_blueprint(blueprint, row["art_response"], strategy, identity)
        if "review_response" not in row:
            pending = review_blueprint_cycle(art, strategy, identity, history, specialized=True)
            return {"stage": "SPECIALIZED_REVIEW", "attempt": i + 1,
                    "request": pending["payload"]["review_request"]}
        cycle = review_blueprint_cycle(art, strategy, identity, history, row["review_response"],
                                       specialized=True)
        state_name = cycle["payload"]["state"]
        if state_name == "BLUEPRINT_REVIEW_PASS":
            require(i == len(state["attempts"]) - 1, "P5_ANSWER_AFTER_PASS")
            bound = bind_reviewed_identity(art, strategy, identity, cycle)
            return {"stage": "IMAGE_PROMPT", "result": image_prompt(bound)}
        require(state_name == "RETURN_TO_ART_DIRECTION", "P5_REVIEW_EXHAUSTED")
        history = cycle["payload"]["history"]
    if not state["attempts"]:
        return {"stage": "ART_BLUEPRINT", "attempt": 1, "request": blueprint}
    return {"stage": "ART_BLUEPRINT", "attempt": len(state["attempts"]) + 1,
            "request": cycle["payload"]["correction_request"]}


def _hex(value):
    return value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)


def _where(box):
    x, y, w, h = box
    return f"desde x {x}, y {y}, de {w} × {h} px"


# Plain names for the generator: internal layer ids and roles never reach the prompt.
SLOT_NAMES = {"label": "Categoría", "kicker": "Antetítulo", "headline": "Primera parte del titular",
              "emphasis": "Cierre del titular", "body": "Explicación", "badge": "Rasgo destacado",
              "cta": "Botón de acción", "helper": "Condición"}
ALIGN = {"left": "alineado a la izquierda", "right": "alineado a la derecha", "center": "centrado"}
CTA_MODES = {"FILLED": "botón de color sólido", "OUTLINE": "botón con contorno y sin relleno",
             "STRIP": "franja de color", "EDITORIAL": "texto de acción sin caja",
             "ACCENT_FILLED": "botón de color sólido"}


def _name(spec):
    if spec["kind"] == "generated":
        return "Fotografía"
    if spec["kind"] == "logo":
        return "Logo"
    return SLOT_NAMES[spec["copy_keys"][0]]


def cta_prompt_look(treatment, colors):
    mode = treatment.get("mode")
    if mode == "ACCENT_FILLED":
        require(set(colors) == {"lime", "ink"} and colors["lime"] == "#B8F227"
                and colors["ink"] == "#0F1E2E", "P5_CTA_ACCENT_ROLES")
        background, foreground = colors["lime"], colors["ink"]
    else:
        require("cta" in colors and colors["cta"] == "#008200", "P5_CTA_COLOR")
        background, foreground = colors["cta"], colors.get("on_cta")
    return (CTA_MODES.get(mode, "botón") + f" {_hex(background)}"
            + (f" con texto {_hex(foreground)}" if foreground is not None else "")
            + (f" y esquinas redondeadas de {treatment['radius_px']} px" if treatment.get("radius_px") else ""))


def image_prompt(bound):
    """Approved, identity-bound plan -> one prompt for GPT's native image generator."""
    p = bound["payload"]
    require(bound == seal(p) and p["state"] == "IDENTITY_BOUND_RESOURCES_PENDING"
            and p["preventive_review_cycle"]["payload"]["state"] == "BLUEPRINT_REVIEW_PASS",
            "P5_PROMPT_NEEDS_APPROVED_PLAN")
    identity = p["identity_source"]
    new_direction = identity.get("art_direction", {}).get("p05_restrictions")
    if new_direction is not None:
        verify_reviewed_render_binding(bound)
    plan = p["plan"]
    bp = plan["blueprint"]
    specs = {s["id"]: s for s in bp["layer_specs"]}
    copy = {c["name"]: c["copy"] for c in plan["components"]}
    bindings = {b["layer"]: b for b in p["bindings"]}
    order = bp.get("stack_order") or [s["id"] for s in bp["layer_specs"]]
    reading = bp.get("reading_order") or order
    direction = {k: v["instruction"] for k, v in plan["direction"].items()}
    lines = [
        "Crea una pieza publicitaria estática para redes sociales de la marca SALY.",
        "Formato vertical 4:5, exactamente 1080 × 1350 px. Fondo " + _hex(p["backdrop_color"]) + ".",
        "Estilo: " + direction["style"],
        "Composición: " + direction["background"],
        "Tipografía: " + direction["typography"] + " Usa la familia " + str(p["identity_source"]["font_family"]) + ".",
        "Jerarquía: " + direction["hierarchy"],
        "Foco visual: " + direction["visual_impact"],
        "Elementos, del fondo hacia adelante, con medidas desde la esquina superior izquierda:",
    ]
    if new_direction is not None:
        lines.insert(2, "Criterios de identidad: " + new_direction["instruction"])
    texts = []
    for lid in order:
        s, b = specs[lid], bindings[lid]
        head = f"- {_name(s)} ({_where(s['box'])}): "
        if s["kind"] == "generated":
            lines.append(head + s["resource"] + " " + s["instruction"])
        elif s["kind"] == "logo":
            lines.append(head + "usa la imagen del logo oficial de SALY adjunta tal cual, sin redibujarlo, "
                         "deformarlo ni cambiarle colores. " + s["instruction"])
        else:
            literal = " ".join(copy[lid])
            texts.append(literal)
            tl = s["text_layout"] or {}
            fmt = (f"peso {s['font_weight']}, {tl.get('size_px')} px, {ALIGN.get(tl.get('align'), 'alineado a la izquierda')}"
                   + (", en una sola línea" if tl.get("wrap") is False else ", puede ocupar varias líneas"))
            if "cta_treatment" in s or s["kind"] == "cta":
                t = s.get("cta_treatment", {"mode": "FILLED", "radius_px": None})
                c = b["colors"]
                look = cta_prompt_look(t, c)
            else:
                look = "color " + ", ".join(_hex(v) for v in b["colors"].values())
            lines.append(head + f"texto exacto «{literal}». {look[0].upper() + look[1:]}; {fmt}. " + s["instruction"])
    lines += [
        "Orden de lectura: " + ", ".join(_name(specs[i]).lower() for i in reading) + ".",
        "Escribe cada texto exactamente como está entre comillas, con sus tildes y signos, una sola vez.",
        "No agregues ningún otro texto, cifra, monto, porcentaje, fecha, sello, marca, ícono, "
        "pantalla de celular ni interfaz. No redibujes el logo. No pongas texto encima de la fotografía.",
    ]
    prompt = "\n".join(lines)
    leaked = [i for i in specs if i != "logo" and re.search(r"\b" + re.escape(i) + r"\b", prompt)]
    checks = {
        "texts_literal": all(f"«{t}»" in prompt for t in texts),
        "texts_count": len(texts) == len(SLOT_LIMITS),
        "dimensions": "1080 × 1350 px" in prompt,
        "logo_not_redrawn": "sin redibujarlo" in prompt,
        "forbidden_terms": [f for f in FORBIDDEN if re.search(f, prompt, re.I)],
        "internal_names": leaked,
        "chars": len(prompt),
    }
    require(checks["texts_literal"] and checks["texts_count"] and checks["dimensions"]
            and checks["logo_not_redrawn"] and not checks["forbidden_terms"]
            and not checks["internal_names"], "P5_PROMPT_CHECK")
    logo = next(i for i, s in specs.items() if s["kind"] == "logo")
    return seal({"schema": PROMPT, "target": "GPT_NATIVE_IMAGE_GENERATOR", "prompt": prompt,
                 "texts": texts, "logo_attachment": bindings[logo].get("resource_locator"), "checks": checks,
                 "bound_sha256": bound["sha256"], "render_executed": False, "effect_authority": False,
                 **({"identity_binding": {k: identity[k] for k in (
                     "standard_version_id", "context_id", "manifest_sha256", "manifest_revision", "snapshot_sha256")}}
                    if new_direction is not None else {})})


def start(text, identity_snapshot=None):
    sources = {"order_sha256": _read(ORDER_PATH)[1]}
    if identity_snapshot is None:
        sources["identity_sha256"] = _read(IDENTITY_PATH)[1]
    else:
        sources.update(identity_sha256=identity_snapshot["manifest_sha256"],
                       identity_snapshot=deepcopy(identity_snapshot),
                       identity_snapshot_sha256=hashlib.sha256(canonical(identity_snapshot)).hexdigest())
    state = {"schema": STATE, "request": text, "sources": sources, "answers": {}, "attempts": []}
    chain_packet(state)
    return state


def answer(state, response):
    """Store one answer in the pending stage, only if the stage's own control accepts it."""
    pending = replay(state)
    trial = deepcopy(state)
    stage = pending["stage"]
    require(stage != "IMAGE_PROMPT", "P5_RUN_FINISHED")
    if stage == "ART_BLUEPRINT":
        trial["attempts"].append({"art_response": response})
        require(len(trial["attempts"]) <= BLUEPRINT_REVIEW_MAX_ATTEMPTS, "P5_ATTEMPT_LIMIT")
    elif stage == "SPECIALIZED_REVIEW":
        trial["attempts"][-1]["review_response"] = response
    else:
        trial["answers"][{v: k for k, v in STAGE_NAMES.items()}[stage]] = response
    nxt = replay(trial)  # raises on the stage's own control
    state.clear()
    state.update(trial)
    return nxt


