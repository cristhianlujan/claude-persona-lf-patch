"""Homologate existing identity and IMAGE_ASSET catalogue producers in disposable PG17."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from scripts.lf_profile_native_context import (
    declared_saly_identity_source_readback, declared_visual_catalog_source_readback,
    declared_programming_spec_source_readback, declared_document_source_readback)

def identity_definition():
    path = ROOT / "supabase/migrations/20261119012046_lf_saly_creative_identity_v02.sql"
    raw = path.read_bytes()
    assert hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() == "13d39720c8c2ff10d51d761fcf36dd3cdbb34ea5"
    text = raw.decode()
    start = text.index("CREATE FUNCTION saly.resolve_identity(")
    end = text.index("END\n$fn$;", start) + len("END\n$fn$;")
    print(text[start:end])

def manifest_definition():
    path = ROOT / "supabase/migrations/20261003041000_superadmin_source_resolution_capability_projection_v1.sql"
    raw = path.read_bytes()
    assert hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() == "ebcbdbeb51cb9174df2811f5b9776ab2d7995879"
    expression = raw.decode().split("v_manifest := ", 1)[1].split(";", 1)[0].strip()
    print("INSERT INTO pg_temp.multifamily_manifest SELECT " + expression + ";")

def document_bytes(c):
    # The same receipt shape produced by readPrivateBoundDocument is fed to the
    # existing resolved_evidence and D03 in disposable PG17. No real GitHub token.
    source = c["source"]
    scope = {k: source[k] for k in ("execution_id", "resolution_status", "business", "module", "profile_code", "skill_code")}
    catalogue = json.loads(c["readback"])
    ref = catalogue["url"]
    keys = ("repository", "repository_id", "commit", "path", "version", "sha256", "asset_code")
    receipt = {**scope, **{k: source[k] for k in keys}, "resolver_id": "LF_GITHUB_SOURCE_READBACK_V1",
               "source_ref": ref, "effect_authority": False}
    raw = b"fixture document only"
    calls = []
    def reader(execution, locator):
        calls.append((execution, locator))
        return raw if (execution, locator) == (scope["execution_id"], ref) else None
    base = dict(prepared=c["prepared"], binding=c["binding"], output_code=c["output_code"],
                source=source, scope=scope, catalogue=catalogue, provider_receipt=receipt, read_blob=reader)
    positive = declared_document_source_readback(**base)
    assert positive["validation"]["verdict"] == "PASS", positive
    assert calls == [(scope["execution_id"], ref)]
    assert set(positive["producer_readback"]["facts"]) == {"source_repository_binding_valid"}
    assert positive["producer_readback"]["source_readback"]["programming_authorized"] is False
    assert "content" not in positive["producer_readback"]["source_readback"]
    negatives=[]
    for change in [
        {"scope": {**scope, "execution_id": "FOREIGN"}},
        {"scope": {**scope, "resolution_status": "UNRESOLVED"}},
        {"scope": {**scope, "module": "OTHER"}},
        {"source": {**source, "path": "../index.md"}},
        {"source": {**source, "version": "OTHER"}},
        {"source": {**source, "repository_id": 99}},
        {"catalogue": {**catalogue, "estado_operativo": "APROBADO"}},
        {"provider_receipt": {**receipt, "source_ref": "github://foreign/repo"}},
        {"provider_receipt": {**receipt, "execution_id": "FOREIGN"}},
        {"binding": {**c["binding"], "normative_outputs": []}},
        {"read_blob": lambda *_: None},
        {"read_blob": lambda *_: b"altered"},
    ]:
        calls.clear()
        result = declared_document_source_readback(**{**base, **change})
        assert result["validation"]["verdict"] == "FAIL" and result["producer_readback"] is None, result
        assert not result["validation"]["domains_not_run"]
        assert not calls  # Invalid authority never reaches the reader.
        negatives.append(result)
    print(json.dumps(dict(positive=positive, negatives=negatives, provider_ref=ref), separators=(",", ":")))

def pg17():
    c = json.loads(os.environ["LF_MULTIFAMILY_INPUT"])
    source = c["source"]
    assert source["source_revision_required"] == subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    if c["kind"] == "DOCUMENT_BYTES":
        return document_bytes(c)
    visual = c["kind"] == "VISUAL"
    document = c["kind"] == "DOCUMENT"
    func = (declared_programming_spec_source_readback if document else
            declared_visual_catalog_source_readback if visual else declared_saly_identity_source_readback)
    ref = ("supabase://public.v_lf_fuente_operativa/" + source["asset_code"]) if visual or document else "supabase://saly.resolve_identity"
    raw = c["readback"].encode()
    def reader(execution, locator):
        return raw if (execution, locator) == (source["execution_id"], ref) else None
    base = dict(prepared=c["prepared"], binding=c["binding"], output_code=c["output_code"],
                source=source, expected_digest=c["digest"], read_step=reader)
    positive = func(**base)
    assert positive["validation"]["verdict"] == "PASS", positive
    expected = {"source_family_classified", "source_authority_supabase"} if visual or document else {"source_family_classified"}
    assert set(positive["producer_readback"]["facts"]) == expected
    assert positive["producer_readback"]["source_readback"]["scope"] == (
        "PROGRAMMING_SPEC_CANDIDATE_CATALOGUE_ONLY" if document else
        "CATALOGUE_METADATA_ONLY" if visual else "DECLARED_IDENTITY_FAMILY_ONLY")
    if document:
        readback = positive["producer_readback"]["source_readback"]
        assert readback["document_ref"] == f"github://{source['target_repo']}@{source['source_revision_required']}/{source['target_path']}"
        assert readback["bytes_attested"] is False and readback["programming_authorized"] is False
    # No earlier source, receipt or declared family can be substituted.
    cases = [
        {"read_step": lambda *_: None},
        {"expected_digest": "sha256:"+"0"*64},
        {"source": {**source, "execution_id": "FOREIGN"}},
        {"source": {**source, "policy_sha": "0"*64}},
        {"binding": {**c["binding"], "normative_outputs": []}},
    ]
    def mutant(fn):
        obj = json.loads(raw)
        fn(obj)
        data = json.dumps(obj, sort_keys=True).encode()
        return {"read_step": lambda *_, data=data: data,
                "expected_digest": "sha256:"+hashlib.sha256(data).hexdigest()}
    def extra_fact(fact):
        b = json.loads(json.dumps(c["binding"]))
        b["normative_outputs"][0]["fact_resolver_refs"][fact] = "fixture/unauthorized"
        return {"binding": b}
    if document:
        cases += [
            {"source": {**source, "asset_code": "FOREIGN"}},
            {"source": {**source, "target_type": "PERFIL"}},
            {"source": {**source, "source_use": "PROGRAMMING"}},
            {"source": {**source, "target_repo": "foreign/repo"}},
            {"source": {**source, "source_revision_required": "0"*40}},
            {"source": {**source, "target_path": "../INDEX.json"}},
            {"source": {**source, "target_path": "OTHER.json"}},
            mutant(lambda r:r["source_rows"][0].update(url="github://foreign/repo@"+source["source_revision_required"]+"/INDEX.json")),
            mutant(lambda r:r["source_rows"][0].update(estado_operativo="APROBADO")),
            mutant(lambda r:r["source_rows"][0].update(estado_documental="APROBADO")),
            mutant(lambda r:r["source_rows"][0].update(subtipo_activo="OTHER")),
            mutant(lambda r:r["source_rows"].append(dict(r["source_rows"][0]))),
            mutant(lambda r:r["policy_rows"][0]["authority"]["github"].update(requires_supabase_binding=False)),
            extra_fact("source_repository_binding_valid"),
        ]
    elif visual:
        cases += [
            {"source": {**source, "asset_code": "FOREIGN"}},
            {"source": {**source, "target_type": "PERFIL"}},
            {"source": {**source, "source_use": "OPERATIONAL_AUTHORITY"}},
            mutant(lambda r:r["source_rows"][0].update(tipo_activo="PERFIL")),
            mutant(lambda r:r["source_rows"][0].update(estado_operativo="READ_ONLY")),
            mutant(lambda r:r["source_rows"].append(dict(r["source_rows"][0]))),
            mutant(lambda r:r["policy_rows"][0]["authority"]["google_drive"].update(operational_read=True)),
            extra_fact("source_visual_support_valid"),
        ]
    else:
        cases += [
            {"source": {**source, "skill_code": "FOREIGN"}},
            {"source": {**source, "source_contract": {**source["source_contract"], "business": "LF"}}},
            {"source": {**source, "source_context": {**source["source_context"], "channel": "OTHER"}}},
            {"source": {**source, "policy_manifest_sha256": "0"*64}},
            mutant(lambda r:r.update(producer_definition_sha256="0"*64)),
            mutant(lambda r:r["source_context"].update(purpose="OTHER")),
            mutant(lambda r:r["resolved_rows"].clear()),
            mutant(lambda r:r["resolved_rows"].append(dict(r["resolved_rows"][0]))),
            extra_fact("source_authority_supabase"),
        ]
    negatives = [func(**{**base, **d}) for d in cases]
    for n in negatives:
        assert n["validation"]["verdict"] == "FAIL" and n["producer_readback"] is None, n
        assert not n["validation"]["domains_not_run"]
    print(json.dumps(dict(positive=positive, negatives=negatives, provider_ref=ref), separators=(",", ":")))

if __name__ == "__main__":
    if "--identity-definition" in sys.argv:
        identity_definition()
    elif "--manifest-definition" in sys.argv:
        manifest_definition()
    else:
        pg17()
