#!/usr/bin/env python3
"""SALY P5 chain library: one text request walks the existing chain, then becomes one image prompt.

Used by the native chat-session executor and the separate optional governed
checkpoint adapter (scripts/saly_p5_executor_v1.py). No Issue/OIDC/Edge lane
is required by the chat-only session. This module has no CLI, database or network. The company profile and the logo come from
the pinned order file and the identity from the pinned design tokens (read only). Every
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
from saly_json_copy_v1 import deepcopy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from saly_creative_contract_v4 import require, canonical  # noqa: E402
from saly_creative_blueprint_handoff_v1 import (  # noqa: E402
    identity_context, request_art_exploration, accept_art_exploration, request_art_selection,
    accept_art_selection, request_blueprint, accept_blueprint, review_blueprint_cycle,
    bind_reviewed_identity, seal, BLUEPRINT_REVIEW_MAX_ATTEMPTS)
from saly_visual_director_v44 import strategy_packet, accept_strategy  # noqa: E402
from saly_copywriter_v1 import accept_copy, ORDER_LIMITS, SLOT_LIMITS  # noqa: E402
from saly_language_review_v1 import language_review_packet, accept_language_review  # noqa: E402

ORDER_PATH = "sandbox_runs/saly_v04_final/saly_p5_objective_order_v2_company.json"
IDENTITY_PATH = "sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json"
AD_IDENTITY_PATH = "sandbox_runs/saly_v04_final/saly_design_tokens_v049.w3c.json"
BRIDGE_PATH = "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/saly_native_review_bridge_v1.py"
STATE = "SALY_P5_RUN_STATE_V1"
RECOVERY_STATE = "SALY_P5_RUN_STATE_V2_CANDIDATE"
FLEX_COPY_STATE = "SALY_P5_RUN_STATE_V3_FLEX_COPY_CANDIDATE"
COMPOSITION_STATE = "SALY_P5_RUN_STATE_V4_COMPOSITION_CANDIDATE"
# V5 = V4 composition reading the official sources exported from Supabase (profile, identity,
# logo and, for a B2B piece, the client company) instead of the pinned order and token values.
OFFICIAL_STATE = "SALY_P5_RUN_STATE_V5_OFFICIAL_SOURCES_CANDIDATE"
COMPOSITION_STATES = (COMPOSITION_STATE, OFFICIAL_STATE)
ORDER_SCHEMA = "SALY_OBJECTIVE_CHAIN_ORDER_V2"
ORDER_SCOPE = "PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
COPY_REVIEW_MAX_ATTEMPTS = 3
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


def official_order(text, client_code=None, piece_kind=None, moment=None):
    """V5: the same order, with the profile, logo and client read from the official snapshot."""
    from saly_p5_official_sources_v1 import load, logo_locator_record, client, commercial_context
    require(isinstance(text, str) and text == text.strip() and text
            and len(text) <= ORDER_LIMITS["objective"], "P5_REQUEST_TEXT")
    require(client_code is None or (isinstance(client_code, str) and client_code), "P5_CLIENT_CODE")
    snapshot, sha = load()
    order = {"schema_version": ORDER_SCHEMA, "scope": ORDER_SCOPE,
             "logo_asset": logo_locator_record(snapshot), "effect_authority": False,
             "company_profile": deepcopy(snapshot["sources"]["company_profile"]["value"]),
             "official_sources_sha256": sha,
             "commercial_order": {"objective": text, "audience": AUDIENCE_FROM_REQUEST}}
    if client_code is not None:
        order["client_company"] = client(snapshot, client_code)
    commercial = commercial_context(snapshot, piece_kind, moment)
    if commercial is not None and commercial["moment"] is not None:
        # The audience of this route is the worker: moments that sell to companies stay out, and
        # moments inside a client company need that client.
        require(moment != "ADQUISICION_B2B", "P5_MOMENT_AUDIENCE_NOT_SUPPORTED")
        require(commercial["moment"]["level"] == "MERCADO" or client_code is not None, "P5_MOMENT_NEEDS_CLIENT")
    if commercial is not None:
        order["commercial_context"] = commercial
    return order, snapshot, sha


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


def _with_situation_bank(state, identity):
    """Opt-in candidate: the owner-validated situation bank travels with the identity."""
    if state.get("situation_bank_sha256") is None:
        return identity
    from saly_creative_situations_v1 import BANK_PATH, load_bank
    require(state["schema"] in COMPOSITION_STATES and _read(BANK_PATH)[1] == state["situation_bank_sha256"],
            "P5_SITUATION_BANK_CHANGED")
    return {**identity, "situation_bank": load_bank()}


def chain_packet(state, *, contextual_readback=None):
    """Same packet the harness builds from an order file (bridge.copy_chain_request)."""
    if state["schema"] == OFFICIAL_STATE:
        from saly_p5_official_sources_v1 import official_identity
        from saly_creative_blueprint_handoff_v1 import composition_policy
        order, snapshot, official_sha = official_order(state["request"], state.get("client_code"),
                                                      state.get("piece_kind"), state.get("moment"))
        require(official_sha == state["sources"]["official_sources_sha256"], "P5_OFFICIAL_SOURCES_CHANGED")
        raw, sha = _read(AD_IDENTITY_PATH)
        require(sha == state["sources"]["identity_sha256"], "P5_IDENTITY_SOURCE_CHANGED")
        identity = identity_context(raw, sha, logo_asset=order["logo_asset"], advertising_palette=True)
        pins = state["sources"].get("contextual_identity")
        if pins is not None or contextual_readback is not None:
            require(contextual_readback is not None and pins == _contextual_pins(contextual_readback),
                    "P5_CONTEXTUAL_RECEIPT_REQUIRED")
            consumed = official_identity(identity, snapshot, official_sha, contextual_readback=contextual_readback)
            # The candidate resolver read is real but not generation authority.
            # Never turn this readback into an executable copy/render packet.
            return _terminal("P5_CONTEXTUAL_GENERATION_NOT_AUTHORIZED", consumed)
        identity = official_identity(identity, snapshot, official_sha)
        identity = _with_situation_bank(state, identity)
        policy = composition_policy(state["prior_families"])
        return _bridge()["copy_chain_request"](order, identity, flexible_copy=True,
                                               prior_families=policy["prior_families"])
    require(contextual_readback is None and "contextual_identity" not in state["sources"], "P5_CONTEXTUAL_REQUIRES_OFFICIAL")
    raw, sha = _read(IDENTITY_PATH)
    if state["schema"] == COMPOSITION_STATE and sha != state["sources"]["identity_sha256"]:
        raw, sha = _read(AD_IDENTITY_PATH)
    require(sha == state["sources"]["identity_sha256"], "P5_IDENTITY_SOURCE_CHANGED")
    require(_read(ORDER_PATH)[1] == state["sources"]["order_sha256"], "P5_ORDER_SOURCE_CHANGED")
    order = order_from_request(state["request"])
    identity = identity_context(raw, sha, logo_asset=order["logo_asset"], advertising_palette=state["schema"] == COMPOSITION_STATE)
    identity = _with_situation_bank(state, identity)
    builder = _bridge()["copy_chain_request"]
    if state["schema"] == COMPOSITION_STATE:
        from saly_creative_blueprint_handoff_v1 import composition_policy
        policy=composition_policy(state["prior_families"])
        return builder(order, identity, flexible_copy=True, prior_families=policy["prior_families"])
    return builder(order, identity, flexible_copy=True) if state["schema"] == FLEX_COPY_STATE else builder(order, identity)


def _fold_text(text):
    import unicodedata
    return "".join(c for c in unicodedata.normalize("NFKD", text.lower()) if not unicodedata.combining(c))


def check_official_copy(company, copy_response):
    """Official route: facts cited from the company must exist there, and a client piece names the client."""
    from saly_copywriter_v1 import FIGURE
    require(isinstance(company, dict), "P5_OFFICIAL_COMPANY_MISSING")
    def texts(fields, skip=()):
        return [f["statement"] for code, rows in (fields or {}).items() if code not in skip
                for f in rows if isinstance(f, dict) and isinstance(f.get("statement"), str)]
    profile_fields = (company.get("profile") or {}).get("fields")
    client_fields = (company.get("client") or {}).get("fields")
    support = re.sub(r"\s+", "", " ".join(texts(profile_fields, ("AFIRMACIONES_PROHIBIDAS",)) + texts(client_fields)
                                        + [(company.get("commercial") or {}).get("commission_display") or ""]))
    for claim in copy_response["claims"]:
        if claim["source"] != "company":
            continue
        # Figures (amounts, percentages) in a company claim must appear in what the company data
        # affirms; the profile's prohibited claims never count as support.
        for figure in re.findall(FIGURE, claim["claim"]):
            fig = re.sub(r"\s+", "", figure)
            require(fig and fig in support, "P5_COMPANY_CLAIM_FIGURE_NOT_IN_SOURCE:" + fig)
    client = company.get("client")
    if client:
        names = [f["statement"] for f in client["fields"].get("NOMBRE_COMERCIAL", []) if f.get("statement")]
        written = _fold_text(" ".join(copy_response["copy"].values()))
        require(names and any(_fold_text(n) in written for n in names), "P5_CLIENT_NOT_USED_IN_COPY")


def check_commission_shown(company, texts):
    """A pricing piece shows the commission of the table, exactly once decided: minimum, "desde" and IGV."""
    shown = ((company or {}).get("commercial") or {}).get("commission_display")
    if shown:
        written = re.sub(r"\s+", " ", " ".join(texts.values())).lower()
        amount = shown.lower().removesuffix(" incluido igv")
        require(re.search(re.escape(amount) + r"(?!\d)", written) and "igv" in written, "P5_COMMISSION_NOT_SHOWN")


def check_cta_blocked_roles(identity, art_response):
    """Approved campaign rules: coral and lime never color the CTA."""
    blocked = set(identity.get("constraints", {}).get("cta_blocked_roles") or ())
    if not blocked:
        return
    for layer in art_response["layers"]:
        if layer.get("kind") == "cta":
            require(not blocked.intersection(layer.get("color_roles") or ()), "P5_CTA_BLOCKED_COLOR_ROLE")


def _copy_correction_packet(cr, history):
    if not history:
        return None
    last = history[-1]
    return seal({"schema": "SALY_P5_COPY_CORRECTION_REQUEST_V1",
                 "role": "NATIVE_GPT_COPYWRITER",
                 "instruction": "Corrige los hallazgos del juez. Conserva el encargo y la ficha. "
                                "Devuelve el copy completo bajo el contrato original, dentro de la respuesta de corrección.",
                 "original_copy_request": cr, "previous_copy": last["copy_response"],
                 "review_response": last["language_review_response"],
                 "history_sha256": hashlib.sha256(canonical(history)).hexdigest(),
                 "attempt": len(history) + 1, "max_attempts": COPY_REVIEW_MAX_ATTEMPTS,
                 "response_fields": ["schema", "request_sha256", "copy_response"],
                 "effect_authority": False})


def _judge_copy_packet(cr, returns):
    """Copy correction asked by the plan judge (situations route), with its cited finding."""
    if not returns:
        return None
    last = returns[-1]
    return seal({"schema": "SALY_P5_JUDGE_COPY_CORRECTION_REQUEST_V1",
                 "role": "NATIVE_GPT_COPYWRITER",
                 "instruction": "El juez del plano devolvió el texto. Corrige el hallazgo citado conservando la situación, "
                                "el encargo y la ficha. Devuelve el copy completo bajo el contrato original.",
                 "original_copy_request": cr,
                 "previous_copy": last["snapshot"]["answers"]["copy_response"],
                 "judge_finding": last["finding"],
                 "history_sha256": hashlib.sha256(canonical(returns)).hexdigest(),
                 "attempt": len(returns), "max_attempts": _sit()["JUDGE_COPY_RETURN_MAX"],
                 "response_fields": ["schema", "request_sha256", "copy_response"],
                 "effect_authority": False})


def _layout():
    import saly_p5_layout_v1 as m
    return vars(m)


def _idea():
    import saly_p5_idea_v1 as m
    return m


def _cold():
    import saly_p5_cold_read_v1 as m
    return m


def _sit():
    import saly_creative_situations_v1 as m
    return vars(m)


def _check_copy_correction(cr, history, wrapper, response, judge=None):
    if not history:
        if judge is not None:
            require(isinstance(wrapper, dict) and set(wrapper) == {"schema", "request_sha256", "copy_response"}
                    and wrapper["schema"] == "SALY_P5_COPY_CORRECTION_RESPONSE_V1"
                    and wrapper["request_sha256"] == judge["sha256"]
                    and wrapper["copy_response"] == response, "P5_JUDGE_COPY_CORRECTION_BINDING")
            require(response["copy"] != judge["payload"]["previous_copy"]["copy"], "P5_JUDGE_COPY_CORRECTION_NO_PROGRESS")
            return accept_copy(cr, response)
        require(wrapper is None, "P5_COPY_UNEXPECTED_CORRECTION")
        return accept_copy(cr, response)
    correction = _copy_correction_packet(cr, history)
    require(isinstance(wrapper, dict) and set(wrapper) == {"schema", "request_sha256", "copy_response"}
            and wrapper["schema"] == "SALY_P5_COPY_CORRECTION_RESPONSE_V1"
            and wrapper["request_sha256"] == correction["sha256"]
            and wrapper["copy_response"] == response, "P5_COPY_CORRECTION_BINDING")
    require(response["copy"] != history[-1]["copy_response"]["copy"], "P5_COPY_CORRECTION_NO_PROGRESS")
    return accept_copy(cr, response)


def _copy_history(state, cr, judge=None):
    history = state.get("copy_history")
    require(isinstance(history, list) and len(history) <= COPY_REVIEW_MAX_ATTEMPTS,
            "P5_COPY_HISTORY_LIMIT")
    prior = []
    for row in history:
        require(isinstance(row, dict) and set(row) == {"copy_response", "language_review_response", "correction"},
                "P5_COPY_HISTORY_FIELDS")
        written = _check_copy_correction(cr, prior, row["correction"], row["copy_response"], judge if not prior else None)
        lr = language_review_packet(cr, written)
        review = accept_language_review(lr, row["language_review_response"], allow_return=True)
        require(review["state"] == "LANGUAGE_REVIEW_RETURNED_TO_COPY", "P5_COPY_HISTORY_NOT_RETURN")
        prior.append(row)
    return history


def _terminal(reason, evidence):
    return {"stage": "BLOCKED", "result": seal({"schema": "SALY_P5_RECOVERY_TERMINAL_V1",
            "state": "BLOCKED", "reason": reason, "evidence": deepcopy(evidence),
            "render_executed": False, "effect_authority": False})}


def replay(state, *, contextual_readback=None):
    """Re-validate every stored answer in order; return the next pending stage."""
    require(state.get("schema") in (STATE, RECOVERY_STATE, FLEX_COPY_STATE, *COMPOSITION_STATES), "P5_STATE_SCHEMA")
    recovery = state["schema"] in (RECOVERY_STATE, FLEX_COPY_STATE, *COMPOSITION_STATES)
    packet = chain_packet(state, contextual_readback=contextual_readback)
    if packet.get("stage") == "BLOCKED":
        return packet
    p = packet["payload"]
    identity = p["identity"]
    a = state["answers"]
    cr = p["copy_request"]
    sit_bank = identity.get("situation_bank")
    sit_extra = {}
    chosen = None
    if sit_bank is not None:
        # Situation first: nothing is written until the situation is chosen and accepted.
        from saly_creative_situations_v1 import situation_packet, accept_situation, situation_context
        sp = situation_packet(cr, sit_bank, seal)
        if state.get("situation_response") is None:
            require(not a and not state["attempts"] and not state.get("copy_history"), "P5_SITUATION_FIRST")
            return {"stage": "SITUATION", "request": sp}
        accept_situation(sp, state["situation_response"], sit_bank, seal)
        from saly_creative_situations_v1 import campaign_brief
        chosen = campaign_brief(state["situation_response"], sit_bank, state.get("moment"),
                                bool(state.get("client_code")))
        if chosen["question"] is not None:
            require(not a and not state["attempts"], "P5_SITUATION_FIRST")
            return {"stage": "NEEDS_ANSWER", "question": chosen["question"]}
        idea = None
        if state.get("idea_first"):
            # The idea before the words: nothing is written until one is chosen among real alternatives.
            ir = _idea().idea_packet(chosen, next(s for s in sit_bank["situations"] if s["id"] == chosen["situation_id"]),
                                        identity.get("company"), cr["payload"]["order"], state["prior_layouts"], seal)
            if state.get("idea_response") is None:
                require(not a and not state["attempts"] and not state.get("copy_history"), "P5_IDEA_FIRST")
                return {"stage": "IDEA", "request": ir}
            idea = _idea().accept_idea(ir, state["idea_response"], chosen, sit_bank)

        def idea_extra(stage):
            return {"idea_context": _idea().idea_context(idea, stage, seal)} if idea else {}

        def sit_extra(stage):
            if stage in ("ART_BLUEPRINT", "SPECIALIZED_REVIEW"):
                return {"output_compaction": _sit()["compact_context"](
                    stage, seal, identity.get("constraints", {}).get("cta_blocked_roles") or ())}
            return {"situation_context": situation_context(chosen, sit_bank, stage, seal, state["request"], identity.get("company")),
                    **idea_extra(stage)}
        returns = state.get("judge_copy_returns") or []
        require(len(returns) <= _sit()["JUDGE_COPY_RETURN_MAX"], "P5_JUDGE_COPY_RETURN_LIMIT")
        for i, entry in enumerate(returns):
            # Each earlier return is replayed: that round's review must really have sent the work back,
            # and its return_to must cite a real ADJUST facet on a text layer.
            sub = deepcopy(state)
            sub.update(answers=deepcopy(entry["snapshot"]["answers"]), attempts=deepcopy(entry["snapshot"]["attempts"]),
                       copy_history=deepcopy(entry["snapshot"]["copy_history"]),
                       copy_correction=deepcopy(entry["snapshot"]["copy_correction"]), judge_copy_returns=returns[:i])
            r = replay(sub)
            require(r["stage"] == "ART_BLUEPRINT" or (r["stage"] == "BLOCKED"
                    and r["result"]["payload"]["reason"] == "BLUEPRINT_REVIEW_EXHAUSTED"), "P5_JUDGE_COPY_RETURN_NOT_RETURNED")
            last = entry["snapshot"]["attempts"][-1]
            facet = _sit()["check_judge_copy_return"](entry["return_to"], last["review_response"], last["art_response"])
            require(entry["finding"] == facet, "P5_JUDGE_COPY_RETURN_FINDING")
        judge = _judge_copy_packet(cr, returns)
    else:
        judge = idea = None

        def sit_extra(stage):
            return {}
    if recovery:
        copy_history = _copy_history(state, cr, judge)
        if len(copy_history) == COPY_REVIEW_MAX_ATTEMPTS:
            require(not a and not state["attempts"] and state.get("copy_correction") is None,
                    "P5_COPY_AFTER_EXHAUSTED")
            return _terminal("COPY_REVIEW_EXHAUSTED", copy_history)
        if "copy_response" not in a:
            require(not a and not state["attempts"] and state.get("copy_correction") is None,
                    "P5_COPY_DOWNSTREAM_WITHOUT_COPY")
            return {"stage": "COPY", "request": _copy_correction_packet(cr, copy_history) or judge or cr, **sit_extra("COPY")}
        written = _check_copy_correction(cr, copy_history, state.get("copy_correction"), a["copy_response"],
                                         judge if not copy_history else None)
    else:
        if "copy_response" not in a:
            return {"stage": "COPY", "request": cr, **sit_extra("COPY")}
        written = accept_copy(cr, a["copy_response"])
    if chosen is not None:
        from saly_creative_situations_v1 import accept_headline_from_situation
        accept_headline_from_situation(a["copy_response"]["copy"]["headline"], chosen, sit_bank)
        if idea and not state.get("copy_history") and not state.get("judge_copy_returns"):
            _idea().check_copy_uses_headline(a["copy_response"]["copy"], idea)
        _sit()["check_text_load"](a["copy_response"]["copy"], state["request"])
        _sit()["check_action_is_possible"](a["copy_response"]["copy"], identity.get("company"), state["request"])
    if state["schema"] == OFFICIAL_STATE:
        check_official_copy(identity.get("company"), a["copy_response"])
        check_commission_shown(identity.get("company"), a["copy_response"]["copy"])
    lr = language_review_packet(cr, written)
    if "language_review_response" not in a:
        return {"stage": "LANGUAGE_REVIEW", "request": lr, **sit_extra("LANGUAGE_REVIEW")}
    reviewed = accept_language_review(lr, a["language_review_response"])
    require(a["language_review_response"]["verdict"] != "RETURN_TO_COPY", "P5_RETURNED_TO_COPY")
    check_commission_shown(identity.get("company"), a["language_review_response"]["copy"])
    if chosen is not None:
        _sit()["check_text_load"](a["language_review_response"]["copy"], state["request"])
        _sit()["check_action_is_possible"](a["language_review_response"]["copy"], identity.get("company"), state["request"])
    sr = strategy_packet(reviewed["brief"], [1080, 1350], identity.get("company"), identity.get("art_direction"),
                         identity.get("situation_bank"))
    if "strategy_response" not in a:
        return {"stage": "STRATEGY", "request": sr, **sit_extra("STRATEGY")}
    strategy = accept_strategy(sr, a["strategy_response"])
    if chosen is not None:
        require(a["strategy_response"]["situation_id"] == chosen["situation_id"], "P5_STRATEGY_SITUATION_CHANGED")
    if idea:
        _idea().check_strategy(a["strategy_response"], idea)
    er = request_art_exploration(strategy, identity, skills=True, prior_families=p.get("prior_families"),
                                 situations=identity.get("situation_bank"))
    if "exploration_response" not in a:
        return {"stage": "ART_EXPLORATION_V3", "request": er, **(idea_extra("ART_EXPLORATION_V3") if idea else {})}
    exploration = accept_art_exploration(er, a["exploration_response"])
    if idea:
        _idea().check_territories(a["exploration_response"])
    sel = request_art_selection(strategy, identity, exploration)
    if "selection_response" not in a:
        return {"stage": "ART_SELECTION_V3", "request": sel, **(idea_extra("ART_SELECTION_V3") if idea else {})}
    decision = accept_art_selection(sel, a["selection_response"])
    require(decision["payload"].get("decision_version") == "V3", "SALY_CHAIN_SKILLS_ROUTE_REQUIRED")
    blueprint = request_blueprint(strategy, identity, enriched=True, anti_ai=True, advertising=True,
                                  flexible_cta=True, concept_decision=decision)
    # The harness path must give the very same blueprint request.
    require(blueprint == _bridge()["chain_blueprint"](packet, {k: a[k] for k in ANSWER_KEYS}),
            "P5_HARNESS_PATH_DRIFT")
    layout = None
    if "prior_layouts" in state:
        from saly_p5_layout_v1 import study_packet, accept_study
        territory = next(t for t in a["exploration_response"]["territories"] if t["name"] == a["selection_response"]["selected"])
        study = study_packet(territory, a["language_review_response"]["copy"], state["prior_layouts"], seal)
        if "layout_response" not in a:
            require(not state["attempts"], "P5_LAYOUT_STUDY_FIRST")
            return {"stage": "LAYOUT_STUDY", "request": study}
        layout = accept_study(study, a["layout_response"], seal)
        blueprint = request_blueprint(strategy, identity, enriched=True, anti_ai=True, advertising=True,
                                      flexible_cta=True, concept_decision=decision, layout_decision=layout)
    history, cycle = [], None
    for i, row in enumerate(state["attempts"]):
        art = accept_blueprint(blueprint, row["art_response"], strategy, identity)
        check_cta_blocked_roles(identity, row["art_response"])
        if chosen is not None:
            _sit()["check_cta_and_legal"](row["art_response"])
            picked = a["selection_response"]["selected"]
            _sit()["check_ad_layout"](row["art_response"], next(
                t for t in a["exploration_response"]["territories"] if t["name"] == picked))
            _sit()["check_proportion"](row["art_response"], a["language_review_response"]["copy"])
            _sit()["check_text_edge"](row["art_response"])
            _sit()["check_decisions_are_about_this_plan"](row["art_response"], a["language_review_response"]["copy"])
        cold = None
        if state.get("cold_read"):
            cp = _cold().cold_read_packet(row["art_response"], a["language_review_response"]["copy"],
                                          _layout()["check_choice"](layout, row["art_response"])["boxes"]["focus"], seal)
            if "cold_read_response" not in row:
                require("review_response" not in row, "P5_COLD_READ_FIRST")
                return {"stage": "COLD_READ", "attempt": i + 1, "request": cp}
            cold = _cold().accept_cold_read(cp, row["cold_read_response"])
        if "review_response" not in row:
            pending = review_blueprint_cycle(art, strategy, identity, history, specialized=True)
            return {"stage": "SPECIALIZED_REVIEW", "attempt": i + 1,
                    "request": pending["payload"]["review_request"], **sit_extra("SPECIALIZED_REVIEW"),
                    **({"measured_load": _sit()["measured_load"](row["art_response"], a["language_review_response"]["copy"])}
                       if chosen is not None else {}),
                    **({"cold_read": _cold().for_judge(cold, chosen["brief"]["objetivo"]["value"])} if cold else {}),
                    **({"layout_options": {"instruction": _layout()["REVIEW"], "chosen": row["art_response"]["layout_choice"]["chosen"],
                                           "options": [{k: o[k] for k in ("name", "boxes", "traits", "measures")}
                                                       for o in layout["payload"]["options"]]}} if layout is not None else {})}
        if chosen is not None:
            _sit()["check_review_is_about_this_plan"](
                row["review_response"], row["art_response"], a["language_review_response"]["copy"])
            _sit()["check_review_reads_the_measures"](row["review_response"], row["art_response"])
        if cold:
            _cold().check_review_hears_it(row["review_response"], cold)
        cycle = review_blueprint_cycle(art, strategy, identity, history, row["review_response"],
                                       specialized=True)
        state_name = cycle["payload"]["state"]
        if state_name == "BLUEPRINT_REVIEW_PASS":
            require(i == len(state["attempts"]) - 1, "P5_ANSWER_AFTER_PASS")
            bound = bind_reviewed_identity(art, strategy, identity, cycle)
            picked = _layout()["check_choice"](layout, row["art_response"]) if layout is not None else None
            prompt = image_prompt(bound, flexible_copy=True, layout=picked) if state["schema"] in (FLEX_COPY_STATE, *COMPOSITION_STATES) else image_prompt(bound)
            return {"stage": "IMAGE_PROMPT", "result": prompt}
        if recovery and state_name == "BLUEPRINT_REVIEW_EXHAUSTED":
            require(i == len(state["attempts"]) - 1, "P5_ANSWER_AFTER_EXHAUSTED")
            return _terminal("BLUEPRINT_REVIEW_EXHAUSTED", cycle)
        require(state_name == "RETURN_TO_ART_DIRECTION", "P5_REVIEW_EXHAUSTED")
        history = cycle["payload"]["history"]
    if not state["attempts"]:
        return {"stage": "ART_BLUEPRINT", "attempt": 1, "request": blueprint, **sit_extra("ART_BLUEPRINT")}
    return {"stage": "ART_BLUEPRINT", "attempt": len(state["attempts"]) + 1,
            "request": cycle["payload"]["correction_request"], **sit_extra("ART_BLUEPRINT")}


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
             "STRIP": "franja de color", "EDITORIAL": "texto de acción sin caja", "ACCENT_FILLED":"superficie de acción lima"}


def _name(spec):
    if spec["kind"] == "generated":
        return "Fotografía"
    if spec["kind"] == "logo":
        return "Logo"
    return SLOT_NAMES[spec["copy_keys"][0]]


def _planned_zones(specs, focus):
    """Where each part must end up, for the generator and for the review of the finished image."""
    zones = {}
    split = any((s["copy_keys"] or [None])[0] == "emphasis" for s in specs.values())
    for lid, s in specs.items():
        if s["kind"] == "generated":
            if focus:
                zones[lid] = {"name": "Foco de la foto", "kind": "focus", "box": focus}
        else:
            layout = s["text_layout"] or {}
            zones[lid] = {"name": "Botón" if s["kind"] == "cta" else "Titular" if s["copy_keys"] == ["headline"] and not split else _name(s), "kind": s["kind"], "box": s["box"],
                          **({"size_px": layout["size_px"], "align": layout["align"]} if layout else {})}
    return zones


def image_prompt(bound, *, flexible_copy=False, layout=None):
    """Approved, identity-bound plan -> one prompt for GPT's native image generator."""
    p = bound["payload"]
    require(bound == seal(p) and p["state"] == "IDENTITY_BOUND_RESOURCES_PENDING"
            and p["preventive_review_cycle"]["payload"]["state"] == "BLUEPRINT_REVIEW_PASS",
            "P5_PROMPT_NEEDS_APPROVED_PLAN")
    plan = p["plan"]
    bp = plan["blueprint"]
    specs = {s["id"]: s for s in bp["layer_specs"]}
    copy = {c["name"]: c["copy"] for c in plan["components"]}
    bindings = {b["layer"]: b for b in p["bindings"]}
    order = bp.get("stack_order") or [s["id"] for s in bp["layer_specs"]]
    reading = bp.get("reading_order") or order
    direction = {k: v["instruction"] for k, v in plan["direction"].items()}
    composition=p.get("composition")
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
    if composition and ("advertising_palette" in p["identity_source"] or "art_direction" in p["identity_source"]):
        lines[1]="Formato vertical 4:5, exactamente 1080 × 1350 px. Base cromática "+_hex(p["backdrop_color"])+", puede quedar integrada o cubierta por la escena."
        lines.insert(2,"Color: aplica los roles cromáticos del diseño según su función, conserva la identidad SALY, el contraste del logo y de la acción. No impongas cuotas ni un número fijo de colores.")
    if composition and "art_direction" in p["identity_source"]:
        ad=p["identity_source"]["art_direction"]["direction"]
        lines.extend(["Dirección publicitaria: "+ad[k] for k in ("photography","color")])
        lines.append("Respeta las posiciones, los tamaños y los pesos de esta lista. No agregues formas, curvas, ondas ni franjas que no estén en ella.")
    if composition:
        lines.insert(1, "Construye un anuncio, no una diapositiva ni una interfaz. Integra los recursos visuales previstos, el texto y la acción como una composición con un foco claro. "
                     "No pongas franjas blancas ni desvanecidos a blanco detrás del texto, ni cortes la cabeza de la persona. "
                     "Respeta el contraste, el espacio negativo y la lectura móvil; usa franjas, tarjetas o botones solo si cumplen una función comunicativa.")
        lines.insert(7, "Lectura inicial: "+composition["plan"]["first_read"]+" Relación visual y verbal: "+composition["plan"]["text_image_relation"])
    focus = layout["boxes"]["focus"] if layout else None
    zones = _planned_zones(specs, focus) if layout else None
    texts = []
    for lid in order:
        s, b = specs[lid], bindings[lid]
        name = "Acción" if composition and s["kind"] == "cta" else _name(s)
        if zones and s["kind"] == "text":
            name = zones[lid]["name"]
        head = f"- {name} ({_where(s['box'])}): "
        if s["kind"] == "generated":
            colors = ", ".join(_hex(v) for v in b["colors"].values())
            lines.append(head + s["resource"] + " " + s["instruction"]
                         + (" Colores de diseño previstos: "+colors+"; conserva los tonos naturales de la escena." if composition and colors else "")
                         + (f" Lo primero que se mira en la foto (rostro, manos u objeto principal) queda {_where(focus)}, y nada lo tapa." if focus else ""))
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
                accent = t.get("mode") == "ACCENT_FILLED"
                look = (CTA_MODES.get(t.get("mode"), "botón") + f" {_hex(c['lime'] if accent else c.get('cta'))}"
                        + (f" con texto {_hex(c['ink'])}" if accent else f" con texto {_hex(c['on_cta'])}" if "on_cta" in c else "")
                        + (f" y esquinas redondeadas de {t['radius_px']} px" if t.get("radius_px") else ""))
            else:
                look = "color " + ", ".join(_hex(v) for v in b["colors"].values())
            lines.append(head + f"texto exacto «{literal}». {look[0].upper() + look[1:]}; {fmt}. " + s["instruction"])
        if composition and lid in composition["plan"]["overlays"]:
            overlay=composition["plan"]["overlays"][lid]
            lines.append("  Tratamiento de integración: "+overlay["contrast_plan"]+" "+overlay["focal_clearance"])
    if zones and any(s["kind"] == "generated" for s in specs.values()):
        lines.append("Zonas protegidas de la foto: deja lisas, de un solo tono y sin objetos, bordes ni sombras fuertes, "
                     + "; ".join(_where(z["box"]) for z in zones.values() if z["kind"] in ("text", "cta", "logo")) + ".")
    lines += [
        "Orden de lectura: " + ", ".join("acción" if composition and specs[i]["kind"]=="cta" else (zones[i]["name"] if zones and i in zones else _name(specs[i])).lower() for i in reading) + ".",
        "Escribe cada texto exactamente como está entre comillas, con sus tildes y signos, una sola vez.",
        "Todas las líneas de un mismo texto se apoyan en el mismo borde, el que indica su alineación, y todos los textos usan la misma familia de letra.",
        "Los objetos guardan tamaños creíbles entre sí: lo servido cabe en su recipiente y las manos agarran de verdad.",
        "No agregues ningún otro texto, cifra, monto, porcentaje, fecha, sello, marca, ícono, "
        "pantalla de celular ni interfaz. No redibujes el logo." +
        (" Pon cada texto en su lugar exacto; no añadas copy para rellenar ni ocultes el foco o condiciones." if zones else
         " El texto sobre la fotografía es opcional; si se integra, usa solo las zonas y tratamientos de contraste previstos. No añadas copy para rellenar ni ocultes el foco o condiciones." if composition else " No pongas texto encima de la fotografía."),
    ]
    prompt = "\n".join(lines)
    leaked = [i for i in specs if i != "logo" and re.search(r"\b" + re.escape(i) + r"\b", prompt)]
    selected = [r["quote"] for r in plan["requirements"] if r["id"] in SLOT_LIMITS]
    checks = {
        "texts_literal": all(f"«{t}»" in prompt for t in texts),
        "texts_count": (sorted(texts) == sorted(selected) if flexible_copy else len(texts) == len(SLOT_LIMITS)),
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
                 "texts": texts, **({"planned_zones": zones, "reading_order": list(reading)} if zones else {}), "logo_attachment": bindings[logo].get("resource_locator"), "checks": checks,
                 **({"composition_check": deepcopy(composition["check"])} if composition else {}),
                 "bound_sha256": bound["sha256"], "render_executed": False, "effect_authority": False})


