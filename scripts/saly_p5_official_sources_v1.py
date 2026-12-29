"""SALY P5 official sources: what the chain reads from Supabase, exported once and sealed.

The harness that runs P5 has no database connection, so a run reads one snapshot of the
official sources, exported read-only from Supabase by `export` (psql, PG* environment):

- company_profile: saly.company_profile_v1('SALY-001'), the sealed SALY profile.
- identity_approved: saly.v_identity_current for SALY-001 (ACTIVE elements, APPROVED versions).
- identity_pending: the campaign and ecosystem candidates the owner chose on 21/12/2026 that are
  still DRAFT/CANDIDATE in the database; every role that uses one says so.
- brand_logo: the approved primary logo row of saly.brand_assets.
- commercial: campaign moments, commission tiers including IGV and commercial rules (owner
  decisions of 21/12/2026); amounts travel as text so their digest is exact.
- clients: every sealed client of saly.client_company_v1 for SALY-001.

Each source keeps the exact jsonb text digest the database returned, so `load` can prove the
snapshot was not edited by hand. Nothing here writes to the database. `check` re-exports and
reports any drift between the database and the committed snapshot.
"""
from saly_json_copy_v1 import deepcopy
from decimal import Decimal
from hashlib import md5, sha256
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT_PATH = "sandbox_runs/saly_v04_final/saly_p5_official_sources_v1.json"
SCHEMA = "SALY_P5_OFFICIAL_SOURCES_V1"
PROJECT = "SALY-001"
SOURCE_LABEL = "SUPABASE_EXPORT_SNAPSHOT"
PENDING = "PENDING_OWNER_APPROVAL"
LOGO_CODE = "logo.primary.transparent"
# Owner's choice of 21/12/2026: the approved identity plus the campaign colors. These rows are read
# from the database as they stand (latest version of each); once a row is APPROVED and ACTIVE its
# role counts as approved, and the campaign colors bring their usage rule from the same row.
PENDING_CODES = (
    "candidate.saly_p4_v046.color.campaign.coral_humano",
    "candidate.saly_p4_v046.color.campaign.lima_electrico",
    "candidate.saly_p4_v046.color.ecosystem.info.icon",
    "candidate.saly_p4_v046.color.ecosystem.info.surface",
    "candidate.saly_p4_v046.color.ecosystem.saly_rewards.border",
    "candidate.saly_p4_v046.font.weight.500",
)
# P5 palette role -> official element. Approved semantic roles where the database has one;
# the rest point to the pending candidates above. Changing a role is a reviewed code change.
ROLE_MAP = {
    "white": "candidate.saly_ds_v1.semantic.color.surface.page",
    "tech": "candidate.saly_ds_v1.semantic.color.surface.subtle",
    "line": "candidate.saly_ds_v1.semantic.color.border.subtle",
    "ink": "candidate.saly_ds_v1.semantic.color.text.primary",
    "secondary": "candidate.saly_ds_v1.semantic.color.text.secondary",
    "brand": "color.brand.primary",
    "cta": "color.action.primary.bg",
    "on_cta": "candidate.saly_ds_v1.semantic.color.action.primary.text",
    "rewards_bg": "candidate.saly_ds_v1.semantic.color.module.rewards.bg",
    "rewards_fg": "candidate.saly_ds_v1.semantic.color.module.rewards.icon",
    "benefits_bg": "candidate.saly_home_v3.semantic.color.module.benefits.bg",
    "benefits_fg": "candidate.saly_ds_v1.semantic.color.module.benefits.icon",
    "plus_bg": "candidate.saly_ds_v1.semantic.color.module.plus.bg",
    "plus_fg": "candidate.saly_ds_v1.semantic.color.module.plus.icon",
    "coral": "candidate.saly_p4_v046.color.campaign.coral_humano",
    "lime": "candidate.saly_p4_v046.color.campaign.lima_electrico",
    "info_bg": "candidate.saly_p4_v046.color.ecosystem.info.surface",
    "info_fg": "candidate.saly_p4_v046.color.ecosystem.info.icon",
    "rewards_border": "candidate.saly_p4_v046.color.ecosystem.saly_rewards.border",
    "rewards_line": "candidate.saly_p4_v046.color.ecosystem.saly_rewards.border",
}
CAMPAIGN_CODES = {"coral": "candidate.saly_p4_v046.color.campaign.coral_humano",
                  "lime": "candidate.saly_p4_v046.color.campaign.lima_electrico"}
