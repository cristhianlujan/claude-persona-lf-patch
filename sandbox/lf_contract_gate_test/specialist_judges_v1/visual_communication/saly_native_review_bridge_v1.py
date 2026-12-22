"""SALY candidate bridge for the existing native BUILD_CANDIDATE recorder.

The immutable Git artifact carries the full specialized review. A generic
PASS means successful receipt validation, not artistic approval. No counter,
database writer, new transport, independent judge or effect authority.
Only an admitted linear program successor may inherit a prior cycle.
"""
import base64
import hashlib
import json
import re
import sys
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "scripts"))
from saly_creative_blueprint_handoff_v1 import (
    accept_blueprint, identity_context, request_blueprint, request_art_concept, accept_art_concept,
    request_art_exploration, accept_art_exploration, request_art_selection, accept_art_selection,
    review_blueprint_cycle, seal, BLUEPRINT_REVIEW_MAX_ATTEMPTS,
)
from saly_visual_director_v44 import strategy_packet, accept_strategy
from saly_copywriter_v1 import copy_packet, accept_copy
from saly_language_review_v1 import language_review_packet, accept_language_review
from saly_company_profile_v1 import company_context

BASE = "sandbox/lf_contract_gate_test/specialist_judges_v1/visual_communication/"
PLAN = BASE + "saly_native_review_plan_v1.json"
OUTPUT = BASE + "saly_native_review_output_v1.json"
BRIDGE = BASE + "saly_native_review_bridge_v1.py"
SCHEMA = "SALY_NATIVE_REVIEW_CARRIER_V1"
ACCEPTANCE = "Recibo especializado íntegro, reproducible y vinculado al intento autorizado."
STAGES = {f"saly_review_{i}": i for i in range(1, 4)}
CHAIN_ORDER = "SALY_OBJECTIVE_CHAIN_ORDER_V1"
CHAIN_REQUEST = "SALY_OBJECTIVE_CHAIN_REQUEST_V1"
CHAIN_STAGES = ("STRATEGY", "ART_EXPLORATION_V3", "ART_SELECTION_V3",
                "ART_BLUEPRINT", "SPECIALIZED_REVIEW")
# Objective-only order: native GPT writes the texts first, reviews their language as the
# worker would read them, then the same chain follows.
COPY_CHAIN_ORDER = "SALY_OBJECTIVE_CHAIN_ORDER_V2"
COPY_CHAIN_REQUEST = "SALY_OBJECTIVE_CHAIN_REQUEST_V2"
COPY_CHAIN_STAGES = ("COPY", "LANGUAGE_REVIEW") + CHAIN_STAGES


def require(ok, code):
    if not ok:
        raise ValueError(code)


def public_source(path):
    return (isinstance(path, str) and path.startswith("sandbox_runs/saly_v04_final/")
            and path.endswith(".json") and str(PurePosixPath(path)) == path
            and ".." not in PurePosixPath(path).parts)


def git_bytes(receiver, path, ref):
    require(re.fullmatch(r"[a-f0-9]{40}", ref or "") is not None, "SALY_NATIVE_SOURCE_REF")
    data = receiver.gh(f"repos/{receiver.repo}/contents/{path}?ref={ref}")
    require(data.get("type") == "file" and data.get("path") == path
            and data.get("encoding") == "base64", "SALY_NATIVE_SOURCE_REQUIRED")
    raw = base64.b64decode("".join(data["content"].split()), validate=True)
    blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
    require(0 < len(raw) <= 900000 and blob == data.get("sha"), "SALY_NATIVE_SOURCE_DIGEST")
    return raw