def layout_decision(state):
    """The measured study of a finished plan, as its own blueprint request carries it."""
    early = dict(deepcopy(state), attempts=[])
    return replay(early)["request"]["payload"]["layout_decision"]


def _prior_layouts(rows):
    """Layouts of the latest pieces: the caller's, or the ones kept in the repository."""
    return deepcopy(_layout()["check_history"](_layout()["load_history"]() if rows is None else rows))


def _contextual_pins(readback):
    return {"receipt_ref": readback["receipt"]["evidence_ref"],
            "parent_execution_id": readback["parent_execution_id"],
            "manifest_sha256": readback["manifest_sha256"], "policy_sha256": readback["policy_sha256"]}


def start(text, *, recovery=False, flexible_copy=False, prior_families=None, situations=False,
          official=False, client_code=None, piece_kind=None, moment=None, prior_layouts=None,
          contextual_readback=None):
    # Opt-in candidate only; the deployed V1 executor and historical states are unchanged.
    require(situations or prior_layouts is None, "P5_LAYOUTS_NEED_SITUATIONS")
    require(contextual_readback is None or official, "P5_CONTEXTUAL_REQUIRES_OFFICIAL")
    if official:
        require(prior_families is not None, "P5_OFFICIAL_NEEDS_COMPOSITION")
        from saly_p5_official_sources_v1 import load
        state = {"schema": OFFICIAL_STATE, "request": text,
                 "sources": {"official_sources_sha256": load()[1], "identity_sha256": _read(AD_IDENTITY_PATH)[1]},
                 "client_code": client_code, "answers": {}, "attempts": [],
                 "prior_families": deepcopy(prior_families), "copy_history": [], "copy_correction": None}
        state.update({k: v for k, v in (("piece_kind", piece_kind), ("moment", moment)) if v is not None})
        if situations:
            from saly_creative_situations_v1 import BANK_PATH
            state["situation_bank_sha256"] = _read(BANK_PATH)[1]
            state["prior_layouts"] = _prior_layouts(prior_layouts)
            state["idea_first"] = state["cold_read"] = True
        if contextual_readback is not None:
            state["sources"]["contextual_identity"] = _contextual_pins(contextual_readback)
        chain_packet(state, contextual_readback=contextual_readback)
        return state
    require(client_code is None, "P5_CLIENT_NEEDS_OFFICIAL_SOURCES")
    require(piece_kind is None and moment is None, "P5_COMMERCIAL_NEEDS_OFFICIAL_SOURCES")
    state = {"schema": COMPOSITION_STATE if prior_families is not None else FLEX_COPY_STATE if flexible_copy else RECOVERY_STATE if recovery else STATE, "request": text,
             "sources": {"order_sha256": _read(ORDER_PATH)[1], "identity_sha256": _read(AD_IDENTITY_PATH if prior_families is not None else IDENTITY_PATH)[1]},
             "answers": {}, "attempts": []}
    if prior_families is not None:
        state["prior_families"]=deepcopy(prior_families)
    if situations:
        require(prior_families is not None, "P5_SITUATIONS_NEED_COMPOSITION")
        from saly_creative_situations_v1 import BANK_PATH
        state["situation_bank_sha256"] = _read(BANK_PATH)[1]
        state["prior_layouts"] = _prior_layouts(prior_layouts)
        state["idea_first"] = state["cold_read"] = True
    if recovery or flexible_copy or prior_families is not None:
        state.update(copy_history=[], copy_correction=None)
    chain_packet(state)
    return state