CAMPAIGN_CODES = {**CAMPAIGN_CODES, **{v: k for k, v in CAMPAIGN_CODES.items()}}
USAGE_RULE_KEYS = {"semantic_role", "allowed_usage", "blocked_usage", "text_on", "text_over_it",
                   "meaningful_graphic_on", "max_area_pct", "combined_max_area_pct", "creative_freedom",
                   "when_to_use", "scope", "rule_text"}
FONT_FAMILY_CODE = "candidate.saly_ds_v1.typography.font.family.base"
HEX = re.compile(r"#[0-9A-Fa-f]{6}")

QUERIES = {
    "company_profile": "select saly.company_profile_v1('SALY-001')::text",
    "identity_approved": (
        "select coalesce(jsonb_agg(jsonb_build_object('code',element_code,'family',family,"
        "'version',version_number,'channel',channel_code,'value',value_json->'value') "
        "order by element_code),'[]'::jsonb)::text from saly.v_identity_current "
        "where project_code='SALY-001'"),
    "identity_pending": (
        "select coalesce(jsonb_agg(jsonb_build_object('code',e.code,'status',e.status,"
        "'approval',v.approval_status,'version',v.version_number,'channel',v.channel_code,"
        "'value',v.value_json->'value','usage_rule',v.metadata->'usage_rule') order by e.code),'[]'::jsonb)::text "
        "from saly.identity_elements e join saly.proyecto p on p.id=e.project_id "
        "join saly.identity_versions v on v.element_id=e.id where p.codigo='SALY-001' "
        "and e.code = any(array[" + ",".join("'" + c + "'" for c in PENDING_CODES) + "]) "
        "and v.version_number=(select max(x.version_number) from saly.identity_versions x "
        "where x.element_id=e.id and x.channel_code=v.channel_code and x.audience_code=v.audience_code)"),
    "brand_logo": (
        "select jsonb_build_object('asset_id',b.id,'code',b.code,'version_number',b.version_number,"
        "'filename',b.name,'provider',b.file_provider,'file_id',b.external_file_id,'sha256',b.sha256,"
        "'approval_status',b.approval_status,'approval_reference',b.approval_reference,"
        "'source','saly.brand_assets')::text from saly.brand_assets b "
        "join saly.proyecto p on p.id=b.project_id where p.codigo='SALY-001' "
        "and b.code='logo.primary.transparent' and b.approval_status='APPROVED' "
        "and b.valid_from<=now() and (b.valid_to is null or now()<b.valid_to) "
        "order by b.version_number desc limit 1"),
    "commercial": (
        "select jsonb_build_object("
        "'moments',(select coalesce(jsonb_agg(jsonb_build_object('code',m.moment_code,'level',m.level,'name',m.name,"
        "'purpose',m.purpose,'formats',m.formats,'cta_types',m.cta_types,'tone',m.tone,'main_message',m.main_message,"
        "'definition_status',m.definition_status) order by m.level,m.ordinal),'[]'::jsonb) "
        "from saly.campaign_moments m where m.project_id=p.id),"
        "'tiers',(select coalesce(jsonb_agg(jsonb_build_object('schedule',t.schedule_label,'from',t.amount_from::text,"
        "'to',t.amount_to::text,'commission',t.commission_pen::text,'includes_igv',t.includes_igv) "
        "order by t.schedule_label,t.amount_from),'[]'::jsonb) from saly.commission_tiers t where t.project_id=p.id),"
        "'rules',(select coalesce(jsonb_agg(jsonb_build_object('code',r.rule_code,'kind',r.kind,'statement',r.statement,"
        "'applies_when',r.applies_when,'source',r.source) order by r.rule_code),'[]'::jsonb) "
        "from saly.commercial_rules r where r.project_id=p.id and r.status='ACTIVE'))::text "
        "from saly.proyecto p where p.codigo='SALY-001'"),
    "client_codes": (
        "select coalesce(jsonb_agg(distinct c.client_code order by c.client_code),'[]'::jsonb)::text "
        "from saly.client_companies c join saly.proyecto p on p.id=c.project_id "
        "where p.codigo='SALY-001' and c.state='SEALED'"),
}