def source_request(receiver, task, spec):
    raw = []
    for path in (spec["request_path"], spec["identity_path"]):
        content = git_bytes(receiver, path, receiver.head)
        source = f"github://{receiver.repo}@{receiver.head}/{path}"
        require(task["source_sha256"].get(source) == hashlib.sha256(content).hexdigest(),
                "SALY_NATIVE_SOURCE_PIN")
        raw.append(content)
    source = json.loads(raw[0])
    if source.get("schema_version") == COPY_CHAIN_ORDER:
        # Objective-only order: no brief texts exist yet; the chain starts at the copy step.
        return copy_chain_request(source, identity_context(
            raw[1], hashlib.sha256(raw[1]).hexdigest(), logo_asset=source.get("logo_asset")))
    # Only the public brief and strategy are consumed; never a historical verdict.
    brief = source["brief"]
    strategy_req = strategy_packet(brief, [1080, 1350])
    if source.get("schema_version") == CHAIN_ORDER:
        # Chained order: native GPT answers every stage, starting at strategy.
        return chain_request(source, strategy_req, identity_context(
            raw[1], hashlib.sha256(raw[1]).hexdigest(), logo_asset=source.get("logo_asset")))
    strategy = accept_strategy(strategy_req, {**source["strategy_response_unbound"],
                                             "request_sha256": strategy_req["sha256"]})
    staged = source.get("schema_version") in ("SALY_STAGED_CREATION_PROBE_V2", "SALY_SKILLS_CREATION_PROBE_V3")
    skills = source.get("schema_version") == "SALY_SKILLS_CREATION_PROBE_V3"
    if staged:
        require(isinstance(source.get("logo_asset"),dict),"BLUEPRINT_LOGO_LOCATOR_REQUIRED")
    identity = identity_context(raw[1], hashlib.sha256(raw[1]).hexdigest(), logo_asset=source.get("logo_asset"))
    decision = None
    if staged:
        require(isinstance(source.get("exploration_response_unbound"),dict) and isinstance(source.get("selection_response_unbound"),dict),"ART_SELECTION_REQUIRED")
        er=request_art_exploration(strategy,identity,skills=skills)
        exploration=accept_art_exploration(er,{**source["exploration_response_unbound"],"request_sha256":er["sha256"]})
        sr=request_art_selection(strategy,identity,exploration)
        decision=accept_art_selection(sr,{**source["selection_response_unbound"],"request_sha256":sr["sha256"]})
    elif source.get("schema_version") == "SALY_STAGED_CREATION_PROBE_V1":
        require(isinstance(source.get("concept_response_unbound"),dict),"ART_CONCEPT_DECISION_REQUIRED")
        concept_request=request_art_concept(strategy,identity)
        decision=accept_art_concept(concept_request,{**source["concept_response_unbound"],"request_sha256":concept_request["sha256"]})
    return request_blueprint(strategy, identity, enriched=True, anti_ai=True,
                             advertising=True, flexible_cta=True, concept_decision=decision)


def chain_request(source, strategy_req, identity):
    require(set(source) == {"schema_version", "scope", "brief", "logo_asset", "effect_authority"}
            and source["effect_authority"] is False and isinstance(source["logo_asset"], dict)
            and not any(k.endswith("_unbound") for k in source), "SALY_CHAIN_ORDER_FIELDS")
    return seal({"schema": CHAIN_REQUEST, "stages": list(CHAIN_STAGES),
                 "strategy_request": strategy_req, "identity": identity,
                 "effect_authority": False})


def copy_chain_request(source, identity, *, flexible_copy=False, prior_families=None):
    base = {"schema_version", "scope", "commercial_order", "logo_asset", "effect_authority"}
    official = base | {"company_profile", "official_sources_sha256"}
    require((set(source) in (base, base | {"company_profile"})
             or official <= set(source) <= official | {"client_company", "commercial_context"})
            and source["effect_authority"] is False and isinstance(source["logo_asset"], dict),
            "SALY_COPY_CHAIN_ORDER_FIELDS")
    company = None
    if "company_profile" in source:
        # Snapshot exported from saly.company_profile_v1 (and saly.client_company_v1 for a B2B
        # piece); the harness has no database link.
        label = "SUPABASE_EXPORT_SNAPSHOT" if "official_sources_sha256" in source else "PINNED_EXPORT_OFFLINE"
        company = company_context(source["company_profile"], source=label, client=source.get("client_company"),
                                  commercial=source.get("commercial_context"))
        identity = {**identity, "company": company}
    return seal({"schema": COPY_CHAIN_REQUEST, "stages": list(COPY_CHAIN_STAGES),
                 "copy_request": copy_packet(source["commercial_order"], [1080, 1350], company, flexible=flexible_copy),
                 "identity": identity, "effect_authority": False,
                 **({"prior_families": list(prior_families)} if prior_families is not None else {})})


def is_chain(packet):
    return packet.get("payload", {}).get("schema") in (CHAIN_REQUEST, COPY_CHAIN_REQUEST)