def answer(state, response):
    """Store one answer in the pending stage, only if the stage's own control accepts it."""
    pending = replay(state)
    trial = deepcopy(state)
    stage = pending["stage"]
    require(stage not in ("IMAGE_PROMPT", "BLOCKED", "NEEDS_ANSWER"), "P5_RUN_FINISHED")
    if stage in ("SITUATION", "IDEA"):
        trial[stage.lower() + "_response"] = deepcopy(response)
        nxt = replay(trial)
        state.clear()
        state.update(trial)
        return nxt
    recovery = trial["schema"] in (RECOVERY_STATE, FLEX_COPY_STATE, *COMPOSITION_STATES)
    sit_mode = trial.get("situation_bank_sha256") is not None
    if sit_mode and stage == "ART_BLUEPRINT":
        response = _sit()["expand_blueprint"](response, trial["answers"]["exploration_response"])
    ret = None
    if sit_mode and stage == "SPECIALIZED_REVIEW":
        response, ret = _sit()["expand_review"](response)
    if sit_mode and stage == "COPY" and trial.get("judge_copy_returns") and not trial["copy_history"]:
        require(isinstance(response, dict) and "copy_response" in response, "P5_JUDGE_COPY_CORRECTION_FIELDS")
        trial["copy_correction"] = deepcopy(response)
        trial["answers"]["copy_response"] = deepcopy(response["copy_response"])
    elif recovery and stage == "COPY" and trial["copy_history"]:
        require(isinstance(response, dict) and "copy_response" in response, "P5_COPY_CORRECTION_FIELDS")
        trial["copy_correction"] = deepcopy(response)
        trial["answers"]["copy_response"] = deepcopy(response["copy_response"])
    elif recovery and stage == "LANGUAGE_REVIEW" and isinstance(response, dict) and response.get("verdict") == "RETURN_TO_COPY":
        result = accept_language_review(pending["request"], response, allow_return=True)
        require(result["state"] == "LANGUAGE_REVIEW_RETURNED_TO_COPY", "P5_COPY_RETURN_REQUIRED")
        require(set(trial["answers"]) == {"copy_response"} and not trial["attempts"],
                "P5_COPY_RETURN_DOWNSTREAM_DRIFT")
        trial["copy_history"].append({"copy_response": deepcopy(trial["answers"]["copy_response"]),
                                     "language_review_response": deepcopy(response),
                                     "correction": deepcopy(trial["copy_correction"])})
        trial["answers"] = {}
        trial["copy_correction"] = None
    elif stage == "ART_BLUEPRINT":
        trial["attempts"].append({"art_response": response})
        require(len(trial["attempts"]) <= BLUEPRINT_REVIEW_MAX_ATTEMPTS, "P5_ATTEMPT_LIMIT")
    elif stage == "COLD_READ":
        trial["attempts"][-1]["cold_read_response"] = deepcopy(response)
    elif stage == "SPECIALIZED_REVIEW":
        trial["attempts"][-1]["review_response"] = response
    elif stage == "LAYOUT_STUDY":
        trial["answers"]["layout_response"] = deepcopy(response)
    else:
        trial["answers"][{v: k for k, v in STAGE_NAMES.items()}[stage]] = response
    nxt = replay(trial)  # raises on the stage's own control
    if ret is not None:
        # The plan judge sends the text back to the copy: the stage that owns the fault.
        require(nxt["stage"] == "ART_BLUEPRINT" or (nxt["stage"] == "BLOCKED"
                and nxt["result"]["payload"]["reason"] == "BLUEPRINT_REVIEW_EXHAUSTED"), "P5_JUDGE_COPY_RETURN_NOT_RETURNED")
        last = trial["attempts"][-1]
        facet = _sit()["check_judge_copy_return"](ret, last["review_response"], last["art_response"])
        returns = trial.setdefault("judge_copy_returns", [])
        require(len(returns) < _sit()["JUDGE_COPY_RETURN_MAX"], "P5_JUDGE_COPY_RETURN_LIMIT")
        returns.append({"return_to": deepcopy(ret), "finding": deepcopy(facet),
                        "snapshot": {"answers": deepcopy(trial["answers"]), "attempts": deepcopy(trial["attempts"]),
                                     "copy_history": deepcopy(trial["copy_history"]),
                                     "copy_correction": deepcopy(trial["copy_correction"])}})
        trial.update(answers={}, attempts=[], copy_history=[], copy_correction=None)
        nxt = replay(trial)
    state.clear()
    state.update(trial)
    return nxt

