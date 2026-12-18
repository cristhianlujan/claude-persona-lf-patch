"""Deterministic D06 -> D07 order projection. No actuator or effect authority.

The authoritative producer is the existing transition recorder. This projection
retains its full receipt; the admitted D07 carrier independently verifies it.
A projection alone is not a repair receipt, a budget or a terminal decision.
"""
import re
import runpy
from pathlib import Path

def obj(value):
    return value if isinstance(value,dict) else {}

def sha(value):
    return isinstance(value,str) and re.fullmatch(r"[a-f0-9]{64}",value) is not None

def text(value):
    return isinstance(value,str) and bool(value.strip())

def project_ci_repair_order(request,transition):
    r=obj(transition); ci=obj(r.get("d06_ci")); repair=obj(ci.get("repair"))
    if r.get("decision")!="REPAIR" or not ci or ci.get("decision")=="LEGACY":
        return None
    common=runpy.run_path(str(Path(__file__).resolve().parent/"validation_report/validation_report.py"))
    report=common["ValidationReport"](("identity","receipt","normative","source","actions"),
                                      name="d07-ci-repair-order")
    def check(domain,ok,code,action):
        report.check(domain,ok,code,{"action":action})
    check("identity",text(request.get("execution_id")) and text(request.get("step_id"))
          and r.get("execution_id")==request.get("execution_id")
          and r.get("step_id")==request.get("step_id")
          and r.get("event")==request.get("event"),"API_DATA_CONTRACT_D07_CI_ORDER_IDENTITY_MISMATCH",
          "Recover the exact execution, cursor and event from the transition recorder.")
    occ=obj(r.get("occurrence"))
    check("identity",text(occ.get("event_id")) and (not request.get("event_id")
          or request["event_id"]==occ["event_id"]),"API_DATA_CONTRACT_D07_CI_ORDER_OCCURRENCE_MISMATCH",
          "Recover the recorded occurrence; do not mint a new event.")
    check("receipt",sha(r.get("receipt_sha256")) and sha(ci.get("receipt_sha256"))
          and sha(ci.get("package_digest")),"API_DATA_CONTRACT_D07_CI_ORDER_RECEIPT_INVALID",
          "Read back the canonical transition, CI receipt and rule package hashes.")
    check("normative",ci.get("schema_version")=="LF_D06_TRANSITION_CI_V1"
          and ci.get("decision")=="CORREGIR" and ci.get("transition_decision")=="REPAIR"
          and repair.get("next_action")=="D07_CORRECT_SAME_CARRIER"
          and ci.get("legacy_gate_preserved") is True and ci.get("legacy_decision")!="BLOCK"
          and r.get("effect_authority") is False and ci.get("effect_authority") is False
          and repair.get("effect_authority") is False and ci.get("terminal_response_allowed") is False,
          "GOVERNANCE_APPROVAL_D07_CI_ORDER_NORMATIVE_INVALID",
          "Re-read the authorized CORREGIR receipt; never override a legacy BLOCK.")
    run=ci.get("requested_run_id"); subject=ci.get("expected_subject")
    verified=ci.get("source_verified"); source=ci.get("source_refs"); failures=ci.get("read_failures")
    check("source",isinstance(run,str) and re.fullmatch(r"[1-9][0-9]{0,14}",run)
          and (request.get("ci_run_id") is None or str(request["ci_run_id"])==run),
          "API_DATA_CONTRACT_D07_CI_ORDER_SUBJECT_MISMATCH","Recover the same CI run; do not replace its pin.")
    check("source",isinstance(source,list) and all(text(x) for x in source)
          and isinstance(failures,list) and all(isinstance(x,dict) for x in failures)
          and type(verified) is bool and type(ci.get("g05_verified")) is bool
          and (not verified or (ci.get("g05_verified") is True and isinstance(subject,dict)
               and subject.get("run_id")==run and text(ci.get("server_source")))),
          "FRESHNESS_INVALIDATION_D07_CI_ORDER_SOURCE_INVALID",
          "Read the authenticated source, G05 and subject; retain unavailable-reader evidence.")
    actions=repair.get("actions")
    check("actions",isinstance(actions,list) and bool(actions),"API_DATA_CONTRACT_D07_CI_ORDER_ACTIONS_MISSING",
          "Recover all codes and corrective actions from the normative receipt.")
    if isinstance(actions,list):
        for index,item in enumerate(actions):
            check("actions",isinstance(item,dict) and text(item.get("code")) and text(item.get("action")),
                  "API_DATA_CONTRACT_D07_CI_ORDER_ACTION_INVALID","Recover code and action at index "+str(index)+".")
    report.raise_if_failed()
    return {"schema_version":"LF_D07_CI_REPAIR_ORDER_V1","execution_id":r["execution_id"],
            "step_id":r["step_id"],"event":r["event"],"event_id":occ["event_id"],
            "transition_receipt_sha256":r["receipt_sha256"],"ci_receipt_sha256":ci["receipt_sha256"],
            "package_digest":ci["package_digest"],"run_id":run,
            "source":{"kind":ci.get("source_kind"),"server_source":ci.get("server_source"),
                      "source_state":ci.get("source_state"),"source_reason":ci.get("source_reason"),
                      "source_verified":verified,"g05_verified":ci["g05_verified"],
                      "expected_subject":subject,"source_refs":source,"read_failures":failures},
            "actions":actions,"validation_report":ci.get("validation_report"),
            "deadline":ci.get("deadline"),"effect_authority":False}