def chain_blueprint(packet, chain):
    """Replay every native stage in order; no stage may be supplied from a file."""
    require(is_chain(packet) and packet == seal(packet["payload"]), "SALY_CHAIN_REQUEST_SEAL")
    p = packet["payload"]
    stages = {"strategy_response", "exploration_response", "selection_response"}
    copy_first = p["schema"] == COPY_CHAIN_REQUEST
    require(isinstance(chain, dict)
            and set(chain) == (stages | {"copy_response", "language_review_response"} if copy_first else stages),
            "SALY_CHAIN_STAGES_REQUIRED")
    identity = p["identity"]
    if copy_first:
        # Native GPT reviews the language of the texts it just wrote; the strategy request is
        # derived from the reviewed texts.
        written = accept_copy(p["copy_request"], chain["copy_response"])
        reviewed = accept_language_review(language_review_packet(p["copy_request"], written),
                                          chain["language_review_response"])
        strategy_request = strategy_packet(reviewed["brief"], [1080, 1350], identity.get("company"), identity.get("art_direction"),
                                           identity.get("situation_bank"))
    else:
        strategy_request = p["strategy_request"]
    strategy = accept_strategy(strategy_request, chain["strategy_response"])
    er = request_art_exploration(strategy, identity, skills=True, prior_families=p.get("prior_families"),
                                 situations=identity.get("situation_bank"))
    exploration = accept_art_exploration(er, chain["exploration_response"])
    sr = request_art_selection(strategy, identity, exploration)
    decision = accept_art_selection(sr, chain["selection_response"])
    require(decision["payload"].get("decision_version") == "V3", "SALY_CHAIN_SKILLS_ROUTE_REQUIRED")
    return request_blueprint(strategy, identity, enriched=True, anti_ai=True,
                             advertising=True, flexible_cta=True, concept_decision=decision)


def blueprint_packet(packet, artifact):
    if not is_chain(packet):
        return packet
    require(isinstance(artifact, dict) and "chain" in artifact, "SALY_CHAIN_STAGES_REQUIRED")
    return chain_blueprint(packet, artifact["chain"])


def replay(packet, cycle):
    require(isinstance(cycle, dict) and set(cycle) == {"payload", "sha256"}
            and cycle == seal(cycle["payload"]), "SALY_NATIVE_CYCLE_SEAL")
    p = cycle["payload"]
    history = p.get("history")
    require(isinstance(history, list) and 1 <= len(history) <= BLUEPRINT_REVIEW_MAX_ATTEMPTS,
            "SALY_NATIVE_ATTEMPT_LIMIT")
    require(p.get("state") in ("BLUEPRINT_REVIEW_PASS", "RETURN_TO_ART_DIRECTION",
                               "BLUEPRINT_REVIEW_EXHAUSTED"), "SALY_NATIVE_JUDGMENT_REQUIRED")
    require(all(isinstance(row, dict) and set(row) == {"art_response", "review_response"}
                for row in history), "SALY_NATIVE_HISTORY_FIELDS")
    strategy, identity = packet["payload"]["strategy"], packet["payload"]["identity"]
    art = accept_blueprint(packet, history[-1]["art_response"], strategy, identity)
    checked = review_blueprint_cycle(art, strategy, identity, history[:-1],
                                    history[-1]["review_response"], specialized=True)
    require(checked == cycle and p["attempt"] == len(history), "SALY_NATIVE_CYCLE_DRIFT")
    return p


def envelope(packet, cycle, program_sha256, chain=None):
    out = {"schema": SCHEMA, "program_sha256": program_sha256,
           "request_sha256": packet["sha256"], "cycle": cycle,
           "effect_authority": False}
    if is_chain(packet):
        out["chain"] = chain
    return out


def evaluate_artifact(packet, artifact, *, program_sha256, attempt, prior=None):
    require(isinstance(artifact, dict)
            and artifact == envelope(packet, artifact.get("cycle"), program_sha256, artifact.get("chain"))
            and re.fullmatch(r"[a-f0-9]{64}", program_sha256 or "") is not None,
            "SALY_NATIVE_PROGRAM_OR_REQUEST_DRIFT")
    require(type(attempt) is int and 1 <= attempt <= BLUEPRINT_REVIEW_MAX_ATTEMPTS,
            "SALY_NATIVE_ATTEMPT_LIMIT")
    art_packet = blueprint_packet(packet, artifact)
    p = replay(art_packet, artifact["cycle"])
    require(p["attempt"] == attempt, "SALY_NATIVE_ATTEMPT_DRIFT")
    if attempt == 1:
        require(prior is None, "SALY_NATIVE_ORIGIN_HAS_PREDECESSOR")
    else:
        require(isinstance(prior, dict) and prior == envelope(packet, prior.get("cycle"), program_sha256, prior.get("chain"))
                and prior.get("chain") == artifact.get("chain"),
                "SALY_NATIVE_PREDECESSOR_REQUIRED")
        previous = replay(art_packet, prior["cycle"])
        require(previous["state"] == "RETURN_TO_ART_DIRECTION",
                "SALY_NATIVE_PREDECESSOR_TERMINAL")
        require(previous["attempt"] == attempt - 1
                and previous["history"] == p["history"][:-1]
                and previous["receipts"] == p["receipts"][:-1],
                "SALY_NATIVE_HISTORY_DRIFT")
    out = {"schema": SCHEMA, "program_sha256": program_sha256,
            "request_sha256": packet["sha256"], "attempt": p["attempt"],
            "state": p["state"], "cycle_sha256": artifact["cycle"]["sha256"],
            "artifact_sha256": seal(artifact)["sha256"],
            "blueprint_sha256": p["blueprint_sha256"],
            "last_receipt_sha256": p["receipts"][-1]["sha256"],
            "remaining_attempts": p["remaining_attempts"],
            "effect_authority": False}
    if is_chain(packet):
        out["chain_stages"] = list(packet["payload"]["stages"])
        out["blueprint_request_sha256"] = art_packet["sha256"]
    return out