def require(ok, code):
    if not ok:
        raise ValueError(code)


def jsonb_text(value):
    """The text form Postgres gives a jsonb value (keys by length, then bytes)."""
    if isinstance(value, dict):
        keys = sorted(value, key=lambda k: (len(k.encode("utf-8")), k.encode("utf-8")))
        return "{" + ", ".join(json.dumps(k, ensure_ascii=False) + ": " + jsonb_text(value[k]) for k in keys) + "}"
    if isinstance(value, list):
        return "[" + ", ".join(jsonb_text(v) for v in value) + "]"
    return json.dumps(value, ensure_ascii=False)


def _digest(value):
    return md5(jsonb_text(value).encode("utf-8")).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def _source(reader, value):
    return {"reader": reader, "jsonb_md5": _digest(value), "value": value}


def _client_facts_ok(client):
    body = {k: v for k, v in client.items() if k != "facts_sha256"}
    return client.get("facts_sha256") == sha256(jsonb_text(body).encode("utf-8")).hexdigest()


def build_snapshot(raw):
    """raw: query name -> jsonb text exactly as psql printed it; clients: code -> text."""
    clients = {code: json.loads(text) for code, text in sorted(raw["clients"].items())}
    snapshot = {
        "schema": SCHEMA, "project_code": PROJECT, "effect_authority": False,
        "extraction": {"method": "READ_ONLY_SQL", "queries": deepcopy(QUERIES)},
        "sources": {
            "company_profile": _source("saly.company_profile_v1", json.loads(raw["company_profile"])),
            "identity_approved": _source("saly.v_identity_current", json.loads(raw["identity_approved"])),
            "identity_pending": _source("saly.identity_elements+identity_versions", json.loads(raw["identity_pending"])),
            "brand_logo": _source("saly.brand_assets", json.loads(raw["brand_logo"])),
            "commercial": _source("saly.campaign_moments+commission_tiers+commercial_rules", json.loads(raw["commercial"])),
            "clients": {code: _source("saly.client_company_v1", value) for code, value in clients.items()},
        },
    }
    for name in ("company_profile", "identity_approved", "identity_pending", "brand_logo", "commercial"):
        require(_digest(snapshot["sources"][name]["value"]) == md5(raw[name].encode("utf-8")).hexdigest(),
                "OFFICIAL_SOURCE_TEXT_DRIFT:" + name)
    for code, text in raw["clients"].items():
        require(_digest(snapshot["sources"]["clients"][code]["value"]) == md5(text.encode("utf-8")).hexdigest(),
                "OFFICIAL_SOURCE_TEXT_DRIFT:client:" + code)
    return validate_snapshot(snapshot)