def lookup_ci_knowledge(receiver, execution_id, step_id, codes, family):
    """Read through the existing EKB view. Never grant repair authority from a hit."""
    import hashlib
    import json
    import subprocess

    if not (isinstance(codes, list) and codes and all(text(c) for c in codes) and text(family)):
        raise ValueError("API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED")
    query = {"codes": sorted(set(codes)), "family": family, "source": "public.lf_error_knowledge",
             "execution_id": execution_id, "step_id": step_id}
    encoded = json.dumps(query, sort_keys=True, separators=(",", ":"))
    try:
        rows = receiver.sql("""
          WITH q AS (SELECT :'diagnostics'::jsonb AS d), matches AS (
            SELECT k.codigo, k.source_ref, k.patron, k.causa_raiz, k.prevencion, k.validacion,
                   k.root_cause_family, k.estado, k.source_context,
                   CASE WHEN (d->'codes') ? k.codigo OR (d->'codes') ? replace(k.codigo,'-','_')
                        THEN 'CODE' WHEN (d->'codes') ? k.patron THEN 'PATTERN'
                        ELSE 'FAMILY' END AS basis
              FROM public.lf_error_knowledge k CROSS JOIN q
             WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO')
               AND nullif(btrim(k.source_ref),'') IS NOT NULL
               AND ((d->'codes') ? k.codigo OR (d->'codes') ? replace(k.codigo,'-','_')
                    OR (d->'codes') ? k.patron OR k.root_cause_family=d->>'family'))
          SELECT coalesce(jsonb_agg(jsonb_build_object(
             'code',codigo,'source_ref',source_ref,'basis',basis,
             'knowledge_sha256',private.lf_sha256_jsonb_v1(to_jsonb(m)),
             'applicability',CASE WHEN basis='FAMILY' THEN 'FAMILY_ONLY_INSUFFICIENT'
                              ELSE 'REQUIRES_CURRENT_JUDGMENT' END)
             ORDER BY basis,codigo,source_ref),'[]'::jsonb) FROM matches m;
        """, execution_id, step_id, diagnostics=encoded)
    except (subprocess.SubprocessError, OSError, RuntimeError, ValueError) as exc:
        raise RuntimeError("DEPENDENCIES_D07_EKB_LOOKUP_FAILED") from exc
    if not isinstance(rows, list) or not all(isinstance(r, dict) and text(r.get("code"))
            and text(r.get("source_ref")) and sha(r.get("knowledge_sha256"))
            and r.get("basis") in ("CODE", "PATTERN", "FAMILY") for r in rows):
        raise RuntimeError("DEPENDENCIES_D07_EKB_LOOKUP_FAILED")
    return {"query": query, "query_sha256": hashlib.sha256(encoded.encode()).hexdigest(),
            "status": "MATCHES" if rows else "NO_MATCH", "results": rows, "effect_authority": False}


def reviewed_solution(receiver, execution_id, step_id, observation, hit):
    """Read a data-only suggestion, never a path, command, executable or grant."""
    import json
    if hit["basis"] not in ("CODE","PATTERN") or not text(observation.get("error_code")):
        return None
    # Recheck the exact projection against concurrent edits. The writer event
    # binds the current row, version, source and originating execution.
    row = receiver.sql("""
      WITH m AS (SELECT k.codigo,k.source_ref,k.patron,k.causa_raiz,k.prevencion,k.validacion,
        k.root_cause_family,k.estado,k.source_context,:'basis'::text AS basis,e.id AS event_id
        FROM public.lf_error_knowledge k JOIN public.lf_eventos e
          ON e.entidad_codigo=k.codigo AND e.entidad_tipo='LF_PIPELINE_EKB'
          AND e.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
          AND e.payload->>'operation_code'='ESCRITURA_BASE_CONOCIMIENTO_LF'
          AND e.payload->>'ekb_id'=k.id::text AND e.payload->>'source_ref'=k.source_ref
          AND e.payload->>'frequency_after'=k.frecuencia::text
          AND e.payload->>'execution_id'=e.created_by_execution_id
        WHERE k.codigo=:'code' AND k.source_ref=:'ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE')
          AND k.root_cause_family=:'family' AND k.patron=:'pattern'
          AND k.evidencia ~ '(?n)^\\[D07:[a-f0-9]{64}\\]$'
          AND octet_length(k.source_context)<=4096)
      SELECT coalesce((SELECT jsonb_build_object('data',source_context,'event_id',event_id)
        FROM m WHERE private.lf_sha256_jsonb_v1(to_jsonb(m)-'event_id')=:'digest'),'{}'::jsonb);
    """,execution_id,step_id,basis=hit["basis"],code=hit["code"],ref=hit["source_ref"],
         family=observation["root_cause_family"],pattern=observation["error_code"],digest=hit["knowledge_sha256"])
    if not row or type(row.get("event_id")) is not int or row["event_id"]<=0:
        return None
    try:
        delta=json.loads(row["data"])
    except (TypeError,ValueError,RecursionError):
        return None
    if (not isinstance(delta,dict) or set(delta)!={"field","value"}
            or not text(delta["field"]) or not text(delta["value"])
            or delta["field"]!=observation.get("field")
            or delta["value"]!=observation.get("expected")
            or "actual" not in observation or observation["actual"]==delta["value"]):
        return None
    return dict(delta,event_id=row["event_id"],knowledge_sha256=hit["knowledge_sha256"])