def read_previous(receiver, predecessor, program, mandate, read_predecessor):
    # This callback is the existing authenticated program-archive reader,
    # not material supplied by the native response or owner event.
    verified = read_predecessor(receiver, program, mandate, predecessor, include_receipt=True)
    receipt = verified["receipt"]
    history = receipt.get("history")
    require(isinstance(history, list) and len(history) == 1, "SALY_NATIVE_PREDECESSOR_HISTORY")
    row = history[0]
    candidate = row.get("verified_candidate_artifact")
    consumed = row.get("receipt") or {}
    require(isinstance(candidate, dict) and candidate == consumed.get("candidate_artifact")
            and consumed.get("state") == "CONSUMED"
            and candidate.get("verified") is True and candidate.get("effect_authority") is False
            and candidate.get("branch_updated") is False
            and candidate.get("changed_paths") == [OUTPUT]
            and isinstance(candidate.get("specialized_review"), dict),
            "SALY_NATIVE_PREDECESSOR_UNCONSUMED")
    summary = candidate["specialized_review"]
    artifact = row.get("specialized_review_artifact")
    require(summary.get("program_sha256") == program["program_sha256"],
            "SALY_NATIVE_PREDECESSOR_FOREIGN")
    require(isinstance(artifact, dict) and seal(artifact)["sha256"] == summary.get("artifact_sha256"),
            "SALY_NATIVE_PREDECESSOR_ARTIFACT_DRIFT")
    # The authenticated terminal archive preserves the full artifact even
    # after an off-branch candidate Git object is no longer accessible.
    return candidate, summary, artifact