def validate_snapshot(snapshot):
    """Shape, per-source digests and the rules P5 relies on; returns a private copy."""
    from saly_company_profile_v1 import validate_profile
    require(isinstance(snapshot, dict) and set(snapshot) == {"schema", "project_code", "effect_authority", "extraction", "sources"}
            and snapshot["schema"] == SCHEMA and snapshot["project_code"] == PROJECT
            and snapshot["effect_authority"] is False
            and snapshot["extraction"] == {"method": "READ_ONLY_SQL", "queries": QUERIES}, "OFFICIAL_SOURCES_SHAPE")
    s = snapshot["sources"]
    require(isinstance(s, dict) and set(s) == {"company_profile", "identity_approved", "identity_pending", "brand_logo", "commercial", "clients"},
            "OFFICIAL_SOURCES_KEYS")
    for name in ("company_profile", "identity_approved", "identity_pending", "brand_logo", "commercial"):
        item = s[name]
        require(isinstance(item, dict) and set(item) == {"reader", "jsonb_md5", "value"}
                and item["jsonb_md5"] == _digest(item["value"]), "OFFICIAL_SOURCE_DIGEST:" + name)
    validate_profile(s["company_profile"]["value"])
    require(s["company_profile"]["value"]["project_code"] == PROJECT, "OFFICIAL_PROFILE_PROJECT")
    approved = s["identity_approved"]["value"]
    require(isinstance(approved, list) and approved and all(
        isinstance(r, dict) and set(r) == {"code", "family", "version", "channel", "value"} and r["channel"] == "GLOBAL"
        for r in approved) and len({r["code"] for r in approved}) == len(approved), "OFFICIAL_IDENTITY_ROWS")
    pending = s["identity_pending"]["value"]
    require(isinstance(pending, list) and sorted(r.get("code") for r in pending) == sorted(PENDING_CODES) and all(
        set(r) == {"code", "status", "approval", "version", "channel", "value", "usage_rule"} for r in pending), "OFFICIAL_PENDING_ROWS")
    for r in pending:
        require(r["usage_rule"] is None or (r["code"] in CAMPAIGN_CODES and r["approval"] == "APPROVED"
                and r["status"] == "ACTIVE" and _usage_rule_ok(r["usage_rule"])), "OFFICIAL_USAGE_RULE:" + r["code"])
    logo = s["brand_logo"]["value"]
    require(isinstance(logo, dict) and logo.get("code") == LOGO_CODE and logo.get("approval_status") == "APPROVED",
            "OFFICIAL_LOGO")
    _validate_commercial(s["commercial"]["value"])
    clients = s["clients"]
    require(isinstance(clients, dict), "OFFICIAL_CLIENTS")
    for code, item in clients.items():
        require(isinstance(item, dict) and set(item) == {"reader", "jsonb_md5", "value"}
                and item["jsonb_md5"] == _digest(item["value"]), "OFFICIAL_SOURCE_DIGEST:client:" + code)
        validate_client(item["value"], code)
    return deepcopy(snapshot)


PIECE_KINDS = ("PIEZA_DE_PRECIO", "CONCEPTO_MAS_BARATOS")
COMMERCIAL_KEYS = {"piece_kind", "moment", "claims", "commission_display"}
AMOUNT = re.compile(r"\d{1,8}\.\d{2}")


def _validate_commercial(value):
    require(isinstance(value, dict) and set(value) == {"moments", "tiers", "rules"}
            and all(isinstance(rows, list) and rows for rows in value.values()), "OFFICIAL_COMMERCIAL_SHAPE")
    require(all(set(m) == {"code", "level", "name", "purpose", "formats", "cta_types", "tone", "main_message",
                           "definition_status"} for m in value["moments"])
            and len({m["code"] for m in value["moments"]}) == len(value["moments"]), "OFFICIAL_COMMERCIAL_MOMENTS")
    require(all(set(t) == {"schedule", "from", "to", "commission", "includes_igv"} and t["includes_igv"] is True
                and all(AMOUNT.fullmatch(t[k]) for k in ("from", "to", "commission")) for t in value["tiers"])
            and len({t["schedule"] for t in value["tiers"]}) == 1, "OFFICIAL_COMMERCIAL_TIERS")
    require(all(set(r) == {"code", "kind", "statement", "applies_when", "source"} for r in value["rules"]),
            "OFFICIAL_COMMERCIAL_RULES")


def validate_commercial_context(value):
    require(isinstance(value, dict) and set(value) == COMMERCIAL_KEYS
            and (value["piece_kind"] is None or value["piece_kind"] in PIECE_KINDS)
            and (value["piece_kind"] is not None or value["moment"] is not None)
            and isinstance(value["claims"], list)
            and (value["commission_display"] is None
                 or re.fullmatch(r"desde S/ \d+\.\d{2} incluido IGV", value["commission_display"]) is not None),
            "OFFICIAL_COMMERCIAL_CONTEXT")
    return deepcopy(value)


