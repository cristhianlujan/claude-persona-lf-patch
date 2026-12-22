"""SALY company profile: read it from saly.company_profile_v1 and hand it to the chain.

The table is the source. The harness has no database connection, so a run carries a
snapshot exported from the same read function, bound by its hash. No writes here.
"""
from saly_json_copy_v1 import deepcopy
from hashlib import sha256
import json
import re
import subprocess
import sys

SCHEMA = "SALY_COMPANY_PROFILE_V1"
FIELDS = ("QUE_ES", "PRODUCTO", "PUBLICOS", "PROPUESTA_DE_VALOR", "POSICIONAMIENTO",
          "TONO", "AFIRMACIONES_PERMITIDAS", "AFIRMACIONES_PROHIBIDAS")
SOURCES = ("SUPABASE_COMPANY_PROFILE", "PINNED_EXPORT_OFFLINE", "SUPABASE_EXPORT_SNAPSHOT")
KEYS = {"schema", "project_code", "company_name", "version_label", "provenance",
        "fields", "pending", "effect_authority"}
TEXT = re.compile(r"[\x00-\x1f\x7f<>]")


def require(ok, code):
    if not ok:
        raise ValueError(code)


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def _text(value, limit):
    return isinstance(value, str) and 0 < len(value.strip()) <= limit and not TEXT.search(value)


def validate_profile(profile):
    """Shape of the read function's answer; the database guards decide its content."""
    require(isinstance(profile, dict) and set(profile) == KEYS and profile["schema"] == SCHEMA
            and profile["effect_authority"] is False, "COMPANY_PROFILE_SHAPE")
    require(_text(profile["project_code"], 32) and _text(profile["company_name"], 120)
            and re.fullmatch(r"v\d+(\.\d+){0,2}", profile["version_label"] or "") is not None
            and _text(profile["provenance"], 400), "COMPANY_PROFILE_HEADER")
    fields = profile["fields"]
    require(isinstance(fields, dict) and set(fields) <= set(FIELDS), "COMPANY_PROFILE_FIELDS")
    for items in fields.values():
        require(isinstance(items, list) and 0 < len(items) <= 20 and all(
            isinstance(i, dict) and set(i) == {"statement", "status", "source"}
            and i["status"] in ("SOURCED", "CONFIRMED") and _text(i["statement"], 400)
            and _text(i["source"], 200) for i in items), "COMPANY_PROFILE_STATEMENT")
    pending = profile["pending"]
    require(isinstance(pending, list) and all(
        isinstance(p, dict) and set(p) == {"field", "question"} and p["field"] in FIELDS
        and _text(p["question"], 300) for p in pending), "COMPANY_PROFILE_PENDING")
    covered = set(fields) | {p["field"] for p in pending}
    require(covered == set(FIELDS), "COMPANY_PROFILE_FIELD_MISSING")
    return deepcopy(profile)


def company_context(profile, *, source, client=None, commercial=None):
    """What the chain carries: the profile, where it came from and its hash.

    A B2B piece also carries the client company read from saly.client_company_v1; a SIMULATED
    client is invented test data and says so in its own fields.
    """
    profile = validate_profile(profile)
    require(source in SOURCES, "COMPANY_PROFILE_SOURCE")
    context = {"source": source, "profile_sha256": sha256(canonical(profile)).hexdigest(),
               "profile": profile, "effect_authority": False}
    if client is not None:
        from saly_p5_official_sources_v1 import validate_client
        context["client"] = validate_client(client)
    if commercial is not None:
        # Owner decisions read from the commercial tables, only what this piece may use.
        from saly_p5_official_sources_v1 import validate_commercial_context
        context["commercial"] = validate_commercial_context(commercial)
    return context


# Contexts already verified in this process, by fingerprint. A run reads the profile once
# (the order's snapshot) and copy, strategy and art direction reuse that context, so each
# stage only compares against the private verified copy instead of re-validating and
# re-hashing the whole profile. Any change to the context makes the comparison fail and
# the full check runs again; a new sealed version has a new fingerprint.
_VERIFIED = {}
_VERIFIED_MAX = 8


def _fingerprint(context):
    # Profile hash alone without a client; profile and client facts hash with one.
    client, commercial = context.get("client"), context.get("commercial")
    key = str(context.get("profile_sha256"))
    if isinstance(client, dict):
        key += ":" + str(client.get("facts_sha256"))
    if commercial is not None:
        key += "|" + sha256(canonical(commercial)).hexdigest()
    return key


def commercial_figure(context):
    """The only commission amount a piece may show, or None."""
    shown = ((context or {}).get("commercial") or {}).get("commission_display")
    return re.search(r"\d+\.\d{2}", shown).group() if shown else None


def check_context(context):
    known = _VERIFIED.get(_fingerprint(context)) if isinstance(context, dict) else None
    if known is not None and context == known:
        return context
    base = {"source", "profile_sha256", "profile", "effect_authority"}
    require(isinstance(context, dict) and base <= set(context) <= base | {"client", "commercial"}
            and context == company_context(context["profile"], source=context["source"],
                                           client=context.get("client"), commercial=context.get("commercial")),
            "COMPANY_PROFILE_CONTEXT_DRIFT")
    if len(_VERIFIED) >= _VERIFIED_MAX:
        _VERIFIED.pop(next(iter(_VERIFIED)))
    _VERIFIED[_fingerprint(context)] = deepcopy(context)
    return context


def resolve_company_profile(conn, project_code, version_label=None):
    """Read the sealed profile from the table through saly.company_profile_v1 (read only)."""
    with conn.cursor() as cur:
        cur.execute("select saly.company_profile_v1(%s,%s)::text", (project_code, version_label))
        row = cur.fetchone()
    require(row is not None, "COMPANY_PROFILE_NOT_FOUND")
    profile = json.loads(row[0])
    require(profile.get("project_code") == project_code, "COMPANY_PROFILE_PROJECT_DRIFT")
    return company_context(profile, source="SUPABASE_COMPANY_PROFILE")


def export_with_psql(project_code, version_label=None):
    """Same read through psql (PG* environment); used to build a run's snapshot."""
    version = "NULL" if version_label is None else "'" + version_label.replace("'", "''") + "'"
    code = project_code.replace("'", "''")
    out = subprocess.run(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-c",
                          f"select saly.company_profile_v1('{code}',{version})::text"],
                         check=True, capture_output=True, text=True).stdout.strip()
    profile = json.loads(out)
    require(profile.get("project_code") == project_code, "COMPANY_PROFILE_PROJECT_DRIFT")
    return validate_profile(profile)


if __name__ == "__main__":
    # Usage: saly_company_profile_v1.py export SALY-001 [v1]  -> prints the snapshot JSON.
    require(len(sys.argv) in (3, 4) and sys.argv[1] == "export", "USAGE")
    snapshot = export_with_psql(sys.argv[2], sys.argv[3] if len(sys.argv) == 4 else None)
    print(json.dumps(snapshot, ensure_ascii=False, indent=1, sort_keys=True))