def prepare_step(receiver, steps, parent_steps, program, mandate, read_predecessor):
    selected = [s for s in steps + (parent_steps or []) if "specialized_review" in s]
    if not selected:
        return
    require(len(steps) == len(selected) == 1 and parent_steps is None,
            "SALY_NATIVE_SINGLE_ATTEMPT_REQUIRED")
    step = selected[0]
    spec = step["specialized_review"]
    require(isinstance(spec, dict) and set(spec) == {"schema", "request_path", "identity_path"}
            and spec["schema"] == SCHEMA and public_source(spec["request_path"])
            and public_source(spec["identity_path"]) and spec["request_path"] != spec["identity_path"]
            and step["kind"] == "BUILD_CANDIDATE" and step["allowed_paths"] == [OUTPUT]
            and step["criteria"] == [ACCEPTANCE], "SALY_NATIVE_STEP_CONTRACT")
    require(isinstance(program, dict) and program["plan_path"] == PLAN
            and program["stage_id"] in STAGES and program["closes_stage"] is True,
            "SALY_NATIVE_PROGRAM_REQUIRED")
    require({PLAN, BRIDGE, spec["request_path"], spec["identity_path"],
             "scripts/saly_creative_blueprint_handoff_v1.py"}.issubset(step["source_paths"]),
            "SALY_NATIVE_SOURCE_COVERAGE")
    plan_bytes = git_bytes(receiver, PLAN, receiver.head)
    expected_plan = {"schema_version": "SALY_NATIVE_REVIEW_PROGRAM_V1",
                     "scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT", "effect_authority": False,
                     "stages": [{"id": f"saly_review_{i}",
                                 "depends_on": [] if i == 1 else [f"saly_review_{i-1}"],
                                 "acceptance": [ACCEPTANCE]} for i in range(1, 4)]}
    require(json.loads(plan_bytes) == expected_plan
            and hashlib.sha256(plan_bytes).hexdigest() == program["plan_sha256"],
            "SALY_NATIVE_PROGRAM_PLAN_DRIFT")
    attempt = STAGES[program["stage_id"]]
    predecessors = program["predecessors"]
    require(len(predecessors) == (0 if attempt == 1 else 1)
            and program["entry_stage"] == (attempt == 1),
            "SALY_NATIVE_PREDECESSOR_REQUIRED")
    packet = source_request(receiver, step, spec)
    pin = {**spec, "attempt": attempt, "program_sha256": program["program_sha256"],
           "request_sha256": packet["sha256"], "prior": None, "output_path": OUTPUT}
    prior = None
    if attempt > 1:
        predecessor = predecessors[0]
        require(predecessor["stage_id"] == f"saly_review_{attempt-1}", "SALY_NATIVE_PREDECESSOR_STAGE")
        candidate, summary, prior = read_previous(receiver, predecessor, program, mandate, read_predecessor)
        p = replay(blueprint_packet(packet, prior), prior["cycle"])
        require(prior == envelope(packet, prior["cycle"], program["program_sha256"], prior.get("chain"))
                and summary["request_sha256"] == packet["sha256"]
                and summary["cycle_sha256"] == prior["cycle"]["sha256"]
                and summary["attempt"] == p["attempt"] == attempt-1
                and summary["state"] == p["state"] == "RETURN_TO_ART_DIRECTION",
                "SALY_NATIVE_PREDECESSOR_TERMINAL_OR_DRIFT")
        pin["prior"] = {"candidate_sha": candidate["candidate_sha"],
                        "cycle_sha256": summary["cycle_sha256"],
                        "artifact_sha256": summary["artifact_sha256"],
                        "exit_comment_id": predecessor["exit_comment_id"]}
    else:
        # Reuse the authenticated program exit surface; a completed origin is
        # not a new campaign. Simultaneous new origins are not certified here.
        for comment in receiver.comments():
            body = comment.get("body") or ""
            prefix = "LF_NATIVE_EXIT_CONTINUATION_V1\n"
            if comment.get("user", {}).get("login") != "github-actions[bot]" or not body.startswith(prefix):
                continue
            published = json.loads(body[len(prefix):]).get("program") or {}
            require(published.get("program_sha256") != program["program_sha256"]
                    or published.get("stage_id") not in STAGES, "SALY_NATIVE_ORIGIN_ALREADY_CONSUMED")
    step["specialized_review"] = pin
    return prior


# Optional candidate transport; the existing single allowed output path is
# unchanged. Decode only after pinning codec/schema to the task's exact HEAD.
# The archived artifact remains the legacy canonical receipt for succession.
def decode_candidate_output(receiver, task, raw):
    def unique(pairs):
        out = {}
        for key, value in pairs:
            require(key not in out, "SALY_NATIVE_DUPLICATE_JSON_KEY")
            out[key] = value
        return out
    value = json.loads(raw, object_pairs_hook=unique)
    if not isinstance(value, dict) or set(value) != {"manifest", "domains"}:
        return value
    for path in ("scripts/saly_review_bundle_v1.py",
                 "sandbox_runs/saly_v04_final/saly_review_bundle_v1.schema.json"):
        content = git_bytes(receiver, path, receiver.head)
        source = f"github://{receiver.repo}@{receiver.head}/{path}"
        require(task["source_sha256"].get(source) == hashlib.sha256(content).hexdigest()
                and (ROOT / path).read_bytes() == content, "SALY_NATIVE_BUNDLE_SOURCE_PIN")
    from saly_review_bundle_v1 import unpack
    return unpack(value)


def verify_candidate_output(receiver, task, candidate, *, prior=None):
    spec = task["specialized_review"]
    packet = source_request(receiver, task, spec)
    require(packet["sha256"] == spec["request_sha256"]
            and candidate["changed_paths"] == [OUTPUT], "SALY_NATIVE_CANDIDATE_SCOPE")
    require((prior is None) == (spec["prior"] is None), "SALY_NATIVE_PREDECESSOR_REQUIRED")
    if prior is not None:
        require(prior["cycle"]["sha256"] == spec["prior"]["cycle_sha256"]
                and seal(prior)["sha256"] == spec["prior"]["artifact_sha256"],
                "SALY_NATIVE_PREDECESSOR_DRIFT")
    artifact = decode_candidate_output(receiver, task, git_bytes(receiver, OUTPUT, candidate["candidate_sha"]))
    summary = evaluate_artifact(packet, artifact, program_sha256=spec["program_sha256"],
                                attempt=spec["attempt"], prior=prior)
    return {**candidate, "specialized_review": summary, "specialized_review_artifact": artifact}