def commercial_context(snapshot, piece_kind=None, moment=None):
    """Only what this piece may use: the claim and the commission travel in pricing pieces alone."""
    if piece_kind is None and moment is None:
        return None
    require(piece_kind is None or piece_kind in PIECE_KINDS, "OFFICIAL_PIECE_KIND")
    data = snapshot["sources"]["commercial"]["value"]
    row = None
    if moment is not None:
        row = next((m for m in data["moments"] if m["code"] == moment), None)
        require(row is not None, "OFFICIAL_MOMENT_NOT_FOUND")
    applicable = [r for r in data["rules"] if piece_kind in r["applies_when"]]
    # Owner, 22/12/2026: the amount is shown only when the request asks for it, not in "the cheapest" pieces.
    shown = piece_kind == "PIEZA_DE_PRECIO" and any(r["kind"] == "DISPLAY_RULE" for r in applicable)
    lowest = min((t["commission"] for t in data["tiers"]), key=Decimal)
    return validate_commercial_context({
        "piece_kind": piece_kind, "moment": deepcopy(row),
        "claims": [r["statement"] for r in applicable if r["kind"] == "CLAIM"],
        "commission_display": f"desde S/ {lowest} incluido IGV" if shown else None})


CLIENT_KEYS = {"schema", "project_code", "client_code", "data_kind", "is_simulated", "version_label",
               "provenance", "fields", "pending", "effect_authority", "facts_sha256"}


def validate_client(client, code=None):
    require(isinstance(client, dict) and set(client) == CLIENT_KEYS and client["schema"] == "SALY_CLIENT_COMPANY_V1"
            and client["project_code"] == PROJECT and client["effect_authority"] is False
            and (code is None or client["client_code"] == code)
            and client["data_kind"] in ("REAL", "SIMULATED")
            and client["is_simulated"] is (client["data_kind"] == "SIMULATED")
            and client["client_code"].startswith("SIM-") == client["is_simulated"], "OFFICIAL_CLIENT_SHAPE")
    statuses = {i["status"] for items in client["fields"].values() for i in items}
    require(statuses <= ({"SIMULATED"} if client["is_simulated"] else {"SOURCED", "CONFIRMED"}), "OFFICIAL_CLIENT_DATA_KIND")
    require(_client_facts_ok(client), "OFFICIAL_CLIENT_FACTS_HASH")
    return deepcopy(client)


def load(path=None):
    raw = (ROOT / (path or SNAPSHOT_PATH)).read_bytes()
    snapshot = validate_snapshot(json.loads(raw))
    return snapshot, sha256(raw).hexdigest()


def _resolve(code, rows):
    """Follow {ref} links inside the approved rows (same namespace first, then top level)."""
    by_code = {r["code"]: r for r in rows}
    seen = []
    while True:
        require(code in by_code and code not in seen, "OFFICIAL_IDENTITY_REF:" + code)
        seen.append(code)
        value = by_code[code]["value"]
        if isinstance(value, str) and value.startswith("{") and value.endswith("}"):
            ref = value[1:-1]
            namespace = code.rsplit(".semantic.", 1)[0] if ".semantic." in code else ""
            direct = [c for c in ((namespace + "." + ref) if namespace else None, ref) if c and c in by_code]
            options = direct[:1] or [c for c in by_code if c.endswith("." + ref)]
            require(len(options) == 1, "OFFICIAL_IDENTITY_REF:" + ref)
            code = options[0]
            continue
        return value, seen


def _usage_rule_ok(rule):
    return (isinstance(rule, dict) and set(rule) == USAGE_RULE_KEYS
            and all(isinstance(rule[k], str) and rule[k].strip() for k in ("semantic_role", "when_to_use", "scope", "rule_text"))
            and all(isinstance(rule[k], list) and rule[k] and all(isinstance(x, str) and x.strip() for x in rule[k])
                    for k in ("allowed_usage", "blocked_usage", "text_on", "text_over_it", "meaningful_graphic_on", "creative_freedom"))
            and all(type(rule[k]) is int and 0 < rule[k] <= 100 for k in ("max_area_pct", "combined_max_area_pct")))


def _approved_row(row):
    return row["approval"] == "APPROVED" and row["status"] == "ACTIVE"


def campaign_rules(snapshot):
    """Usage rules of the approved campaign colors, read from their own database rows."""
    rules = {}
    for row in snapshot["sources"]["identity_pending"]["value"]:
        role = CAMPAIGN_CODES.get(row["code"])
        if role and _approved_row(row) and row["usage_rule"] is not None:
            rules[role] = {"hex": row["value"]["hex"].upper(), "code": row["code"], **deepcopy(row["usage_rule"])}
    return rules


def palette(snapshot):
    """Every P5 role with its hex, the element chain it came from and whether it is approved."""
    approved = snapshot["sources"]["identity_approved"]["value"]
    pending = {r["code"]: r for r in snapshot["sources"]["identity_pending"]["value"]}
    roles = {}
    for role, code in ROLE_MAP.items():
        if code in pending:
            value = pending[code]["value"]
            require(isinstance(value, dict) and HEX.fullmatch(value.get("hex", "")) is not None, "OFFICIAL_PENDING_COLOR:" + code)
            roles[role] = {"hex": value["hex"].upper(), "path": [code],
                           "status": "APPROVED" if _approved_row(pending[code]) else PENDING}
        else:
            value, path = _resolve(code, approved)
            require(isinstance(value, str) and HEX.fullmatch(value) is not None, "OFFICIAL_COLOR:" + code)
            roles[role] = {"hex": value.upper(), "path": path, "status": "APPROVED"}
    return roles


def typography(snapshot):
    approved = snapshot["sources"]["identity_approved"]["value"]
    family, _ = _resolve(FONT_FAMILY_CODE, approved)
    require(isinstance(family, str) and family.strip(), "OFFICIAL_FONT_FAMILY")
    weights = {r["value"]["weight"] for r in approved
               if r["family"] == "TYPOGRAPHY" and isinstance(r["value"], dict) and "weight" in r["value"]}
    pending = [r for r in snapshot["sources"]["identity_pending"]["value"] if r["code"].endswith(".font.weight.500")]
    pending_weights = {r["value"] for r in pending} - weights
    return {"family": family.split(",")[0].strip(), "family_stack": family,
            "weights": sorted(weights | pending_weights),
            "approved_weights": sorted(weights), "pending_weights": sorted(pending_weights)}


def logo_locator_record(snapshot):
    return deepcopy(snapshot["sources"]["brand_logo"]["value"])


def contextual_identity(readback):
    """Consume the existing R06/R09 readback and candidate policy projection.

    This is a non-effect boundary, not a second resolver or admission authority.
    The carrier passes the exact persisted JSONB bytes and the existing policy
    selector output; the consumer does not look up tokens in the global snapshot.
    """
    r = readback["receipt"]
    output_text, input_text, policy_text = (readback[k] for k in ("output_text", "input_text", "policy_text"))
    output, request, policy = (json.loads(x) for x in (output_text, input_text, policy_text))
    request_context = request["request"]
    scope = readback["projection"]
    require(r["status"] == "COMPLETED" and r["skill_code"] in ("SALY_RESOLVE_IDENTITY_REF", "SOURCE_RESOLUTION_REF")
            and r["parent_execution_id"] == readback["parent_execution_id"] == request["execution_id"]
            and r["input_sha256"] == sha256(input_text.encode()).hexdigest()
            and r["evidence_ref"] == "SKILLRUN:" + r["skill_run_id"] + ":" + sha256(output_text.encode()).hexdigest()
            and output == r["output"] and output["status"] == "COMPLETED"
            and output["manifest_sha256"] == readback["manifest_sha256"]
            and output["generation_authorized"] is False and output["effect_authority"] is False,
            "OFFICIAL_CONTEXT_RECEIPT_MISMATCH")
    require(sha256(policy_text.encode()).hexdigest() == readback["policy_sha256"]
            and policy["effect_authority"] is False
            and policy["project"] == request_context["project"] == PROJECT
            and policy["business"] == "SALY",
            "OFFICIAL_CONTEXT_POLICY_MISMATCH")
    if r["skill_code"] == "SOURCE_RESOLUTION_REF":
        binding = output["source_contract"]
        require(binding == policy["source_contract"]
                and binding["source_ref"] == request_context["source_ref"]
                and binding["business"] == request_context["business"] == policy["business"]
                and binding["provider"] == policy["resolver"]
                and binding["source_policy"]["capability_code"] == "SOURCE_RESOLUTION_POLICY"
                and binding["source_policy"]["authority"] == "SUPABASE_POLICY_AUTHORITY",
                "OFFICIAL_CONTEXT_SOURCE_BINDING_MISMATCH")
    lanes = [x for x in policy["version_bound_scope"] if x["lane"] == "P5"
             and x["receipt"] == r["skill_run_id"] and x["request"] == request_context]
    require(len(lanes) == 1 and any(c["operation_code"] == "EJECUCION_P5_SALY"
            and all(request_context.get(k) == c[k] for k in ("operation_code", "target", "channel", "audience", "medium", "purpose"))
            for c in policy["contexts"]), "OFFICIAL_CONTEXT_SCOPE_MISMATCH")
    rows = {x["element_code"]: x for x in output["resolved"]}
    pinned = {x["code"]: x for x in lanes[0]["scope_review"]}
    selected = {x["code"]: x for x in scope["selected"]}
    require(scope["generation_authorized"] is False and scope["reason"] == "CANDIDATE_NOT_OPERATIONAL"
            and len(rows) == len(output["resolved"]) == len(pinned) == scope["visible"]
            and rows.keys() == pinned.keys()
            and len(selected) == len(scope["selected"])
            and scope["blocked"] == len(rows) - len(selected)
            and all(code in rows and code in pinned
                    and x["version_id"] == rows[code]["version_id"] == pinned[code]["version_id"]
                    and x["scope"] == "CANDIDATE_ONLY"
                    and pinned[code]["decision"] != "PRESERVE_RESTRICTION"
                    and x["use"] in ("P5_COMMON_MEDIA_CANDIDATE", "P5_VISUAL_CTA_CANDIDATE")
                    and all(d in selected for d in pinned[code]["alias_path"])
                    for code, x in selected.items()), "OFFICIAL_CONTEXT_SELECTION_MISMATCH")
    pair = policy["contextual_use"]["cta_pair"]
    pair_codes = {pair["background_code"], pair["text_code"]}
    require(not (pair_codes & selected.keys()) or pair_codes <= selected.keys(),
            "OFFICIAL_CONTEXT_CTA_INCOMPLETE")
    # Resolve only admitted values with the existing alias implementation; no
    # padding from the advertising manifest, pending rows or historical snapshot.
    projected = [{"code": code, "value": rows[code]["value_json"]["value"]}
                 for code in selected]
    colors = {}
    for role, code in ROLE_MAP.items():
        if code in selected:
            value, path = _resolve(code, projected)
            require(isinstance(value, str) and HEX.fullmatch(value) is not None,
                    "OFFICIAL_CONTEXT_COLOR:" + code)
            colors[role] = {"hex": value.upper(), "path": path, "version_id": selected[code]["version_id"]}
    font_family = None
    if FONT_FAMILY_CODE in selected:
        font_family, _ = _resolve(FONT_FAMILY_CODE, projected)
        require(isinstance(font_family, str) and font_family.strip(), "OFFICIAL_CONTEXT_FONT")
    return {"source": "R06_R09_CONTEXTUAL_CANDIDATE", "receipt_ref": r["evidence_ref"],
            "parent_execution_id": r["parent_execution_id"], "manifest_sha256": readback["manifest_sha256"],
            "policy_sha256": readback["policy_sha256"], "context": deepcopy(request_context),
            **({"source_contract": deepcopy(output["source_contract"])} if r["skill_code"] == "SOURCE_RESOLUTION_REF" else {}),
            "visible_codes": sorted(rows), "selected_codes": sorted(selected),
            "colors": colors, "omitted_roles": sorted(set(ROLE_MAP) - set(colors)),
            "font_family": font_family, "resources_verified": False,
            "generation_authorized": False, "effect_authority": False}


def official_identity(identity, snapshot, snapshot_sha256, *, contextual_readback=None):
    """Replace the identity values P5 uses with the official ones; structure keeps its source."""
    if contextual_readback is not None:
        return contextual_identity(contextual_readback)
    roles = palette(snapshot)
    fonts = typography(snapshot)
    result = deepcopy(identity)
    colors = result["colors"]
    for role in list(colors):
        require(role in roles, "OFFICIAL_ROLE_UNMAPPED:" + role)
        colors[role] = roles[role]["hex"]
    require(colors.get("brand") == "#00C853" and colors.get("cta") == "#008200" and colors.get("on_cta") == "#FFFFFF",
            "OFFICIAL_IDENTITY_CORE")
    rules = campaign_rules(snapshot)
    if rules:
        # Approved campaign colors enter with the owner's rules (they travel in identity.campaign_rules
        # to every stage that receives the identity); until then lime keeps its candidate role and
        # coral stays out, as before.
        art = result.get("art_direction")
        require(isinstance(art, dict) and isinstance(art.get("palette_roles"), dict)
                and isinstance(art.get("cta_accent_roles"), list), "OFFICIAL_ART_DIRECTION")
        for role, rule in rules.items():
            colors[role] = rule["hex"]
            art["palette_roles"][role] = {"coral": "campaign.coral_humano", "lime": "campaign.lima_electrico"}[role]
        # The approved rules block both colors in the CTA.
        art["cta_accent_roles"] = [r for r in art["cta_accent_roles"] if r not in rules]
        require(art["cta_accent_roles"], "OFFICIAL_CTA_ACCENT_EMPTY")
        result["campaign_rules"] = {role: {k: v for k, v in rule.items() if k != "code"} for role, rule in rules.items()}
        result["constraints"] = {**result.get("constraints", {}),
                                 "cta_blocked_roles": sorted(rules)}
    result["font_family"] = fonts["family"]
    result["font_weights"] = fonts["weights"]
    result["source"] = SOURCE_LABEL
    result["official_sources"] = {
        "snapshot_sha256": snapshot_sha256,
        "company_profile_md5": snapshot["sources"]["company_profile"]["jsonb_md5"],
        "identity_approved_md5": snapshot["sources"]["identity_approved"]["jsonb_md5"],
        "identity_pending_md5": snapshot["sources"]["identity_pending"]["jsonb_md5"],
        "pending_roles": sorted(r for r in colors if roles[r]["status"] == PENDING),
        "pending_font_weights": fonts["pending_weights"],
        "structure_source": "PINNED_MANIFEST_EXTENSIONS",
        "effect_authority": False,
    }
    return result


def client(snapshot, code):
    clients = snapshot["sources"]["clients"]
    require(code in clients, "OFFICIAL_CLIENT_NOT_FOUND")
    return validate_client(clients[code]["value"], code)


def _psql(sql):
    return subprocess.run(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-c", sql],
                          check=True, capture_output=True, text=True).stdout.rstrip("\n")


def export():
    raw = {name: _psql(sql) for name, sql in QUERIES.items() if name != "client_codes"}
    codes = json.loads(_psql(QUERIES["client_codes"]))
    raw["clients"] = {c: _psql("select saly.client_company_v1('SALY-001','" + c.replace("'", "''") + "')::text")
                      for c in codes}
    return build_snapshot(raw)


def dumps(snapshot):
    return json.dumps(snapshot, ensure_ascii=False, indent=1, sort_keys=True) + "\n"


if __name__ == "__main__":
    # export: print a fresh snapshot; check: exit 1 if the committed snapshot drifted.
    require(len(sys.argv) == 2 and sys.argv[1] in ("export", "check"), "USAGE")
    sys.path.insert(0, str(ROOT / "scripts"))
    fresh = export()
    if sys.argv[1] == "export":
        sys.stdout.write(dumps(fresh))
    else:
        committed, _ = load()
        same = committed == fresh
        print("OFFICIAL_SOURCES_CURRENT" if same else "OFFICIAL_SOURCES_DRIFT")
        sys.exit(0 if same else 1)
