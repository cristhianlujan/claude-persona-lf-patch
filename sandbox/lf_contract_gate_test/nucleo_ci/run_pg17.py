#!/usr/bin/env python3
"""Run the actual LF/SALY migrations and 17 autopruebas in a disposable PG17 container."""
import argparse
import base64
import hashlib
import json
import pathlib
import re
import runpy
import subprocess
import sys
import tempfile
import time
import uuid
import f4_conformance

ROOT = pathlib.Path(__file__).resolve().parents[3]
HERE = pathlib.Path(__file__).resolve().parent
MIG = ROOT / "supabase" / "migrations"
CORE_NAME = re.compile(r"^\d{14}_lf_nucleo_.+\.sql$")
CORE_TEXT = re.compile(r"\b(?:nucleo_\w+|lf_nucleo_\w+|lf_puente2?_autotest_v1)\b", re.I)
TESTS = {
    f"{schema}.nucleo_autotest_{name}_v1": expected
    for schema in ("lf_ops", "saly")
    for name, expected in (
        ("puerta", "PUERTA 26/26"),
        ("evaluacion", "EVALUACION 23/23"),
        ("cambio", "CAMBIO 16/16"),
        ("contrato", "CONTRATO 4/4 (12 casos)"),
        ("calculo", "CALCULO 36/36"),
        ("profundidad", "PROFUNDIDAD 13/13"),
        ("alcance_inverso", "ALCANCE_INVERSO 10/10"),
    )
}
TESTS.update({
    "public.lf_nucleo_autotest_conjunto_v1": "CONJUNTO 5/5",
    "lf_ops.lf_puente_autotest_v1": "PUENTE 8/8",
    "lf_ops.lf_puente2_autotest_v1": "PUENTE2 6/6",
})
FIRST = "20261120215000_lf_nucleo_familias_v1.sql"
# Migration suffix -> (case, error code): each runs in its own database with the real function bodies.
ISOLATED_CASES = {
    "_lf_profile_context_family_no_match_v1.sql": ("profile_context_family_no_match_pg17.py", "PROFILE_CONTEXT_FAMILY_NO_MATCH_PG17"),
    "_lf_profile_selector_admission_from_data_v1.sql": ("profile_selector_admission_pg17.py", "PROFILE_SELECTOR_ADMISSION_PG17"),
    "_lf_open_retires_idle_same_target_v1.sql": ("open_retires_idle_pg17.py", "OPEN_RETIRES_IDLE_PG17"),
    "_lf_profile_admitted_evidence_readback_v1.sql": ("profile_admitted_evidence_pg17.py", "PROFILE_ADMITTED_EVIDENCE_PG17"),
    "_lf_harness_brake_ekb_registration_v1.sql": ("ekb_brake_registration_pg17.py", "EKB_BRAKE_REGISTRATION_PG17"),
    "_lf_profile_rule_sources_read_v1.sql": ("profile_rule_sources_pg17.py", "PROFILE_RULE_SOURCES_PG17"),
    "_lf_common_reader_digest_currentness_v1.sql": ("common_reader_digest_pg17.py", "COMMON_READER_DIGEST_PG17"),
    "_lf_ci_migration_parity_snapshot_normalization_v1.sql": ("migration_parity_normalization_pg17.py", "PG05_PARITY_PG17"),
}

# lf_ops comparte motor con saly: solo pueden cambiar las piezas del control, apagado allí. plataforma, ninguna.
OTHER_BUSINESS_SQL = """SELECT md5(string_agg(x, '|' ORDER BY x)) FROM (
 SELECT p.oid::regprocedure::text||md5(p.prosrc) x FROM pg_proc p WHERE p.pronamespace IN ('lf_ops'::regnamespace,'plataforma'::regnamespace)
  AND NOT (p.pronamespace='lf_ops'::regnamespace AND p.proname IN ('nucleo_juicio_registrar_v1','nucleo_regla_evaluar_v1','nucleo_version_publicar_v1','nucleo_autotest_datos_v1',
   'nucleo_perfil_obligatorio_v1','nucleo_aprobacion_perfil_fallas_v1','nucleo_aprobada_por_perfil_v1','nucleo_vigentes_sin_perfil_v1'))
 UNION ALL SELECT table_schema||table_name||column_name||data_type FROM information_schema.columns WHERE table_schema IN ('lf_ops','plataforma')
  AND NOT (table_schema='lf_ops' AND table_name='nucleo_juicios' AND column_name IN ('perfil_aprobador','perfil_ejecucion'))
 UNION ALL SELECT v::text FROM lf_ops.nucleo_regla_versiones v UNION ALL SELECT v::text FROM plataforma.nucleo_regla_versiones v
 UNION ALL SELECT (to_jsonb(v)-'perfil_aprobador'-'perfil_ejecucion')::text FROM lf_ops.nucleo_juicios v UNION ALL SELECT v::text FROM plataforma.nucleo_juicios v) q;"""

def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True)

def pipeline_ekb_packet(path):
    """Data packet for the existing full native EKB replay, not a Núcleo migration."""
    if not path.is_file() or path.suffix != ".sql":
        return False
    body = path.read_text(encoding="utf-8")
    return ("DO $learning$" in body
            and "records jsonb :=" in body
            and "public.lf_write_pipeline_ekb_v1(" in body)


def changed_core(base, head):
    if not base or not head or set(base) == {"0"}:
        raise RuntimeError("NUCLEO_CI_MISSING_BASE_OR_HEAD")
    paths = git("diff", "--name-only", base, head).splitlines()
    relevant = []
    if f4_conformance.needed(ROOT, base, head, paths):
        relevant.append(f4_conformance.MANIFEST)
    for path in paths:
        if (path in (".github/workflows/pase.yml", "sandbox/lf_contract_gate_test/adaptive_harness/pg08_query_observability.sql")
                or path.startswith(str(HERE.relative_to(ROOT)) + "/")):
            relevant.append(path)
        elif path.startswith("supabase/migrations/") and path.endswith(".sql"):
            diff = git("diff", "--unified=0", base, head, "--", path)
            # Include changed code even if a migration has a nonstandard name.
            if (CORE_NAME.fullmatch(pathlib.Path(path).name) or CORE_TEXT.search(diff)
                    or pipeline_ekb_packet(ROOT / path)
                    or path.endswith(("_lf_harness_p5_creator_agent_v1.sql", "_lf_harness_p5_creator_read_evidence_v1.sql", "_lf_harness_p5_creator_admission_v1.sql", "_lf_profile_catalog_policy_v1.sql", "_lf_profile_context_no_match_v1.sql", "_lf_d07_dispatch_claim_exact_v1.sql", "_lf_profile_required_collections_v1.sql",
                                      "_lf_profile_deliverable_not_due_v1.sql", "_lf_profile_dimensions_v1.sql", "_lf_profile_dimensions_pinned_cutover_v1.sql", "_lf_profile_dimensions_step50_gate_v1.sql", "_lf_profile_private_semantic_rejection_v1.sql", "_lf_profile_semantic_retry_v1.sql", "_lf_profile_context_lf_home_document_source_v1.sql", *ISOLATED_CASES))
                    or (re.fullmatch(r"\d{14}_.+", pathlib.Path(path).name) and pathlib.Path(path).name[15:] == "lf_saly_onboarding_errores_funcionales_v1.sql")):
                relevant.append(path)
    return relevant

def run_cmd(args, *, data=None, check=True):
    return subprocess.run(args, input=data, text=True, capture_output=True, check=check, timeout=180)

def psql(container, data, *, check=True, database="postgres"):
    return run_cmd(["docker", "exec", "-i", container, "psql", "-X", "-U", "postgres", "-d", database,
                    "-v", "ON_ERROR_STOP=1", "-At"], data=data, check=check)


def structured_producer_gaps(details):
    """Extract explicit fact obligations from terminal structured detail.

    The fact suffix must match the declared resolver reference. No error-name
    dispatch, free-text guesses, caller-supplied SQL or producer invocation.
    Preserve the rule, version and occurrence; deduplicate identical obligations.
    """
    gaps={}
    def walk(value, rule=None, version=None):
        if isinstance(value,list):
            for child in value:
                walk(child,rule,version)
        elif isinstance(value,dict):
            rule=value.get("rule",value.get("regla",rule))
            version=value.get("version",version)
            ref=value.get("resolver_ref")
            fact=value.get("fact")
            context=value.get("context")
            reason=value.get("reason")
            match=re.fullmatch(r"supabase://([a-z_][a-z_0-9]*)/([a-z_][a-z_0-9]*)#resolved/([A-Za-z_][A-Za-z_0-9]*)",ref) if isinstance(ref,str) else None
            if (match and fact==match[3] and isinstance(context,dict) and context
                and isinstance(reason,str) and reason):
                row={"rule":rule,"version":version,"fact":fact,"resolver_ref":ref,
                     "routine":match[1]+"."+match[2],"context":context,"reason":reason}
                gaps[json.dumps(row,sort_keys=True,ensure_ascii=False)]=row
            for child in value.values():
                if isinstance(child,(dict,list)):
                    walk(child,rule,version)
    walk(details)
    return [gaps[k] for k in sorted(gaps)]


def producer_obligation_readback(container, gaps, sql_runner):
    """Read the existing authority surfaces, never create or execute a producer.

    Replay failure may have rolled back its transaction. Preserve the observed
    failure separately from the post-rollback catalog; absence now does not
    prove absence before the exception. Neither counts nor declarations are
    accreditation, evidence of effect, or authorization to publish.
    """
    def read(query):
        r=sql_runner(container,query,check=False)
        if r.returncode:
            return {"read_error":r.stderr.strip()[:1000]}
        try:
            return json.loads(r.stdout)
        except (TypeError,ValueError):
            return {"read_error":"invalid JSON readback"}
    surfaces=read("""SELECT jsonb_build_object(
      'contracts',to_regclass('public.lf_operation_contracts') IS NOT NULL,
      'resolvers',to_regclass('private.lf_evidence_resolver_registry_v1') IS NOT NULL,
      'receipts',to_regclass('private.lf_evidence_ledger_v1') IS NOT NULL);""")
    if not isinstance(surfaces,dict):
        surfaces={"read_error":"unexpected catalog readback"}
    payload=sql_literal(json.dumps(gaps,sort_keys=True,ensure_ascii=False))+"::jsonb"
    declaration="""SELECT coalesce(jsonb_agg(jsonb_build_object(
       'operation_code',c.operation_code,'contract_code',c.contract_code,
       'status',c.status,'contract_sha',c.contract_sha,
       'resolver_id',c.allowed#>>'{producer_accreditation,resolver_id}',
       'consumer_scope',c.allowed#>>'{producer_accreditation,consumer_operation_scope}',
       'authorized_consumer_required',c.allowed#>'{producer_accreditation,requires_authorized_consumer_scope}',
       'definition_sha256',c.allowed#>>ARRAY['producer_accreditation','fact_resolver_definitions',g->>'resolver_ref']
       ) ORDER BY c.operation_code,c.contract_code),'[]'::jsonb)
       FROM public.lf_operation_contracts c
       WHERE (c.allowed#>'{producer_accreditation,fact_resolver_definitions}') ? (g->>'resolver_ref')"""
    registry="""SELECT coalesce(jsonb_agg(jsonb_build_object('resolver_id',r.resolver_id,
      'active',r.active,'trust_level',r.trust_level,'provider',r.provider)
      ORDER BY r.resolver_id),'[]'::jsonb)
      FROM private.lf_evidence_resolver_registry_v1 r
      WHERE r.resolver_id IN (SELECT d->>'resolver_id' FROM jsonb_array_elements(declarations) d)"""
    receipts="""SELECT coalesce(jsonb_agg(jsonb_build_object('resolver_id',l.resolver_id,
       'execution_id',l.execution_id,'verification_state',l.verification_state,
       'receipt_id',l.receipt_id,'provider_ref',l.provider_ref,'source_head_sha',l.source_head_sha,
       'subject_sha256',l.subject_sha256) ORDER BY l.execution_id,l.subject_sha256),'[]'::jsonb)
       FROM private.lf_evidence_ledger_v1 l
       WHERE l.subject_ref=g->>'resolver_ref'
       AND l.gate_code='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION'
       AND l.receipt_kind='RESOLVER_RECEIPT'
       AND l.receipt_payload#>>'{producer_accreditation,fact_code}'=g->>'fact'
       AND l.receipt_payload#>'{producer_accreditation,context}'=((g->'context')-'operation_code')
       AND l.resolver_id IN (SELECT d->>'resolver_id' FROM jsonb_array_elements(declarations) d)"""
    result=read("""WITH obligations AS (SELECT value AS g FROM jsonb_array_elements("""+payload+""")),
      declared AS (SELECT g,("""+(declaration if surfaces.get("contracts") is True else "SELECT NULL::jsonb")+""") AS declarations,
      (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE p.prokind='f' AND n.nspname||'.'||p.proname=g->>'routine') AS routine_count,
      (SELECT CASE WHEN count(*)=1 THEN min(encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')) END
        FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE p.prokind='f' AND n.nspname||'.'||p.proname=g->>'routine') AS routine_sha256
      FROM obligations)
      SELECT coalesce(jsonb_agg(jsonb_build_object('obligation',g,'routine_count',routine_count,
        'routine_sha256',routine_sha256,
        'declarations',declarations,'registry',("""+(registry if surfaces.get("resolvers") is True else "SELECT NULL::jsonb")+"""),
        'receipt_candidates',("""+(receipts if surfaces.get("receipts") is True else "SELECT NULL::jsonb")+""")
        ) ORDER BY g::text),'[]'::jsonb) FROM declared;""")
    # Per-obligation recovery directions are advisory. In particular, a
    # rollback may remove a declaration introduced in the failed transaction.
    if isinstance(result,list):
        for row in result:
            declarations=row["declarations"]
            active=[c for c in declarations or [] if c["status"]=="ACTIVE_ENFORCEMENT"]
            qualified=[c for c in active if c["definition_sha256"]==row["routine_sha256"]
                       and row["routine_count"]==1 and c["consumer_scope"]=="*"
                       and c["authorized_consumer_required"] is True]
            resolver_ids={c["resolver_id"] for c in qualified}
            registry=[r for r in row["registry"] or [] if r["resolver_id"] in resolver_ids
                      and r["active"] is True and r["trust_level"]=="TRUSTED_PROVIDER_BOUND"]
            receipts=[r for r in row["receipt_candidates"] or []
                      if r["resolver_id"] in {x["resolver_id"] for x in registry}]
            if declarations is None:
                route="READ_EXISTING_PRODUCER_DECLARATION_AUTHORITY"
            elif row["routine_count"]!=1:
                route="RECOVER_EXACT_PRODUCER_DEFINITION"
            elif not declarations:
                route="RESOLVE_PRODUCER_HOMOLOGATION"
            elif len(qualified)!=1:
                route="RECONCILE_EXISTING_PRODUCER_DECLARATION_AND_REVISION"
            elif row["registry"] is None or len(registry)!=1:
                route="RECOVER_REGISTERED_RESOLVER_AUTHORITY"
            elif row["receipt_candidates"] is None:
                route="RECOVER_EXISTING_RECEIPT_AUTHORITY"
            elif not receipts:
                route="REQUEST_ACCREDITATION_FROM_COMPETENT_PRODUCER"
            else:
                route="VALIDATE_EXACT_RECEIPT_AND_APPLICABILITY"
            row["next_action"]=route
            row["authority_sources"]={"declaration":"supabase://public/lf_operation_contracts",
                "resolver":"supabase://private/lf_evidence_resolver_registry_v1",
                "receipt":"supabase://private/lf_evidence_ledger_v1"}
    return {"basis":"POST_TERMINAL_REPLAY_READBACK","surfaces":surfaces,
            "obligations":result,"accreditation_verified":False,"effect_authority":False,
            "next_action":"RESOLVE_EXISTING_PRODUCER_AND_ACCREDITATION_ROUTE",
            "qualification_required":True}


def trace_terminal_replay_failure(container, path, result, *, admitted=None,
                                  source_root=ROOT, sql_runner=psql):
    """Use D07's existing incident entry on a real completed PG17 process.

    This port reads the exact source and isolated catalog. It is not the
    authenticated native repair carrier and cannot reserve an attempt or
    publish. Return unresolved evidence to the existing governed handoff.
    """
    module=runpy.run_path(str(HERE.parent/"adaptive_harness/native_operational_pg17/runner.py"))
    observed=module["observed_process_failure"](result.stderr)
    source=path.read_text(encoding="utf-8")
    artifact=hashlib.sha256(source.encode()).hexdigest()
    source_ref=path.relative_to(source_root).as_posix()
    inc=module["recovery_incident"](mandate="unadmitted:"+git("rev-parse","HEAD").strip(),
          origin="terminal PG17 replay",literal=observed["literal"],artifact_sha256=artifact,
          evidence_ref="pg17://terminal-process/"+hashlib.sha256(result.stderr.encode()).hexdigest(),
          observations={"details":observed["details"],"context":observed["context"],
                        "source_path":source_ref})
    candidates=module["sql_emitter_candidates"](source,observed)
    catalog=sql_runner(container,"SELECT coalesce(jsonb_agg(nspname ORDER BY nspname),'[]'::jsonb) "
                 "FROM pg_namespace WHERE nspname NOT LIKE 'pg_%' AND nspname<>'information_schema';",check=False)
    schemas=set(json.loads(catalog.stdout)) if catalog.returncode==0 else set()
    evidence={}
    producer_gaps=structured_producer_gaps(observed['details'])
    producer_node='obligations:producer_accreditation'
    producer_probe='pg17://producer-accreditation/obligations'
    def catalog_node(ref):
        # Only identifiers from the actual source and schemas from this
        # disposable catalog. No dynamic execution of discovered functions.
        query="""SELECT jsonb_build_object('relations',coalesce((SELECT jsonb_agg(jsonb_build_object(
              'kind',c.relkind,'columns',(SELECT coalesce(jsonb_agg(jsonb_build_object('name',a.attname,
               'type',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull,
               'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum),'[]'::jsonb)
              FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
              WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),
              'view_definition',CASE WHEN c.relkind IN ('v','m') THEN pg_get_viewdef(c.oid,true) END))
             FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
             WHERE n.nspname||'.'||c.relname="""+sql_literal(ref)+"""),'[]'::jsonb),
          'routines',coalesce((SELECT jsonb_agg(jsonb_build_object('signature',pg_get_function_identity_arguments(p.oid),
              'definition',pg_get_functiondef(p.oid)))
             FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
             WHERE n.nspname||'.'||p.proname="""+sql_literal(ref)+""" AND p.prokind IN ('f','p')),'[]'::jsonb));"""
        read=sql_runner(container,query,check=False)
        if read.returncode:
            return {"catalog_error":module["observed_process_failure"](read.stderr)}
        return json.loads(read.stdout)
    def source_dependencies(body):
        return sorted({x for x in re.findall(r"\b[a-z_][a-z_0-9]*\.[a-z_][a-z_0-9]*\b",body,re.I)
                       if x.partition(".")[0] in schemas})
    def inspect(incident,key):
        base={"key":key,"state":"UNKNOWN","dependencies":[],"dependencies_complete":False,
              "evidence_ref":incident["evidence_ref"],"root_cause_verified":False}
        if incident["artifact_sha256"]!=artifact:
            return {**base,"reason":"observation belongs to another source artifact"}
        if key=="incident":
            return {**base,"state":"FAILED","dependencies":(["source:"+str(c["line"]) for c in candidates]
                        + ([producer_node] if producer_gaps else [])),
                    "dependencies_complete":len(candidates)==1,"observations":incident["observations"]}
        if key==producer_node and producer_gaps:
            data=evidence.get(producer_node)
            if data is None:
                return {**base,"source_ref":producer_probe,"obligations":producer_gaps,
                        "reason":"direct obligation readback required"}
            return {**base,"source_ref":producer_probe,
                    "evidence_ref":producer_probe+"#"+hashlib.sha256(json.dumps(data,sort_keys=True).encode()).hexdigest(),
                    "producer_readback":data,
                    "reason":"verify exact producer qualification through competent route; terminal replay may have rolled back"}
        if key.startswith("source:"):
            item=next(c for c in candidates if str(c["line"])==key.partition(":")[2])
            refs=[r for r in item["references"] if r.partition(".")[0] in schemas]
            return {**base,"source_ref":source_ref+"#L"+str(item["line"]),
                    "state":"FAILED" if len(candidates)==1 else "UNKNOWN",
                    "dependencies":["catalog:"+r for r in refs],"localization":item,
                    "dependencies_complete":False}
        ref=key.partition(":")[2]
        if ref not in evidence:
            return {**base,"source_ref":"pg17://catalog/"+ref,
                    "reason":"catalog evidence not yet acquired"}
        data=evidence[ref]
        definitions=[r.get("definition","") for r in data.get("routines",[])]
        definitions += [r.get("view_definition") or "" for r in data.get("relations",[])]
        deps=sorted({r for d in definitions for r in source_dependencies(d) if r!=ref})
        return {**base,"source_ref":"pg17://catalog/"+ref,
                "evidence_ref":"pg17://catalog/"+ref+"#"+hashlib.sha256(json.dumps(data,sort_keys=True).encode()).hexdigest(),
                "catalog":{"relations":data.get("relations",[]),
                           "routine_signatures":[r["signature"] for r in data.get("routines",[])],
                           "catalog_error":data.get("catalog_error")},
                "dependencies":["catalog:"+r for r in deps]}
    class Port:
        # Existing catalog observation resource ceiling; not repair attempts.
        investigation_limit=96
        def inspect(self,incident,key): return inspect(incident,key)
        def evidence_candidates(self,incident,graph):
            if incident["artifact_sha256"]!=artifact:
                return []
            probes=[]
            if (producer_gaps and producer_node not in evidence
                and any(g["node"]==producer_node for g in graph["unresolved"])):
                probes.append({"probe_ref":producer_probe,"basis_ref":incident["evidence_ref"],
                    "node":producer_node,"evidence_class":"DIRECT","cost_rank":0,
                    "available":True,"material":True,"read_only":True})
            for gap in graph["unresolved"]:
                key=gap["node"]
                if not key.startswith("catalog:"):
                    continue
                ref=key.partition(":")[2]
                if ref in evidence or ref.partition(".")[0] not in schemas:
                    continue
                parents=[n for n in graph["nodes"].values() if key in n["dependencies"]]
                direct=next((n for n in parents if n["key"].startswith("source:")),None)
                basis=direct or next(iter(parents),None)
                if basis is None:
                    continue
                probes.append({"probe_ref":"pg17://catalog/"+ref,"basis_ref":basis["evidence_ref"],
                    "node":key,"evidence_class":"DECLARED" if direct else "RELATED",
                    "cost_rank":0,"available":True,"material":True,"read_only":True})
            return probes
        def experiment(self,incident,probe):
            key=probe["node"]
            if (key==producer_node and producer_gaps and key not in evidence
                and incident["artifact_sha256"]==artifact and probe["probe_ref"]==producer_probe
                and len(evidence)<self.investigation_limit):
                evidence[key]=producer_obligation_readback(container,producer_gaps,sql_runner)
                result=inspect(incident,key)
                return {"verified":True,"probe_ref":producer_probe,"evidence_ref":result["evidence_ref"],
                        "read_only":True,"production_write":False,"paid_model_api_calls":0}
            ref=key.partition(":")[2]
            if (incident["artifact_sha256"]!=artifact or ref in evidence or
                probe["probe_ref"]!="pg17://catalog/"+ref or not key.startswith("catalog:") or
                ref.partition(".")[0] not in schemas or len(evidence)>=self.investigation_limit):
                raise RuntimeError("NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
            evidence[ref]=catalog_node(ref)
            result=inspect(incident,key)
            return {"verified":True,"probe_ref":probe["probe_ref"],"evidence_ref":result["evidence_ref"],
                    "read_only":True,"production_write":False,"paid_model_api_calls":0}
        def attempts_readback(self,mandate):
            # A CI process is not admission of the parent D07 mandate.
            return {"verified":False,"mandate":mandate,"reason":"no admitted native recovery carrier in replay"}
        def record(self,record):
            print("LF_RECOVERY_INCIDENT="+json.dumps(record,sort_keys=True,ensure_ascii=False),flush=True)
    # The shared resolver accepts the incident but cannot apply without
    # verified mandate budget and a competent material repair port.
    observer=Port()
    if admitted is not None and callable(getattr(admitted["adapter"],"bind_observer",None)):
        admitted["adapter"].bind_observer(inspect)
        bind=getattr(admitted["adapter"],"bind_investigator",None)
        if callable(bind):
            bind(observer)
    return module["receive_external_incident"](inc,observer=observer,admitted=admitted)


def replay_governed_migration(container,path,migration_sql,*,admitted=None,
                              source_root=ROOT,sql_runner=psql):
    """Run the exact source and forward terminal failure to an admitted port.

    The native owner may supply a runtime factory for an already admitted
    mandate. Ordinary CI without that context remains observation-only.
    A successful repair qualifies a different artifact, not the failing HEAD.
    """
    prepare=getattr(admitted,"prepare_replay",None)
    finish=getattr(admitted,"finish_replay",None)
    if callable(prepare):
        prepare(container,path,migration_sql)
    try:
        result=sql_runner(container,migration_sql,check=False)
        recovery=None
        if result.returncode:
            print(result.stdout + result.stderr,flush=True)
            if migration_sql!=path.read_text(encoding="utf-8"):
                raise RuntimeError("NATIVE_SOURCE_WORKTREE_MISMATCH")
            context=admitted(container,path,result) if callable(admitted) else admitted
            recovery=trace_terminal_replay_failure(container,path,result,admitted=context,
                                                   source_root=source_root,sql_runner=sql_runner)
            if recovery.get("state")=="REVALIDATED":
                print("LF_GOVERNED_MIGRATION_REVALIDATED candidate_only=true original_replay_failed=true",
                      flush=True)
        return result,recovery
    finally:
        if callable(finish):
            finish()


def sql_literal(value):
    return "'" + value.replace("'", "''") + "'"

def r_p2_signed_fixture(extra_count=3):
    """Ephemeral local RSA key; never a GitHub credential or a production pin."""
    def b64(value):
        return base64.urlsafe_b64encode(value).rstrip(b"=").decode("ascii")
    with tempfile.TemporaryDirectory(prefix="lf-r-p2-") as tmp:
        key = str(pathlib.Path(tmp) / "fixture.pem")
        subprocess.run(["openssl","genpkey","-algorithm","RSA","-pkeyopt","rsa_keygen_bits:2048","-out",key],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30)
        modulus = subprocess.check_output(["openssl","rsa","-in",key,"-noout","-modulus"], text=True).strip().split("=",1)[1]
        now = int(time.time())
        claims = {"iss":"https://token.actions.githubusercontent.com",
                  "aud":"lf-profiles-governance-caller-v1",
                  "repository":"cristhianlujan/claude-persona-lf-patch","repository_id":"1244397752",
                  "repository_owner_id":"259964988","actor_id":"259964988","ref":"refs/heads/main",
                  "workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
                  "event_name":"issues","environment":"lf-edge-deploy","workflow_sha":"a"*40,
                  "run_id":"999000001","run_attempt":"1","iat":now,"nbf":now-1,"exp":now+180}
        def sign(material):
            preimage = (b64(json.dumps({"alg":"RS256","kid":"R_P2_ISOLATED_FIXTURE"},separators=(",",":")).encode())+"."+
                        b64(json.dumps(material,separators=(",",":")).encode())).encode()
            signature = subprocess.run(["openssl","dgst","-sha256","-sign",key],input=preimage,capture_output=True,check=True,timeout=10).stdout
            return preimage.decode()+"."+b64(signature)
        tokens = {"valid":sign(claims),"other":sign({**claims,"run_id":"999000002"}),
                  "wrong_owner":sign({**claims,"run_id":"999000003","actor_id":"1"}),
                  "expired":sign({**claims,"run_id":"999000004","exp":now-1}),
                  **{"extra"+str(i):sign({**claims,"run_id":str(999000004+i)}) for i in range(1, extra_count+1)}}
    sql = ("INSERT INTO private.lf_pg01_oidc_jwks_v1(kid,kty,n,e,issuer,source_ref) VALUES "
           "('R_P2_ISOLATED_FIXTURE','RSA',decode("+sql_literal(modulus)+",'hex'),decode('010001','hex'),"
           "'https://token.actions.githubusercontent.com','pg17://ephemeral-test-key');\n")
    return sql+"\n".join("SET LOCAL lf.r_p2_"+k+" = "+sql_literal(v)+";" for k,v in tokens.items())+"\n"


def suite_sql(mutate=False):
    out = ["BEGIN;", "DO $parity$\nBEGIN\n IF EXISTS(SELECT * FROM lf_ops.reglas EXCEPT ALL SELECT * FROM lf_ops.v_reglas_compat_v1 WHERE id IS NOT NULL) OR\n    EXISTS(SELECT * FROM lf_ops.v_reglas_compat_v1 WHERE id IS NOT NULL EXCEPT ALL SELECT * FROM lf_ops.reglas)\n THEN RAISE EXCEPTION 'AM_COEX_LEGACY_PARITY_FAILED'; END IF;\n IF EXISTS(SELECT codigo FROM lf_ops.v_reglas_compat_v1 GROUP BY codigo HAVING count(*)>1)\n THEN RAISE EXCEPTION 'AM_COEX_DUPLICATE_CODE'; END IF;\n RAISE NOTICE 'AM_COEX_LEGACY_PARITY_OK';\nEND $parity$;\n"]
    if mutate:
        # Deliberate real DB mutation of a single test, rolled back when the session exits.
        out.append("CREATE OR REPLACE FUNCTION lf_ops.nucleo_autotest_puerta_v1() RETURNS text LANGUAGE sql AS $$ SELECT 'PUERTA 0/26'::text $$;")
    out.append("DO $gate$ DECLARE got text; BEGIN")
    for f, expected in TESTS.items():
        out.extend([f"got := {f}();", f"IF got IS DISTINCT FROM {sql_literal(expected)} THEN",
                    f"RAISE EXCEPTION 'NUCLEO_CI_BAD_VERDICT {f}: %', got; END IF;",
                    f"RAISE NOTICE 'NUCLEO_CI_OK {f}: %', got;"])
    out.extend(["END $gate$;", "ROLLBACK;"])
    return "\n".join(out) + "\n"

def replay_fact_producer_d03_registry(path):
    """Use the exact PG17 component carrier for the registry-bound D03 DDL.

    The nucleus-only fixture does not own registry qualification or activation.
    Run the complete existing carrier, including phase A and B negatives, before
    continuing the independent nucleus regression. No skipped migration or
    substituted SQL counts as evidence.
    """
    sources = list(MIG.glob("*_lf_component_fact_producer_d03_consume_v1.sql"))
    if sources != [path]:
        raise RuntimeError("FACT_PRODUCER_D03_REPLAY_SOURCE_NOT_UNIQUE")
    source_sha = hashlib.sha256(path.read_bytes()).hexdigest()
    with tempfile.TemporaryDirectory(prefix="lf-component-registry-pg17-") as tmp:
        run_cmd(["npm", "install", "--prefix", tmp, "--no-audit", "--no-fund",
                 "@electric-sql/pglite@0.3.16"])
        result = run_cmd([
            "node", str(ROOT / "supabase/tests/lf_evaluator_independent_revision_pg17.mjs"),
            str(pathlib.Path(tmp) / "node_modules/@electric-sql/pglite/dist"),
            str(ROOT / "supabase/tests/fixtures/lf_evaluator_creator_fixture_v1.json"),
        ], check=False)
    print(result.stdout + result.stderr, flush=True)
    prefix = "LF_FACT_PRODUCER_SUCCESSION_PG17_PASS "
    markers = [line[len(prefix):] for line in result.stdout.splitlines() if line.startswith(prefix)]
    expected = {
        "registration_without_activation_preserves_d03",
        "unqualified_or_wrong_digest_denied", "qualified_base_exact_parity",
        "accredited_base_before_governed_d03_cutover",
        "compatible_successor_additive_coverage", "unknown_remains_null",
        "incompatible_disposition_rejected", "d03_existing_occurrence_identity_preserved",
        "major_incompatible_line_coexists", "forward_restoration_preserves_d03_and_registry_history",
    }
    if result.returncode or len(markers) != 1 or "PASS PG17" not in result.stdout:
        raise RuntimeError("FACT_PRODUCER_D03_REGISTRY_PG17_FAILED")
    cases = json.loads(markers[0])
    if len(cases) != len(expected) or set(cases) != expected:
        raise RuntimeError("FACT_PRODUCER_D03_REGISTRY_CASES_INCOMPLETE")
    if hashlib.sha256(path.read_bytes()).hexdigest() != source_sha:
        raise RuntimeError("FACT_PRODUCER_D03_REPLAY_SOURCE_DRIFT")
    print("NUCLEO_CI_COMPONENT_REGISTRY_EXACT_PG17_PASS sha256=" + source_sha, flush=True)


def skill_scope_sql(path):
    fixture, cases = (HERE / "skill_scope_pg17.sql").read_text().split("-- CANDIDATE")
    policy = ""
    policy_cases = ""
    if path.name.endswith("_lf_profile_catalog_policy_v1.sql"):
        change = path.read_text()
        policy_cases, screen = (HERE / "catalog_policy_pg17.sql").read_text().split("-- SCREEN NO MATCH")
        path, = MIG.glob("*_lf_profile_skill_scope_v1.sql")
        policy = (change.replace("COMMIT;", "ROLLBACK;") + """
DO $rollback$
BEGIN
 IF EXISTS (SELECT FROM lf_skill_selector_policy_v1 WHERE applicability_contract ? 'context_catalog')
 OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='public.lf_profile_execution_context_admission_v1(text)'::regprocedure)
     IS DISTINCT FROM '2c2a56f621e1aa3cb1900bc972db30b9e990b02d504f8a983ba9ad417733cc43' THEN
   RAISE EXCEPTION 'Restore the original policy and context reader';
 END IF;
END $rollback$;
""" + change)
        screen_change, = MIG.glob("*_lf_profile_context_no_match_v1.sql")
        # Run both sides after the shared step-40 fixture, in its rollback transaction.
        patch = screen_change.read_text().strip().removeprefix("BEGIN;").removesuffix("COMMIT;")
        probes = screen.replace("@patched@", "false") + patch + screen.replace("@patched@", "true")
        cases = cases.replace("DO $bridge$", probes + "DO $bridge$", 1)
    # Reuse the published recorder, D06 decision and D07 test port.
    failure, = MIG.glob("*_lf_d06_step_failure_v1.sql")
    source = failure.read_text()
    setup, ports = (HERE / "step_failure_pg17.sql").read_text().split("-- SOURCE")
    decision = source.split("-- BEGIN RECORDER FAILURE")[1].split("-- END RECORDER FAILURE")[0]
    ports = ports.split("DO $test$")[0].replace("-- DECISION", decision)
    compat, = MIG.glob("*_lf_profile_revision_compatibility_v1.sql")
    start = "CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_prepare_v1("
    bridge = start + "$function$".join(compat.read_text().split(start, 1)[1].split("$function$")[:2]) + "$function$;"
    deadline, = MIG.glob("*_lf_harness_deadline_cause_control_v1.sql")
    judge = "CREATE FUNCTION private.lf_harness_deadline_judge_v1("
    cases = cases.replace("SELECT 1 AS skill_scope_pass;", policy_cases + "SELECT 1 AS skill_scope_pass;")
    cases = cases.replace("-- DEADLINE", judge + deadline.read_text().split(judge, 1)[1].split("END $function$;", 1)[0] + "END $function$;")
    return (setup + (HERE / "step_failure_preimages_pg17.sql").read_text() + "COMMIT;"
            + source + "BEGIN;" + bridge + ports + fixture + (HERE / "skill_scope_sources_pg17.sql").read_text() + "COMMIT;"
            + path.read_text().replace("COMMIT;", "ROLLBACK;") + "SELECT verify_scope_rollback();"
            + path.read_text() + policy + cases)


def load_published_discovery(name, db):
    # Execute the published discovery implementation, not a mock selector.
    need, = MIG.glob("*_lf_capability_interface_need_v1.sql")
    source = need.read_text()
    start = source.index("CREATE FUNCTION private.lf_capability_interface_need_valid_v1(")
    stop = source.index("CREATE OR REPLACE FUNCTION public.lf_component_readback_v1(", start)
    selector = source[start:stop]
    # The isolated fixture needs definitions only, not production role grants.
    selector = re.sub(r"REVOKE ALL ON FUNCTION[^;]+;", "", selector)
    selector = selector.replace(
        "|| CASE WHEN o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'",
        "|| CASE WHEN q.need IS NULL AND o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'")
    psql(name, selector, database=db)
    psql(name, "DO $guard$BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure) IS DISTINCT FROM 'ff79c67d1c992d8ac4cd3eb66c2693a9' THEN RAISE EXCEPTION 'DISCOVERY_FIXTURE_SOURCE_DRIFT'; END IF; END$guard$;", database=db)


def deliverable_not_due_sql():
    """Paso 70 y devolución al orquestador, reconstruidos con sus migraciones publicadas."""
    def source(suffix):
        path, = MIG.glob("*" + suffix)
        return path.read_text(encoding="utf-8")

    def function(prefix, fn):
        path, = MIG.glob(prefix + "_*.sql")
        return re.search(rf"(?is)create (?:or replace )?function (?:public|private)[.]{fn}[(].*?as ([$]\w*[$]).*?\1;",
                         path.read_text(encoding="utf-8")).group()

    def body(text):
        return re.sub(r"(?m)^(BEGIN|COMMIT);$", "", text)

    judge = source("_lf_profile_same_context_judge_v1.sql")
    published = [function(*item) for item in (
        ("20260921062500", "lf_profile_execution_trust_validation_v1"),
        ("20261118214500", "lf_ig_step70_functional_train_auto_v1"),
        ("20261207131000", "lf_j18_scope_requested_v1"),
        ("20261206070900", "lf_profile_evidence_bound_v1"))]
    published.append("CREATE OR REPLACE FUNCTION" + judge.split("CREATE OR REPLACE FUNCTION", 1)[1].rsplit("COMMIT;", 1)[0])
    # Cada migración publicó en su propia transacción; aquí comparten una y now() no avanza.
    age = "\nUPDATE plataforma.config_global SET valid_from=valid_from-interval '1 minute';"
    published += [body(source(suffix)) + age for suffix in (
        "_lf_profile_required_collections_v1.sql", "_lf_f10_profile_deliverables_v1.sql",
        "_lf_f10_quality_ui_lf_references_v2.sql", "_lf_f10_reference_business_scope_v1.sql")]
    # La migración nueva comprueba la huella de este clasificador reconstruido.
    router = function("20261025014719", "lf_profile_result_router_return_classify_v1")
    for prefix, old, new in (("20261026180000", "old", "new"), ("20261026180500", "old", "new"),
                             ("20261105173313", "lf3665_old_0", "lf3665_new_0"), ("20261115010000", "old", "new")):
        path, = MIG.glob(prefix + "_*.sql")
        text = path.read_text(encoding="utf-8")
        router = router.replace(text.split(f"${old}$")[1], text.split(f"${new}$")[1])
    # 20261116001500 cambió el código literal del reparador por su resolutor.
    published.append(router.replace("p_profile_code<>'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'",
                                    "p_profile_code<>public.lf_router_repair_profile_code_v1()"))
    prelude = (HERE / "profile_judge_pg17.sql").read_text(encoding="utf-8").split("-- FUNCTIONS")[0]
    test = (HERE / "deliverable_not_due_pg17.sql").read_text(encoding="utf-8")
    return "\n".join([prelude, *published, test.replace(
        "-- MIGRATION", body(source("_lf_profile_deliverable_not_due_v1.sql")))])


def profile_dimensions_sql(first, last):
    """La migración de dimensiones con las funciones que existen en cada base de prueba."""
    path, = MIG.glob("*_lf_profile_dimensions_v1.sql")
    text = path.read_text(encoding="utf-8")
    head, *patches = re.split(r"(?m)^(?=  -- [123]\. Paso|  -- [123]\. Una)", text)
    patches[-1], tail = patches[-1].split("\n ) x(sig,md5,edits)", 1)
    return head + "".join(patches[first - 1:last]).rstrip().rstrip(",") + "\n ) x(sig,md5,edits)" + tail


def profile_dimensions_step70_sql():
    """Continúa la prueba del paso 70 dentro de su misma transacción."""
    setup, cases = (HERE / "profile_dimensions_step70_pg17.sql").read_text(encoding="utf-8").split("-- CANDIDATE")
    candidate = re.sub(r"(?m)^(BEGIN|COMMIT);$", "", profile_dimensions_sql(3, 3))
    ordinary, reconciliation = cases.split("-- RECONCILIATION")
    cutover, = MIG.glob("*_lf_profile_dimensions_pinned_cutover_v1.sql")
    reconciled = re.sub(r"(?m)^(BEGIN|COMMIT);$", "", cutover.read_text(encoding="utf-8"))
    early, = MIG.glob("*_lf_profile_dimensions_step50_gate_v1.sql")
    early_sql = re.sub(r"(?m)^(BEGIN|COMMIT);$", "", early.read_text(encoding="utf-8"))
    return deliverable_not_due_sql().rsplit("ROLLBACK;", 1)[0] + setup + candidate + ordinary + reconciled + reconciliation.replace("-- EARLY_MIGRATION", early_sql)


def replay_paths(relevant):
    paths = {p.name: p for p in MIG.glob("*.sql") if CORE_NAME.fullmatch(p.name)}
    # This EKB transition updates an existing finding. Replay its real source
    # migration and resolution in order so the isolated catalog is reproducible.
    am_ekb = re.compile(r"^\d{14}_lf_ekb_nucleo_am_(?:checkout_coexistencia_20261121_v1|coexistencia_revision_v1|revision_resuelta_20261121_v1)\.sql$")
    paths.update({p.name: p for p in MIG.glob("*.sql") if am_ekb.fullmatch(p.name)})
    if FIRST not in paths:
        raise RuntimeError("NUCLEO_CI_MISSING_FIRST_MIGRATION")
    for name in relevant:
        if name.startswith("supabase/migrations/"):
            path = ROOT / name
            if not path.is_file():
                raise RuntimeError(f"NUCLEO_CI_REMOVED_MIGRATION {name}")
            if path.name.endswith("_lf_profile_context_no_match_v1.sql"):
                continue  # Replayed on the published catalog policy below.
            if path.name.endswith("_lf_d07_ekb_order_v1.sql"):  # isolated replay before bootstrap
                continue
            paths[path.name] = path
    if any(p.endswith(('_lf_profile_catalog_policy_v1.sql', '_lf_profile_context_no_match_v1.sql', '/catalog_policy_pg17.sql')) for p in relevant):
        candidate, = MIG.glob('*_lf_profile_catalog_policy_v1.sql')
        paths[candidate.name] = candidate
    elif any(p.endswith(('_lf_profile_skill_scope_v1.sql','/skill_scope_pg17.sql','/skill_scope_sources_pg17.sql')) for p in relevant):
        candidate, = MIG.glob('*_lf_profile_skill_scope_v1.sql')
        paths[candidate.name] = candidate
    if any(p.endswith(("/profile_business_context_pg17.sql", "/profile_business_modules_pg17.sql",
                       "_lf_profile_business_modules_v1.sql", "/profile_registered_subjects_pg17.sql",
                       "_lf_profile_registered_subjects_v1.sql", "_lf_profile_dimensions_v1.sql",
                       "/profile_dimensions_context_pg17.sql")) for p in relevant):
        candidate, = MIG.glob("*_lf_profile_business_context_v1.sql")
        paths[candidate.name] = candidate
    # Step 45 consumes the existing typed, business, and catalog contracts.
    # Re-run those published cases; do not replicate their fixtures.
    if any(p.endswith(("_lf_profile_context_family_no_match_v1.sql",
                       "/profile_context_family_no_match_pg17.py",
                       "/profile_context_family_no_match_pg17.sql")) for p in relevant):
        for suffix in ("_lf_profile_catalog_policy_v1.sql",
                       "_lf_profile_typed_context_v1.sql",
                       "_lf_profile_business_context_v1.sql",
                       "_lf_profile_context_family_no_match_v1.sql"):
            candidate, = MIG.glob("*" + suffix)
            paths[candidate.name] = candidate
    for suffix, (case_file, _) in ISOLATED_CASES.items():
        if any(p.endswith("/" + case_file) for p in relevant):
            candidate, = MIG.glob("*" + suffix)
            paths[candidate.name] = candidate
    if any(p.endswith("/saly_ad_piece_context_pg17.sql") for p in relevant):
        candidate, = MIG.glob("*_lf_saly_ad_piece_context_v1.sql")
        paths[candidate.name] = candidate
    # D07c.3 projection regression consumes the exact published P3b
    # transition. Replay the source even when only the test/consumer changes.
    if any(path.endswith(("_lf_d07_ekb_order_v1.sql", "/d07_ekb_pg17.sql", "/d07_return_pg17.py", "/d06_p3b_transition_pg17.sql", "_lf_d06_live_validation_v1.sql",
                          "/d06_live_pg17.py", "/d06_live_validation_pg17.sql",
                          "_lf_front_a2_ekb_verified_findings_v1.sql")) for path in relevant) or any(
            pipeline_ekb_packet(p) for p in paths.values()):
        sources=list(MIG.glob("*_lf_d06_package_enforcement_v1.sql"))
        if len(sources)!=1:
            raise RuntimeError("D07_CI_ORDER_PREDECESSOR_NOT_UNIQUE: recover exact P3b source.")
        paths[sources[0].name]=sources[0]
    if any(path.endswith(("/d06_live_pg17.py", "/d06_live_validation_pg17.sql")) for path in relevant):
        source, = MIG.glob("*_lf_d06_live_validation_v1.sql")
        paths[source.name] = source
    if any(path.endswith(("_lf_d06_required_skill_v1.sql", "_lf_profile_private_semantic_rejection_v1.sql", "_lf_profile_semantic_retry_v1.sql", "/d06_required_skill_pg17.py", "/d06_required_skill_pg17.sql")) for path in relevant):
        for suffix in ("_lf_d07_recorded_step_recovery_v1.sql", "_lf_d06_required_skill_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    if any(path.endswith(("_lf_d06_child_operations_closed_v1.sql", "/d06_child_operation_pg17.py", "/d06_child_operation_pg17.sql")) for path in relevant):
        for suffix in ("_lf_d07_recorded_step_recovery_v1.sql", "_lf_d06_required_skill_v1.sql", "_lf_d06_child_operations_closed_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    # Pair the isolated failure port with the existing real claim/return campaign.
    recorded_replay = any(path.endswith(("_lf_d07_recorded_step_recovery_v1.sql",
                                         "_lf_profile_skill_scope_v1.sql")) for path in paths)
    if recorded_replay:
        recovery, = MIG.glob("*_lf_d07_recorded_step_recovery_v1.sql")
        paths[recovery.name] = recovery
    occurrence_replay = any(path.endswith(("_lf_d06_recorder_occurrence_v1.sql", "/d06_recorder_shadow_pg17.py")) for path in relevant)
    if occurrence_replay:
        source, = MIG.glob("*_lf_d06_recorder_occurrence_v1.sql")
        paths[source.name] = source
    recorder_shadow_replay = occurrence_replay or recorded_replay or any(path.endswith(("_lf_d06_recorder_shadow_v1.sql", "/d06_recorder_shadow_pg17.py", "/d06_recorder_shadow_pg17.sql")) for path in relevant)
    if recorder_shadow_replay:
        for suffix in ("_lf_d06_package_enforcement_v1.sql", "_lf_d07_ci_learning_v1.sql",
                       "_lf_d06_live_validation_v1.sql", "_lf_d06_recorder_shadow_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    exact_claim_replay = recorded_replay or any(path.endswith("_lf_d07_dispatch_claim_exact_v1.sql") for path in relevant)
    if recorded_replay:
        source, = MIG.glob("*_lf_d07_dispatch_claim_exact_v1.sql")
        paths[source.name]=source
    if exact_claim_replay:
        for suffix in ("_lf_d06_package_enforcement_v1.sql","_lf_d07_ci_learning_v1.sql","_lf_d06_live_validation_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name]=source
    terminal_claim_replay = any(path.endswith(("_lf_harness_dispatch_terminal_reconciliation_v1.sql", "/c2a_claim_pg17.py")) for path in relevant)
    if any(path.endswith(("_lf_profile_required_collections_v1.sql", "_lf_profile_same_context_judge_v1.sql", "/profile_judge_pg17.sql")) for path in relevant):
        for suffix in ("_lf_d06_package_enforcement_v1.sql", "_lf_d07_ci_learning_v1.sql",
                       "_lf_d06_live_validation_v1.sql", "_lf_profile_same_context_judge_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    if terminal_claim_replay:
        for suffix in ("_lf_d06_package_enforcement_v1.sql", "_lf_d07_ci_learning_v1.sql",
                       "_lf_d06_live_validation_v1.sql", "_lf_harness_dispatch_terminal_reconciliation_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    wait_age_replay = any(path.endswith(("_lf_d06_ci_wait_age_producer_v1.sql", "/d06_ci_wait_age_pg17.py", "/d06_ci_wait_age_pg17.sql", "/r_p2c_wait_age.json")) for path in relevant)
    if wait_age_replay:
        for suffix in ("_lf_d06_package_enforcement_v1.sql", "_lf_d06_live_validation_v1.sql", "_lf_d06_ci_wait_age_producer_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    # P5a is published: qualify its replay as the predecessor of the wait-age candidate.
    receiver_replay = any(path.endswith(("_lf_harness_p5_creator_read_evidence_v1.sql", "_lf_harness_p5_creator_admission_v1.sql", "_lf_harness_agent_receiver_v1.sql", "/p5_receiver_pg17.py", "/p5_receiver_pg17.sql", "/p5_predecessor_pg17.sql")) for path in relevant)
    if any(path.endswith("_lf_harness_p5_creator_agent_v1.sql") for path in relevant):
        source, = MIG.glob("*_lf_harness_p5_creator_read_evidence_v1.sql")
        paths[source.name] = source
        receiver_replay = True
    if any(p.name.endswith("_lf_harness_p5_creator_read_evidence_v1.sql") for p in paths.values()):
        source, = MIG.glob("*_lf_harness_p5_creator_admission_v1.sql")
        paths[source.name] = source
    if receiver_replay:
        source, = MIG.glob("*_lf_harness_agent_receiver_v1.sql")
        paths[source.name] = source
    if receiver_replay or wait_age_replay or any(path.endswith(("_lf_harness_agent_component_v1.sql", "/p5_agent_pg17.py", "/p5_agent_pg17.sql")) for path in relevant):
        for suffix in ("_lf_d06_package_enforcement_v1.sql", "_lf_d07_ci_learning_v1.sql",
                       "_lf_d06_live_validation_v1.sql", "_lf_harness_agent_component_v1.sql"):
            source, = MIG.glob("*" + suffix)
            paths[source.name] = source
    # The occurrence adapter is a successor to the existing private consumer.
    # Replay both exact sources together for its focused and legacy fixture checks.
    direct_suffixes = ("_lf_normative_direct_consumption_v1.sql", "_lf_normative_harness_occurrence_adapter_v1.sql")
    if any(name.endswith(direct_suffixes) for name in paths):
        for suffix in direct_suffixes:
            sources = [p for p in MIG.glob("*" + suffix)]
            if len(sources) != 1:
                raise RuntimeError("NORMATIVE_OCCURRENCE_PREDECESSOR_NOT_UNIQUE " + suffix)
            paths[sources[0].name] = sources[0]
    # Replay actual SALY nucleus history and configuration seed/delta sources
    # in migration order. No module allowlists or timestamp-specific dependencies.
    saly_nucleus = re.compile(r"^\d{14}_lf_saly_nucleo_.+\.sql$")
    saly_config = re.compile(r"^\d{14}_lf_saly_.+_config_(?:inicial|delta\d+)_v\d+\.sql$")
    if any(saly_nucleus.fullmatch(name) or saly_config.fullmatch(name) for name in paths):
        sources = [p for p in MIG.glob("*.sql") if saly_nucleus.fullmatch(p.name) or saly_config.fullmatch(p.name)]
        suffixes = [p.name[15:] for p in sources]
        if len(suffixes) != len(set(suffixes)):
            raise RuntimeError("SALY_NUCLEO_PG17_DUPLICATE_SOURCE_SUFFIX")
        paths.update({p.name: p for p in sources})
    # SALY Motor de Abonos D-41 uses the actual existing node migration as
    # a replay predecessor, not a fabricated PG17 fixture or a new node.
    mab_suffix = "lf_saly_motor_abonos_nodo_modulo_v1.sql"
    if any(re.fullmatch(r"\d{14}_lf_saly_nucleo_motor_abonos_.+\.sql", name) for name in paths):
        predecessors = [p for p in MIG.glob("*.sql") if re.fullmatch(r"\d{14}_.+", p.name) and p.name[15:] == mab_suffix]
        if len(predecessors) != 1:
            raise RuntimeError("SALY_MAB_NODE_PREDECESSOR_NOT_UNIQUE " + str(len(predecessors)))
        paths[predecessors[0].name] = predecessors[0]
    # Adaptive Harness lifecycle extensions replay on top of the actual base lifecycle migration.
    if any(re.fullmatch(r"\d{14}_lf_harness_lifecycle_(?!generic_v1\.sql).+\.sql", name) for name in paths):
        base = [p for p in MIG.glob("*.sql") if re.fullmatch(r"\d{14}_lf_harness_lifecycle_generic_v1\.sql", p.name)]
        if len(base) != 1:
            raise RuntimeError("HARNESS_LIFECYCLE_BASE_PREDECESSOR_NOT_UNIQUE " + str(len(base)))
        paths[base[0].name] = base[0]
    return [paths[name] for name in sorted(paths)]

def hydrate_normative_producer_replay_dependencies(container, *, materializer_predecessor=None):
    """Provision exact published schema/source slices for cross-module replay.
    Disposable PG17 only. No fabricated producer facts, judgments or receipts.
    Missing/ambiguous sources fail closed; the migration runs unchanged.
    """
    def source(suffix):
        matches = list(MIG.glob("*_" + suffix + ".sql"))
        if len(matches) != 1:
            raise RuntimeError("NORMATIVE_PRODUCER_REPLAY_SOURCE_NOT_UNIQUE " + suffix)
        return matches[0].read_text(encoding="utf-8")

    def segment(body, first, last):
        if body.count(first) != 1 or body.count(last) != 1:
            raise RuntimeError("NORMATIVE_PRODUCER_REPLAY_SOURCE_ANCHOR " + first)
        start, end = body.index(first), body.index(last)
        if end <= start:
            raise RuntimeError("NORMATIVE_PRODUCER_REPLAY_SOURCE_ORDER " + first)
        return body[start:end]

    def relation_missing(name):
        return psql(container, "SELECT to_regclass(" + sql_literal(name) + ") IS NULL;").stdout.strip() == "t"

    def function_missing(signature):
        return psql(container, "SELECT to_regprocedure(" + sql_literal(signature) + ") IS NULL;").stdout.strip() == "t"

    psql(container, "CREATE SCHEMA IF NOT EXISTS private;")
    harness = source("lf_harness_lifecycle_generic_v1")
    transitions = source("lf_harness_lifecycle_normative_consumption_v1")
    receipt = source("lf_harness_transition_receipt_binding_v1")
    ledger = source("lf_evidence_ledger_v1")
    if relation_missing("public.lf_operation_execution"):
        schema = (HERE.parent / "adaptive_harness/native_operational_pg17/schema.sql").read_text(encoding="utf-8")
        definitions = re.findall(r'CREATE TABLE "public"\."lf_operation_execution" \([\s\S]*?\n\);', schema)
        keys = [line for line in schema.splitlines() if line.startswith('ALTER TABLE "public"."lf_operation_execution" ADD CONSTRAINT "lf_operation_execution_pkey" ')]
        if len(definitions) != 1 or len(keys) != 1:
            raise RuntimeError("NORMATIVE_PRODUCER_REPLAY_EXECUTION_SCHEMA_UNRESOLVED")
        psql(container, definitions[0] + "\n" + keys[0])
    if relation_missing("private.lf_lifecycle_stages_v1"):
        psql(container, segment(harness, "CREATE TABLE private.lf_lifecycle_stages_v1(", "-- 2. Step -> stage"))
    if relation_missing("private.lf_execution_pins_v1"):
        psql(container, segment(harness, "CREATE TABLE private.lf_execution_pins_v1(", "-- 4. Dispatch queue"))
    if relation_missing("private.lf_harness_dispatch_v1"):
        psql(container, segment(harness, "CREATE TABLE private.lf_harness_dispatch_v1(", "-- 5. Helpers."))
    if function_missing("private.lf_sha256_jsonb_v1(jsonb)"):
        psql(container, segment(harness, "CREATE FUNCTION private.lf_sha256_jsonb_v1(", "CREATE FUNCTION private.lf_execution_pin_current_v1("))
    if relation_missing("private.lf_execution_transition_receipts_v1"):
        psql(container, segment(transitions, "CREATE TABLE private.lf_execution_transition_receipts_v1(", "-- 3. Real context"))
    if psql(container, "SELECT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid=to_regclass('private.lf_execution_transition_receipts_v1') AND attname='decision_material' AND NOT attisdropped);").stdout.strip() != "t":
        psql(container, segment(receipt, "ALTER TABLE private.lf_execution_transition_receipts_v1 ADD COLUMN decision_material", "CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1("))
    if function_missing("public.lf_execution_stage_context_v1(text,text,text)"):
        psql(container, segment(transitions, "CREATE FUNCTION public.lf_execution_stage_context_v1(", "-- 4. Transition decision"))
    if function_missing("public.lf_execution_facts_v1(text,text)"):
        # Reuse the existing exact definition projection, not its rule rows or
        # synthetic declaration/authority. The function is not invoked here.
        fixture = (HERE.parent / "adaptive_harness/native_operational_pg17/d03_stage_context_readback_fixture.sql").read_text(encoding="utf-8")
        first = "CREATE OR REPLACE FUNCTION public.lf_execution_facts_v1("
        if fixture.count(first) != 1:
            raise RuntimeError("NORMATIVE_PRODUCER_REPLAY_FACT_SOURCE_UNRESOLVED")
        body = fixture[fixture.index(first):]
        finish = body.find("END $function$;")
        if finish < 0:
            raise RuntimeError("NORMATIVE_PRODUCER_REPLAY_FACT_SOURCE_END_MISSING")
        psql(container, body[:finish + len("END $function$;")])
    if relation_missing("public.lf_capability_registry"):
        capability = source("lf_capability_registry_destination_resolution_v1")
        psql(container, segment(capability, "create table public.lf_capability_registry (", "create table public.lf_capability_version_registry ("))
    if relation_missing("private.lf_evidence_resolver_registry_v1"):
        psql(container, segment(ledger, "create table private.lf_evidence_resolver_registry_v1 (", "alter table private.lf_evidence_resolver_registry_v1 enable row level security;"))
        psql(container, "ALTER TABLE private.lf_evidence_resolver_registry_v1 ENABLE ROW LEVEL SECURITY;")
    # Reuse the published DML, not a second resolver registry. The historical
    # parent is a read-only official projection, confined to this disposable
    # database; it is never a synthetic active execution or an effect receipt.
    snapshot = json.loads((HERE / "resolver_registry_replay_readback.json").read_text(encoding="utf-8"))
    source_path = ROOT / snapshot["source_path"]
    if (source_path.parent != MIG or source_path.read_text(encoding="utf-8") != ledger
            or git("hash-object", str(source_path)).strip() != snapshot["source_blob_sha"]):
        raise RuntimeError("NORMATIVE_REPLAY_RESOLVER_SOURCE_DRIFT")
    parents = snapshot["execution_rows"]
    declared = snapshot["resolver_rows"]
    if (not parents or not declared
            or any(p["status"] != "COMPLETED" or p["target_path"] != snapshot["source_path"] for p in parents)
            or {p["execution_id"] for p in parents} != {r["created_by_execution_id"] for r in declared}
            or len({r["resolver_id"] for r in declared}) != len(declared)):
        raise RuntimeError("NORMATIVE_REPLAY_RESOLVER_PROVENANCE_INVALID")
    parent_cols = ("execution_id", "operation_code", "target_type", "target_code", "target_repo",
                   "target_path", "status", "created_by_execution_id", "started_at", "completed_at",
                   "created_at", "updated_at")
    parent_columns = ",".join(parent_cols)
    parent_json = sql_literal(json.dumps(parents))
    psql(container, "INSERT INTO public.lf_operation_execution (" + parent_columns + ") SELECT "
         + parent_columns + " FROM jsonb_populate_recordset(NULL::public.lf_operation_execution,"
         + parent_json + "::jsonb) ON CONFLICT (execution_id) DO NOTHING;")
    # Validate the whole projected row; compare typed values in SQL so
    # timestamp serialization does not substitute for identity/parity.
    if psql(container, "SELECT NOT EXISTS(SELECT 1 FROM jsonb_populate_recordset(NULL::public.lf_operation_execution,"
            + parent_json + "::jsonb) p LEFT JOIN public.lf_operation_execution e USING(execution_id) WHERE "
            + " OR ".join("e." + c + " IS DISTINCT FROM p." + c for c in parent_cols)
            + ");").stdout.strip() != "t":
        raise RuntimeError("NORMATIVE_REPLAY_RESOLVER_PROVENANCE_DRIFT")
    if psql(container, "SELECT count(*) FROM private.lf_evidence_resolver_registry_v1;").stdout.strip() == "0":
        psql(container, segment(ledger, "insert into private.lf_evidence_resolver_registry_v1(",
                                "create or replace function private.fn_lf_evidence_resolver_registry_immutable_v1()"))
    resolver_cols = ("resolver_id", "provider", "verification_method", "trust_level", "active",
                     "description", "created_by_execution_id")
    actual = json.loads(psql(container, "SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY resolver_id),'[]'::jsonb) FROM (SELECT "
                              + ",".join(resolver_cols) + " FROM private.lf_evidence_resolver_registry_v1) r;").stdout)
    if actual != sorted(declared, key=lambda r: r["resolver_id"]):
        raise RuntimeError("NORMATIVE_REPLAY_RESOLVER_DECLARATION_DRIFT")
    print("NORMATIVE_REPLAY_RESOLVER_DECLARATIONS_VERIFIED count=" + str(len(actual)) + " fixture_only=true effect_authority=false", flush=True)
    if relation_missing("private.lf_evidence_ledger_v1"):
        psql(container, segment(ledger, "create table private.lf_evidence_ledger_v1 (", "alter table private.lf_evidence_ledger_v1 enable row level security;"))
    # Hydrate the entire positive declaration frontier together. Reuse the
    # official catalog readback and published event-map source, never seed
    # transitions, producer receipts, judgments or active executions.
    projection = snapshot["catalog_projection"]
    for artifact in projection["sources"]:
        path = ROOT / artifact["path"]
        if path.parent != MIG or git("hash-object", str(path)).strip() != artifact["blob_sha"]:
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:" + artifact["path"])
    identifier = re.compile(r"[a-z_][a-z0-9_]*")
    allowed_types = {"text", "integer", "bigint", "boolean", "jsonb", "text[]", "timestamp with time zone"}
    def exact_rows(relation, rows, columns):
        cols = ",".join(columns)
        value = sql_literal(json.dumps(rows))
        projected = "SELECT " + cols + " FROM jsonb_populate_recordset(NULL::" + relation + "," + value + "::jsonb)"
        live = "SELECT " + cols + " FROM " + relation
        if psql(container, "SELECT NOT EXISTS((" + live + " EXCEPT ALL " + projected + ") UNION ALL ("
                + projected + " EXCEPT ALL " + live + "));").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_CATALOG_DRIFT:" + relation)
    for table in projection["tables"]:
        relation = table["relation"]
        parts = relation.split(".")
        columns = table["columns"]
        names = [c["name"] for c in columns]
        keys = table["primary_key"]
        if (len(parts) != 2 or parts[0] not in {"public", "private"}
                or not all(identifier.fullmatch(x) for x in parts + names + keys)
                or len(set(names)) != len(names) or not set(keys).issubset(names)
                or any(c["type"] not in allowed_types for c in columns)
                or any(set(row) != set(names) for row in table["rows"])):
            raise RuntimeError("NORMATIVE_REPLAY_CATALOG_SHAPE_INVALID:" + relation)
        # Replay every official column default, including explicit absence.
        # The isolated runner consumes the catalog readback, not a live DSN.
        if any("column_default" not in c or
               (c["column_default"] is not None and
                (not isinstance(c["column_default"], str) or not c["column_default"].strip()))
               for c in columns):
            raise RuntimeError("NORMATIVE_REPLAY_CATALOG_DEFAULT_MISSING:" + relation)
        if relation_missing(relation):
            definitions = [
                c["name"] + " " + c["type"]
                + (" DEFAULT (" + c["column_default"] + ")" if c["column_default"] is not None else "")
                + (" NOT NULL" if c["not_null"] else "")
                for c in columns
            ]
            if keys:
                definitions.append("PRIMARY KEY (" + ",".join(keys) + ")")
            psql(container, "CREATE TABLE " + relation + "(" + ",".join(definitions) + ");")
        # Read back the actual catalog before any declaration or successor DML.
        actual_defaults = json.loads(psql(container,
            "SELECT coalesce(jsonb_object_agg(a.attname,pg_get_expr(d.adbin,d.adrelid)),'{}'::jsonb) "
            "FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum "
            "WHERE a.attrelid=to_regclass(" + sql_literal(relation) + ") "
            "AND a.attnum>0 AND NOT a.attisdropped;").stdout)
        expected_defaults = {c["name"]: c["column_default"] for c in columns}
        if actual_defaults != expected_defaults:
            drift = sorted(k for k in set(actual_defaults) | set(expected_defaults)
                           if k not in actual_defaults or k not in expected_defaults
                           or actual_defaults[k] != expected_defaults[k])
            raise RuntimeError("NORMATIVE_REPLAY_CATALOG_DEFAULT_DRIFT:" + relation + ":" + ",".join(drift))
        print("NORMATIVE_REPLAY_CATALOG_DEFAULT_PARITY relation=" + relation
              + " columns=" + str(len(columns))
              + " defaults=" + str(sum(v is not None for v in expected_defaults.values())), flush=True)
        if psql(container, "SELECT count(*) FROM " + relation + ";").stdout.strip() == "0" and table["rows"]:
            cols = ",".join(names)
            psql(container, "INSERT INTO " + relation + "(" + cols + ") SELECT " + cols
                 + " FROM jsonb_populate_recordset(NULL::" + relation + ","
                 + sql_literal(json.dumps(table["rows"])) + "::jsonb);")
        exact_rows(relation, table["rows"], names)
    if relation_missing("private.lf_harness_event_map_v1"):
        psql(container, segment(transitions, "CREATE TABLE private.lf_harness_event_map_v1(", "-- 2. Append-only transition receipts."))
    exact_rows("private.lf_harness_event_map_v1", projection["event_map_rows"], ["harness_event", "event_code"])
    if function_missing("private.lf_step_stage_v1(text,text)"):
        stage_source = (HERE.parent / "adaptive_harness/native_operational_pg17/d03_stage_context_readback_fixture.sql").read_text(encoding="utf-8")
        psql(container, segment(stage_source, "CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(",
                                "CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_v1("))
    # Install the exact existing stage reader projection and its definitions;
    # only structural catalog relations, not runtime claims or evidence.
    if function_missing("private.lf_operation_stage_contract_readback_v1(jsonb)"):
        schema = (HERE.parent / "adaptive_harness/native_operational_pg17/schema.sql").read_text(encoding="utf-8")
        stage_source = (HERE.parent / "adaptive_harness/native_operational_pg17/d03_stage_context_readback_fixture.sql").read_text(encoding="utf-8")
        for relation in ("lf_operation_registry", "lf_operation_step_judge_bindings"):
            if relation_missing("public." + relation):
                pattern = r'CREATE TABLE "public"\."' + re.escape(relation) + r'" \([\s\S]*?\n\);'
                definitions = re.findall(pattern, schema)
                if len(definitions) != 1:
                    raise RuntimeError("NORMATIVE_REPLAY_STAGE_SCHEMA_UNRESOLVED:" + relation)
                psql(container, definitions[0])
        if relation_missing("private.lf_component_revisions_v1"):
            definitions = [line for line in stage_source.splitlines() if line.startswith("CREATE TABLE private.lf_component_revisions_v1(")]
            if len(definitions) != 1:
                raise RuntimeError("NORMATIVE_REPLAY_COMPONENT_SCHEMA_UNRESOLVED")
            psql(container, definitions[0])
        psql(container, "CREATE SCHEMA IF NOT EXISTS extensions; CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;")
        for signature, first, last in (
            ("private.lf_component_digest_v1(jsonb)", "private.lf_component_digest_v1(", "private.lf_execution_pin_current_v1("),
            ("private.lf_execution_pin_current_v1(text,text,text)", "private.lf_execution_pin_current_v1(", "private.lf_step_contract_set_v1("),
            ("private.lf_step_contract_set_v1(text)", "private.lf_step_contract_set_v1(", "private.lf_step_stage_v1("),
            ("private.lf_operation_revision_material_v1(text)", "private.lf_operation_revision_material_v1(", "public.lf_operation_revision_sha256_v1("),
            ("public.lf_operation_revision_sha256_v1(text)", "public.lf_operation_revision_sha256_v1(", "private.lf_operation_revision_material_ref_v1("),
            ("private.lf_operation_revision_material_ref_v1(text,text,text,text)", "private.lf_operation_revision_material_ref_v1(", "private.lf_operation_stage_contract_readback_v1("),
            ("private.lf_operation_stage_contract_readback_v1(jsonb)", "private.lf_operation_stage_contract_readback_v1(", "plataforma.nucleo_contexto_consumo_v1("),
        ):
            if function_missing(signature):
                psql(container, segment(stage_source, "CREATE OR REPLACE FUNCTION " + first, "CREATE OR REPLACE FUNCTION " + last))
    view_name = "public.v_lf_event_contract_provenance_effective_v4"
    view_source = projection["provenance_view"]["definition"]
    if relation_missing(view_name):
        psql(container, "CREATE VIEW " + view_name + " AS " + view_source)
    view_actual = psql(container, "SELECT pg_get_viewdef(" + sql_literal(view_name) + "::regclass,true);").stdout
    if re.sub(r"\s+", " ", view_actual.strip()) != re.sub(r"\s+", " ", view_source.strip()):
        raise RuntimeError("NORMATIVE_REPLAY_EVENT_PROVENANCE_VIEW_DRIFT")
    view_rows = projection["provenance_view"]["rows"]
    if not view_rows:
        raise RuntimeError("NORMATIVE_REPLAY_EVENT_PROVENANCE_EMPTY")
    exact_rows(view_name, view_rows, list(view_rows[0]))
    # Successor migrations declare the exact published predecessor source.
    # Hydrate its DDL/ACL only, not historical rule promotion or authority DML.
    if materializer_predecessor is not None:
        predecessor = source(materializer_predecessor)
        signature = "private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)"
        if function_missing(signature):
            psql(container, segment(predecessor,
                "CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(",
                "CREATE OR REPLACE FUNCTION private.lf_harness_normative_reference_snapshot_v1("))
        if function_missing(signature):
            raise RuntimeError("NORMATIVE_REPLAY_MATERIALIZER_PREDECESSOR_MISSING")
        print("NORMATIVE_REPLAY_MATERIALIZER_PREDECESSOR_PRESENT source=" +
              materializer_predecessor + " fixture_only=true effect_authority=false", flush=True)
    print("NORMATIVE_PRODUCER_REPLAY_DEPENDENCIES_PRESENT declarative_registry_verified=true catalog_tables="
          + str(len(projection["tables"])) + " fixture_only=true effect_authority=false", flush=True)


def hydrate_p3b_transition_replay_dependencies(container):
    """Exact predecessor DDL and existing Train fixture; no live authority."""
    def source(suffix):
        matches = list(MIG.glob("*_" + suffix + ".sql"))
        if len(matches) != 1:
            raise RuntimeError("D06_P3B_PREDECESSOR_NOT_UNIQUE " + suffix)
        return matches[0].read_text(encoding="utf-8")
    def segment(body, first, last):
        if body.count(first) != 1 or body.count(last) != 1:
            raise RuntimeError("D06_P3B_PREDECESSOR_ANCHOR " + first)
        return body[body.index(first):body.index(last)]
    def missing(relation):
        return psql(container, "SELECT to_regclass(" + sql_literal(relation) + ") IS NULL;").stdout.strip() == "t"
    generic = source("lf_harness_lifecycle_generic_v1")
    receipt = source("lf_harness_lifecycle_normative_consumption_v1")
    bound = source("lf_harness_transition_receipt_binding_v1")
    prior = source("lf_harness_normative_producer_materialization_v1")
    if missing("private.lf_lifecycle_stages_v1"):
        psql(container, segment(generic, "CREATE TABLE private.lf_lifecycle_stages_v1(", "-- 2. Step -> stage"))
    if missing("private.lf_execution_transition_receipts_v1"):
        psql(container, segment(receipt, "CREATE TABLE private.lf_execution_transition_receipts_v1(", "-- 3. Real context"))
    if psql(container, "SELECT NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.lf_execution_transition_receipts_v1'::regclass AND attname='decision_material' AND NOT attisdropped);").stdout.strip() == "t":
        psql(container, segment(bound, "ALTER TABLE private.lf_execution_transition_receipts_v1 ADD COLUMN decision_material", "CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1("))
    if psql(container, "SELECT to_regprocedure('private.lf_sha256_jsonb_v1(jsonb)') IS NULL;").stdout.strip() == "t":
        psql(container, segment(generic, "CREATE FUNCTION private.lf_sha256_jsonb_v1(", "CREATE FUNCTION private.lf_execution_pin_current_v1("))
    signature = "public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)"
    if psql(container, "SELECT to_regprocedure(" + sql_literal(signature) + ") IS NULL;").stdout.strip() == "t":
        psql(container, segment(prior, "CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(", "-- Materialize a successor declaration"))
        psql(container, "REVOKE ALL ON FUNCTION " + signature + " FROM PUBLIC,anon,authenticated; GRANT EXECUTE ON FUNCTION " + signature + " TO service_role;")
    print("D06_P3B_PREDECESSOR_REPLAY exact_source=true fixture_only=true", flush=True)


def qualify_preventive_cutover(container, source):
    """Verify exact migration, fail-closed cutover, ACL and source readback on PG17."""
    db = "lf_dispatch_cutover_" + uuid.uuid4().hex
    common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
    report = common["ValidationReport"](("exact_source", "active_guard", "drift_guard", "cutover", "acl"), name="preventive-cutover")
    migration, = MIG.glob("*_lf_harness_preventive_dispatch_continuity_v1.sql")
    sql = migration.read_text(encoding="utf-8")
    candidate = source.split("-- CANDIDATE\n",1)[1].split("\nSELECT private.lf_harness_deadline_judge_v1();",1)[0].strip()
    material = sql.split("-- QUALIFIED_CANDIDATE_START\n",1)[1].split("\n-- QUALIFIED_CANDIDATE_END",1)[0].strip()
    report.check("exact_source", material == candidate, "CUTOVER_SOURCE_DIFFERS", {"action":"Apply the exact qualified body."})
    before = source.split("INSERT INTO private.lf_harness_deadline_policy_v1",1)[0]
    funcs = ("private.lf_harness_deadline_judge_v1(integer)", "private.lf_p5_dispatch_claim_v1(text,text,text,boolean)", "public.lf_harness_dispatch_status_v1()")
    sigs = ",".join("'" + s + "'::regprocedure" for s in funcs)
    projection = "SELECT jsonb_object_agg(oid::regprocedure::text, jsonb_build_object('md5',md5(prosrc),'owner',proowner,'acl',proacl,'security',prosecdef,'config',proconfig)) FROM pg_proc WHERE oid IN (" + sigs + ");"
    def q(x, check=True):
        return psql(container,x,database=db,check=check)
    def snapshot():
        return json.loads(q(projection).stdout.strip())
    psql(container,"CREATE DATABASE " + db + ";")
    try:
        q(before+"\nCOMMIT;")
        baseline = snapshot()
        q("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,lease_owner,lease_expires_at) VALUES('cutover-live','EJECUCION_PERFIL_LF','IN_PROGRESS','owner',now()+interval '1h');
INSERT INTO private.lf_harness_dispatch_v1(execution_id,status) VALUES('cutover-live','QUEUED');
INSERT INTO private.lf_harness_execution_escalation_v1(execution_id,condition) VALUES('cutover-live','{"transport_recovery":{}}');""")
        bad = q(sql,check=False)
        report.check("active_guard", bad.returncode != 0 and all(x in bad.stderr for x in ("LIVE_LEASE","ACTIVE_DISPATCH","EXISTING_RECOVERY_MARKER")) and snapshot()==baseline,
                     "CUTOVER_ACTIVE_GUARD_FAILED",{"action":"Stop and preserve all definitions when active work exists."})
        q("DELETE FROM private.lf_harness_execution_escalation_v1 WHERE execution_id='cutover-live'; DELETE FROM private.lf_harness_dispatch_v1 WHERE execution_id='cutover-live'; DELETE FROM public.lf_operation_execution WHERE execution_id='cutover-live';")
        q("CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_status_v1() RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $$ SELECT '{}'::jsonb $$;")
        drift = snapshot()
        bad = q(sql,check=False)
        report.check("drift_guard",bad.returncode!=0 and "DISPATCH_STATUS_SOURCE_DRIFT" in bad.stderr and snapshot()==drift,
                     "CUTOVER_DRIFT_GUARD_FAILED",{"action":"Stop on changed predecessor without applying another function."})
        q(before[before.rindex("CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_status_v1()"):])
        report.check("drift_guard",snapshot()==baseline,"CUTOVER_PREDECESSOR_RESTORE_FAILED",{"action":"Restore exact fixture predecessor only."})
        applied = q(sql,check=False)
        now = snapshot()
        expected = [hashlib.md5(body.encode()).hexdigest() for body in re.findall(r"AS \$function\$([\s\S]*?)\$function\$",candidate)]
        report.check("cutover",applied.returncode==0 and len(expected)==3 and sorted(x["md5"] for x in now.values())==sorted(expected),
                     "CUTOVER_SOURCE_READBACK_FAILED",{"action":"Install and read back each exact qualified definition."})
        report.check("acl",set(now)==set(baseline) and all({k:v for k,v in now[s].items() if k!="md5"}=={k:v for k,v in baseline[s].items() if k!="md5"} for s in baseline),
                     "CUTOVER_ACL_CHANGED",{"action":"Keep owner, grants, security definer and search_path unchanged."})
        print("PREVENTIVE_CUTOVER_REPORT "+json.dumps(report.result(),sort_keys=True),flush=True)
        report.raise_if_failed()
        print("PREVENTIVE_CUTOVER_PG17 PASS 5/5 domains exact migration",flush=True)
    finally:
        psql(container,"DROP DATABASE "+db+" WITH (FORCE);")


def qualify_preventive_dispatch_races(container, source):
    """Exercise real concurrent PG17 transactions in a disposable, projected DB."""
    db = "lf_dispatch_race_" + uuid.uuid4().hex
    common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
    domains = ("same_claim", "judge_claim", "expiry_claim", "other_lane", "history")
    report = common["ValidationReport"](domains, name="dispatch-continuity-concurrency")
    def q(sql, check=True):
        return psql(container, "SET lock_timeout='1s'; SET statement_timeout='8s';\n" + sql,
                    database=db, check=check)
    def result(sql):
        return q(sql).stdout.strip().splitlines()[-1]
    def claim(lane, owner):
        return "SELECT public.lf_harness_dispatch_claim_v1('" + lane + "','" + owner + "');"
    def parse_claim(out):
        return next((json.loads(line) for line in out.splitlines() if line.startswith("{")), {})
    def start_hold(sql):
        proc = subprocess.Popen(["docker", "exec", "-i", container, "psql", "-X", "-U", "postgres",
                                 "-d", db, "-v", "ON_ERROR_STOP=1", "-qAt"],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            proc.stdin.write("SET application_name='lf_preventive_hold'; BEGIN; "
                             "SET LOCAL idle_in_transaction_session_timeout='40s'; " + sql +
                             "\nSELECT 'HOLD_READY';\n")
            proc.stdin.flush()
            for _ in range(50):
                if proc.poll() is not None:
                    raise RuntimeError("CONCURRENCY_HOLDER_EXITED " + proc.communicate()[1])
                if result("SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE datname=current_database() "
                          "AND application_name='lf_preventive_hold' AND state='idle in transaction' "
                          "AND query LIKE '%HOLD_READY%');") == "t":
                    return proc
                time.sleep(0.1)
            raise RuntimeError("CONCURRENCY_HOLDER_NOT_READY")
        except BaseException:
            if proc.poll() is None:
                proc.kill()
            proc.communicate()
            raise
    def finish_hold(proc):
        out, err = proc.communicate("COMMIT;\n", timeout=15)
        if proc.returncode:
            raise RuntimeError("CONCURRENCY_HOLDER_FAILED " + err)
        return out
    def require(domain, condition, code, action):
        report.check(domain, condition, code, {"action": action})
    psql(container, "CREATE DATABASE " + db + ";")
    try:
        before, sep, candidate = source.partition("-- CANDIDATE\n")
        candidate, sep2, _ = candidate.partition("\nSELECT private.lf_harness_deadline_judge_v1();")
        if not sep or not sep2:
            raise RuntimeError("DISPATCH_RACE_FIXTURE_BOUNDARY_MISSING")
        psql(container, before + sep + candidate + "\nCOMMIT;", database=db)
        # Only fixture rows: reserve one unmarked row for the judge/claim race;
        # prevent unrelated live D07 order from becoming a generic test claim.
        q("UPDATE private.lf_harness_dispatch_v1 SET created_at=now(),lane='FIXTURE_HOLD' WHERE execution_id='drift';"
          "UPDATE public.lf_operation_execution SET updated_at=now() WHERE execution_id='drift';"
          "SELECT private.lf_harness_deadline_judge_v1();"
          "UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by='owner-liveorder' WHERE execution_id='liveorder';")
        snapshot_sql = """SELECT jsonb_build_object(
          'history',(SELECT jsonb_agg(to_jsonb(x) ORDER BY escalation_id) FROM private.lf_harness_execution_escalation_v1 x WHERE execution_id='history'),
          'old_queue',(SELECT jsonb_agg(to_jsonb(q) ORDER BY dispatch_id) FROM private.lf_harness_dispatch_v1 q WHERE execution_id IN ('history','deprecated')),
          'receipts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY seq) FROM private.lf_execution_transition_receipts_v1 r),
          'queue_count',(SELECT count(*) FROM private.lf_harness_dispatch_v1));"""
        snapshot = result(snapshot_sql)
        def same_claim(_report):
            p = start_hold(claim("GPT_NATIVE", "owner-fresh1"))
            try:
                second = parse_claim(q(claim("GPT_NATIVE", "owner-fresh1")).stdout)
                print("PREVENTIVE_RACE_SECOND " + str((second.get("outcome"), second.get("execution_id"))), flush=True)
                other = parse_claim(q(claim("CLAUDE_NATIVE", "owner-fresh2")).stdout)
                require("same_claim", second.get("outcome") == "EMPTY", "DOUBLE_CLAIM",
                        "Keep the execution and dispatch locks until the original claim commits.")
                require("other_lane", other.get("execution_id") == "fresh2", "UNRELATED_LANE_STALLED",
                        "Skip locked work and preserve independent lane progress.")
            finally:
                first = parse_claim(finish_hold(p))
            print("PREVENTIVE_RACE_FIRST " + str((first.get("outcome"), first.get("execution_id"))), flush=True)
            require("same_claim", first.get("execution_id") == "fresh1" and
                    result("SELECT count(*) FROM private.lf_harness_execution_escalation_v1 "
                           "WHERE execution_id='fresh1' AND resolved_by='owner-fresh1';") == "1",
                    "ORIGINAL_CLAIM_NOT_UNIQUE", "Resolve the exact escalation once.")
        report.run_domain("same_claim", same_claim)
        # Separate independent-domain check also covers the ordinary unmarked path.
        report.run_domain("other_lane", lambda _report: require("other_lane",
            parse_claim(q(claim("CLAUDE_NATIVE", "owner-independent")).stdout).get("execution_id") == "independent",
            "ORDINARY_QUEUE_STALLED", "Preserve non-escalated dispatch behavior."))
        def judge_claim(_report):
            q("UPDATE private.lf_harness_dispatch_v1 SET created_at=now()-interval '130 min',lane='GPT_NATIVE' WHERE execution_id='drift';"
              "UPDATE public.lf_operation_execution SET updated_at=now()-interval '3h' WHERE execution_id='drift';")
            p = start_hold("SELECT private.lf_harness_deadline_judge_v1();")
            try:
                contender = parse_claim(q(claim("GPT_NATIVE", "owner-drift")).stdout)
                second = q("SELECT private.lf_harness_deadline_judge_v1();", check=False)
                require("judge_claim", contender.get("outcome") == "EMPTY" and second.returncode == 0,
                        "JUDGE_CLAIM_LOCK_COLLISION", "Neither a claim nor a second deadline tick may wait on a locked execution.")
            finally:
                finish_hold(p)
            final = parse_claim(q(claim("GPT_NATIVE", "owner-drift")).stdout)
            print("PREVENTIVE_RACE_AFTER_JUDGE " + str((final.get("outcome"), final.get("execution_id"))), flush=True)
            require("judge_claim", final.get("execution_id") == "drift" and
                    result("SELECT count(*) FROM private.lf_harness_execution_escalation_v1 WHERE execution_id='drift';") == "1",
                    "DUPLICATE_OR_LOST_ESCALATION", "After the judge commits, the exact owner can claim one original row.")
        report.run_domain("judge_claim", judge_claim)
        def expiry_claim(_report):
            # Force a valid claim to straddle the pre-existing immutable deadline.
            q("UPDATE private.lf_harness_execution_escalation_v1 SET condition=jsonb_set(condition,"
              "'{transport_recovery,deadline}',to_jsonb(clock_timestamp()+interval '5 seconds')) WHERE execution_id='expiry';")
            p = start_hold(claim("GPT_NATIVE", "owner-expiry"))
            try:
                for _ in range(80):
                    if result("SELECT (condition#>>'{transport_recovery,deadline}')::timestamptz<=clock_timestamp() "
                              "FROM private.lf_harness_execution_escalation_v1 WHERE execution_id='expiry';") == "t":
                        break
                    time.sleep(0.1)
                else:
                    raise RuntimeError("FIXTURE_DEADLINE_NOT_ELAPSED")
                # Exact predecessor UPDATE from the already-qualified draft, only its
                # timestamp variable replaced by the database clock for this probe.
                old = """UPDATE private.lf_harness_dispatch_v1 q SET status='SUPERSEDED',closed_at=clock_timestamp()
 FROM private.lf_harness_execution_escalation_v1 x
 WHERE x.execution_id=q.execution_id AND x.resolved_at IS NULL AND q.status='QUEUED'
 AND x.condition#>>'{transport_recovery,dispatch_id}'=q.dispatch_id::text
 AND x.condition#>>'{transport_recovery,mode}'='EXACT_PINNED_OWNER_CONTINUATION'
 AND (x.condition#>>'{transport_recovery,deadline}')::timestamptz<=clock_timestamp()
 AND NOT EXISTS(SELECT 1 FROM private.lf_harness_execution_deprecation_v1 dp WHERE dp.execution_id=q.execution_id);"""
                blocked = q(old, check=False)
                require("expiry_claim", blocked.returncode != 0 and "lock timeout" in blocked.stderr,
                        "OLD_EXPIRY_LOCK_NOT_REPRODUCED", "Reproduce the old whole-tick lock wait before accepting the remedy.")
                new = q("SELECT private.lf_harness_deadline_judge_v1();", check=False)
                require("expiry_claim", new.returncode == 0, "EXPIRY_TICK_STALLED",
                        "Acquire only unlocked execution/dispatch rows and move on to other work.")
            finally:
                first = parse_claim(finish_hold(p))
            require("expiry_claim", first.get("execution_id") == "expiry" and
                    result("SELECT status FROM private.lf_harness_dispatch_v1 WHERE execution_id='expiry';") == "CLAIMED",
                    "VALID_CLAIM_LOST_AT_DEADLINE", "Preserve a claim acquired before the fixed deadline.")
            q("SELECT private.lf_harness_deadline_judge_v1();")
            require("expiry_claim", result("SELECT status FROM private.lf_harness_dispatch_v1 WHERE execution_id='expiry';") == "CLAIMED",
                    "COMMITTED_CLAIM_SUPERSEDED", "Do not supersede a claim already committed.")
        report.run_domain("expiry_claim", expiry_claim)
        report.run_domain("history", lambda _report: require("history", result(snapshot_sql) == snapshot,
                      "CONCURRENT_HISTORY_CHANGED", "Preserve historical/deprecated rows, receipts and dispatch cardinality."))
        print("PREVENTIVE_CONCURRENCY_REPORT " + json.dumps(report.result(), sort_keys=True), flush=True)
        report.raise_if_failed()
        print("PREVENTIVE_DISPATCH_CONCURRENCY_PG17 PASS 5/5 domains; two sessions; old expiry lock reproduced", flush=True)
    finally:
        psql(container, "DROP DATABASE " + db + " WITH (FORCE);")


def main(*,admitted_recovery=None, argv=None, live_ci=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--head", required=True)
    ap.add_argument("--force-fail", action="store_true")
    args = ap.parse_args(argv)
    if git("rev-parse", "HEAD").strip() != args.head:
        raise RuntimeError("NUCLEO_CI_HEAD_MISMATCH")
    relevant = changed_core(args.base, args.head)
    if not relevant and not args.force_fail and live_ci is None:
        print("NUCLEO_CI_NOT_APPLICABLE")
        return
    print("NUCLEO_CI_APPLICABLE " + ",".join(relevant), flush=True)
    name = "lf-nucleo-ci-" + uuid.uuid4().hex
    try:
        # No host port, no external network, no production URL or credentials.
        run_cmd(["docker", "run", "-d", "--network", "none", "--name", name,
                 "-e", "POSTGRES_HOST_AUTH_METHOD=trust", "postgres:17"])
        for _ in range(60):
            # The image first starts a temporary server on the socket only, then restarts it: probe TCP.
            ready = run_cmd(["docker", "exec", name, "pg_isready", "-h", "127.0.0.1", "-U", "postgres"], check=False)
            if ready.returncode == 0:
                break
            time.sleep(1)
        else:
            raise RuntimeError("NUCLEO_CI_PG17_NOT_READY")
        version = psql(name, "SHOW server_version_num;").stdout.strip()
        if not version.isdigit() or not 170000 <= int(version) < 180000:
            raise RuntimeError("NUCLEO_CI_NOT_PG17 " + version)
        print("NUCLEO_CI_PG17 " + version, flush=True)
        if any(path.endswith(("/pg08_query_observability.sql", "/pg08_query_observability_pg17.py")) for path in relevant):
            case = runpy.run_path(str(HERE / "pg08_query_observability_pg17.py"))
            case["qualify"](ROOT, psql, name)
        if any(path.endswith("/dispatch_continuity_preventive_pg17.sql") for path in relevant):
            import json
            # Isolated source-only candidate. No production credentials or writes.
            output = psql(name, (HERE / "dispatch_continuity_preventive_pg17.sql").read_text(encoding="utf-8")).stdout
            baseline = [line for line in output.splitlines() if line.startswith("BASELINE_BUG=")]
            candidate = [line for line in output.splitlines() if line.startswith("PREVENTIVE_CHECKS=")]
            expected = ("retain_original", "transversal_lane", "bounded_marker", "historic_untouched",
                        "deprecated_untouched", "d07_live_untouched", "d07_blocked_preserved",
                        "write_not_recovered", "status_action", "history_status_no_replay", "wrong_owner",
                        "same_d06_cursor", "exact_resolution", "claim_once", "second_lane", "independent_queue",
                        "cursor_drift", "expired_no_claim", "expiry_no_reset", "no_new_dispatch",
                        "no_fabricated_receipts", "no_historic_mutation")
            rows = json.loads(candidate[0].split("=", 1)[1]) if len(candidate) == 1 else {}
            common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
            report = common["ValidationReport"](("baseline", "coverage", *expected), name="dispatch-continuity-preventive")
            report.check("baseline", baseline == ["BASELINE_BUG=true"], "ORIGINAL_BUG_NOT_REPRODUCED",
                         {"action": "Reproduce the original unclaimed escalation and closed dispatch."})
            report.check("coverage", set(rows) == set(expected), "PREVENTIVE_CASES_INCOMPLETE",
                         {"action": "Run every named transport and authority regression."})
            for key in expected:
                report.check(key, rows.get(key) is True, "PREVENTIVE_" + key.upper(),
                             {"action": "Restore the original dispatch, authority, deadline or history invariant in this case."})
            print("PREVENTIVE_CONTINUITY_PG17 " + str(sum(x is True for x in rows.values())) + "/" + str(len(expected)) + " baseline=" + str(baseline), flush=True)
            report.raise_if_failed()
            qualify_preventive_dispatch_races(name, (HERE / "dispatch_continuity_preventive_pg17.sql").read_text(encoding="utf-8"))
            qualify_preventive_cutover(name, (HERE / "dispatch_continuity_preventive_pg17.sql").read_text(encoding="utf-8"))
        if any(path.endswith("/docx_index.sql") for path in relevant):
            # DOCX: isolated views of the projected columns only. No deployed objects.
            query = (HERE / "docx_index.sql").read_text(encoding="utf-8")
            sample = """
BEGIN;
CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE VIEW private.lf_component_revisions_v1 AS SELECT
 'OPERATION'::text component_type, 'DEMO'::text component_code, repeat('a',64) revision_sha256,
 '{}'::jsonb implementation, '{}'::jsonb contract;
CREATE VIEW private.lf_component_activations_v1 AS
 SELECT component_type, component_code, revision_sha256 FROM private.lf_component_revisions_v1;
CREATE VIEW plataforma.nucleo_regla_versiones AS SELECT
 'DEMO_RULE'::text regla, 1 version, 'PUBLICADA'::text estado, NULL::timestamptz vigente_hasta,
 '{"guia":{"ruta":"docs/harness/consumo/demo.md","version":"1"}}'::jsonb ficha;
"""
            delta = """
SAVEPOINT before_docx;
CREATE OR REPLACE VIEW private.lf_component_revisions_v1 AS SELECT
 'OPERATION'::text component_type, 'DEMO'::text component_code, repeat('a',64) revision_sha256,
 '{"guia":{"ruta":"docs/harness/consumo/delta.md","version":"2"}}'::jsonb implementation,
 '{}'::jsonb contract;
"""
            marker = "SELECT '===DOCX===';\n"
            output = psql(name, sample + marker + query + marker + query + marker + delta +
                          marker + query + marker + "ROLLBACK TO before_docx;\n" + marker +
                          query + marker + "ROLLBACK;").stdout.split("===DOCX===")
            before, again, updated, restored = (output[i].strip() for i in (1, 2, 4, 6))
            common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
            report = common["ValidationReport"](("sources", "repeat", "delta", "rollback"), name="docx-index")
            report.check("sources", "DEMO | OPERATION" in before and "DEMO_RULE | REGLA" in before
                         and "demo.md | 1 |" in before and " | Sin vínculo | " in before,
                         "DOCX_FIXTURE_SOURCES", {"action": "Project both registry and rule version metadata."})
            report.check("repeat", before == again, "DOCX_FIXTURE_ORDER", {"action": "Restore stable ordering."})
            report.check("delta", "delta.md | 2 |" in updated and " | Sin vínculo | " not in updated,
                         "DOCX_FIXTURE_DELTA", {"action": "Read the guide of the selected revision."})
            report.check("rollback", restored == before, "DOCX_FIXTURE_ROLLBACK",
                         {"action": "Restore the previous guide and regenerate."})
            report.raise_if_failed()
            print("F12_DOCX_PG17 4/4 sources=2 deterministic=true rollback=identical", flush=True)
        if any(path.endswith(("_lf_d07_ekb_order_v1.sql", "/d07_ekb_pg17.sql")) for path in relevant):
            base07, = MIG.glob("*_lf_d07_recorded_step_recovery_v1.sql")
            current07, = MIG.glob("*_lf_d07_ekb_order_v1.sql")
            original = base07.read_text()
            append07 = original[original.index("CREATE FUNCTION private.lf_d07_recorded_step_append_v1"):original.index("CREATE FUNCTION public.lf_d07_recorded_step_recovery_v1")]
            original = append07 + original[original.index("CREATE OR REPLACE FUNCTION private.lf_d07_ci_owner_order_v1"):original.rindex("COMMIT;")]
            sql07 = (HERE / "d07_ekb_pg17.sql").read_text().replace("-- PREDECESSOR", original)
            psql(name, sql07.replace("-- CANDIDATE", current07.read_text().split("BEGIN;",1)[1].split("DO $learning$",1)[0]))
            print("D07_EKB_PG17 PASS", flush=True)
        if any(path.endswith(("_lf_legacy_ownerless_deprecation_v1.sql", "/ownerless_pg17.sql")) for path in relevant):
            migration, = MIG.glob("*_lf_legacy_ownerless_deprecation_v1.sql")
            source = migration.read_text()
            legacy = (MIG / "20261212002000_lf_harness_legacy_execution_deprecation_v1.sql").read_text()
            test = (HERE / "ownerless_pg17.sql").read_text()
            for marker, keyword in (("-- LEGACY_TABLE", "CREATE TABLE private.lf_harness_execution_deprecation_v1"),
                                    ("-- OPEN_VIEW", "CREATE VIEW private.lf_operation_execution_open_v1")):
                test = test.replace(marker, keyword + legacy.split(keyword)[1].split(";")[0] + ";")
            rows = source.split("FROM (VALUES")[1].split(") AS t")[0]
            block = source[source.index("DO $cohort$"):source.index("COMMIT;")]
            psql(name, test.replace("-- EXACT_ROWS", rows).replace("-- APPLY", block))
            print("OWNERLESS_PG17 PASS rollback=true", flush=True)
        qualified_profile_delta = None
        if any(path.endswith(("_lf_profile_required_collections_v1.sql", "_lf_profile_same_context_judge_v1.sql", "profile_judge_pg17.sql")) for path in relevant):
            import json
            import re as judge_re
            test = (HERE / "profile_judge_pg17.sql").read_text()
            dependencies = []
            for prefix, fn in (("20260921062500", "lf_profile_execution_trust_validation_v1"),
                               ("20261118214500", "lf_ig_step70_functional_train_auto_v1"),
                               ("20261207131000", "lf_j18_scope_requested_v1"),
                               ("20261206070900", "lf_profile_evidence_bound_v1")):
                previous, = MIG.glob(prefix + "_*.sql")
                definition = judge_re.search(
                    rf"(?is)create (?:or replace )?function (?:public|private)[.]{fn}[(].*?as ([$]\w*[$]).*?\1;", previous.read_text())
                if not definition:
                    raise RuntimeError("Recover the published PG17 dependency " + fn)
                dependencies.append(definition.group())
            migration, = MIG.glob("*_lf_profile_same_context_judge_v1.sql")
            candidate = migration.read_text().split("CREATE OR REPLACE FUNCTION", 1)[1].rsplit("COMMIT;", 1)[0]
            required, = MIG.glob("*_lf_profile_required_collections_v1.sql")
            delta = required.read_text().strip().removeprefix("BEGIN;").removesuffix("COMMIT;")
            quality = HERE.parent / "transversal_assets" / "reference_quality"
            cases = json.loads((quality / "cases.json").read_text())
            rows = json.loads((quality / "reports.json").read_text())
            if len(rows) != 2 or any(not row.get("sha256") for row in rows):
                raise RuntimeError("Recover both pinned quality reports")
            example = json.loads((ROOT / "profiles/process_architect/examples/good_output.json").read_text())
            reference = (ROOT / cases["source"]).read_bytes()
            assert hashlib.sha256(reference).hexdigest() == cases["digest"]
            arcs = json.loads(reference)["transitions"]
            pairs = [[a, b] for _, a, b in arcs]
            assert json.dumps(pairs, separators=(",", ":")) in delta
            for row in rows:
                row["expected"] = ["process.nodes", "process.transitions", "process.decisions"]

            def sample(name, doc, *expected, scope=""):
                rows.append(dict(execution=name, raw=json.dumps(doc, ensure_ascii=False),
                                 input=scope, expected=list(expected)))

            sample("positive", example)
            flow = example["process"]
            for key in ("nodes", "transitions", "decisions"):
                blank = dict.fromkeys(flow[key][0], " ")
                sample("blank_" + key, dict(example, process=dict(flow, **{key: [blank]})), "graph." + key)
            sample("missing_endpoint", dict(example, process=dict(flow, transitions=[
                dict(flow["transitions"][0], to="absent"), *flow["transitions"][1:]])), "graph.transitions")
            sample("disconnected", dict(example, process=dict(flow, nodes=[
                *flow["nodes"], dict(flow["nodes"][2], id="island")])), "graph.connectivity")
            sample("decision_one_exit", dict(example, process=dict(flow, transitions=[
                t for t in flow["transitions"] if t["from"] != "CHECK" or t["to"] == "END_RETURN"])),
                "graph.decisions")
            sample("invalid_default", dict(example, process=dict(flow, decisions=[
                dict(flow["decisions"][0], default_to="START")])), "graph.decisions")

            # Real source topology. Removing TR_LOAD_CANCEL_UPLOADED keeps every state reachable.
            starts = {a for a, b in pairs}
            ends = {b for a, b in pairs}
            branch = "B2B_LOAD_PENDIENTE_APROBACION"
            templates = {n["kind"]: n for n in flow["nodes"]}
            graph = dict(flow, nodes=[], decisions=[dict(flow["decisions"][0], node_id=branch,
                         default_to="B2B_LOAD_RECHAZADO")], transitions=[
                {"from": a, "to": b, "condition": code, "route": "EXCEPTION" if b.endswith("RECHAZADO") else "NORMAL"}
                for code, a, b in arcs])
            for state in sorted(starts | ends):
                kind = ("START" if state not in ends else "END" if state not in starts
                        else "DECISION" if state == branch else "ACTIVITY")
                graph["nodes"].append(dict(templates[kind], id=state))
            full = dict(example, process=graph)
            sample("16_of_16", full, scope=cases["cases"][0]["input"])
            graph["transitions"] = [t for t in graph["transitions"] if t["condition"] != "TR_LOAD_CANCEL_UPLOADED"]
            assert len(graph["transitions"]) == len(arcs) - 1
            sample("15_of_16", full, "graph.reference_edges", scope=cases["cases"][0]["input"])
            graph["transitions"].append(graph["transitions"][0])
            sample("duplicate_16", full, "graph.reference_edges", scope=cases["cases"][1]["input"])
            samples = "'" + json.dumps(rows, ensure_ascii=False).replace("'", "''") + "'::jsonb"
            contract = json.dumps(cases["mandatory"]["collections"], separators=(",", ":"))
            if '"collections":' + contract not in delta:
                raise RuntimeError("Align the mandatory paths with the reference package")
            test = test.replace("-- QUALITY_SAMPLES", samples)
            psql(name, test.replace("-- FUNCTIONS", "\n".join(dependencies) + "\nCREATE OR REPLACE FUNCTION" + candidate + "\n" + delta))
            qualified_profile_delta = required
            print("PROFILE_REQUIRED_PG17 PASS rollback=true", [(s["execution"], s["expected"]) for s in rows], flush=True)
            print("PROFILE_SAME_CONTEXT_PG17 PASS rollback=true", flush=True)
        qualified_not_due = None
        if any(path.endswith(("_lf_profile_deliverable_not_due_v1.sql", "deliverable_not_due_pg17.sql")) for path in relevant):
            qualified_not_due, = MIG.glob("*_lf_profile_deliverable_not_due_v1.sql")
            psql(name, deliverable_not_due_sql())
            print("PROFILE_DELIVERABLE_NOT_DUE_PG17 PASS rollback=true", flush=True)
        if any(path.endswith(("_lf_profile_dimensions_v1.sql", "_lf_profile_dimensions_pinned_cutover_v1.sql", "_lf_profile_dimensions_step50_gate_v1.sql", "profile_dimensions_step70_pg17.sql")) for path in relevant):
            psql(name, profile_dimensions_step70_sql())
            print("PROFILE_DIMENSIONS_STEP70_PG17 PASS rollback=true", flush=True)
        fixture = HERE / "base_pg17.sql"
        if not fixture.is_file():
            raise RuntimeError("NUCLEO_CI_BASE_MISSING")
        psql(name, fixture.read_text())
        # SALY legadas existen en producción pero no en la dependencia sintética base.
        # Sólo PG17 aislado: reproducir las 14 fuentes antes de las migraciones gobernadas.
        replay = replay_paths(relevant)
        if any("_lf_nucleo_saly_14_candidatas_v1.sql" in p.name for p in replay):
            saly_fixture = HERE / "saly_am_14_fixture_pg17.sql"
            if not saly_fixture.is_file():
                raise RuntimeError("SALY_AM14_PG17_SOURCE_FIXTURE_MISSING")
            psql(name, saly_fixture.read_text())
            print("SALY_AM14_PG17_SOURCE_SEEDED 14/14", flush=True)
        if any("_lf_nucleo_f0_vocab36_enums_v1.sql" in p.name for p in replay):
            f0_fixture = HERE / "f0_vocab36_fixture_pg17.sql"
            if not f0_fixture.is_file():
                raise RuntimeError("F0_VOCAB36_PG17_FIXTURE_MISSING")
            psql(name, f0_fixture.read_text())
            print("F0_VOCAB36_PG17_SCHEMA_SEEDED", flush=True)
        if any("_lf_nucleo_dpig03_contrato_lectura_v1.sql" in p.name for p in replay):
            dpig03_fixture = HERE / "dpig03_legacy_oracle_pg17.sql"
            if not dpig03_fixture.is_file():
                raise RuntimeError("DPIG03_ORACLE_FIXTURE_MISSING")
            psql(name, dpig03_fixture.read_text())
        replayed_names = [p.name for p in replay]
        d07_learning_replayed = False
        # P5b includes its own EKB write. Its full preflight needs the P4/P5a
        # predecessors and the R2 fixture installed by the receiver replay.
        # Replaying the same migration early as a data packet observes a different schema.
        additional_learning = tuple(p for p in replay
            if not p.name.endswith("_lf_harness_agent_receiver_v1.sql")
            and (pipeline_ekb_packet(p) or p.name.endswith(("_lf_front_a2_ekb_verified_findings_v1.sql", "_lf_profile_same_context_judge_v1.sql"))))
        live_validation = next((p for p in replay if p.name.endswith("_lf_d06_live_validation_v1.sql")), None)
        occurrence = next((p for p in replay if p.name.endswith("_lf_d06_recorder_occurrence_v1.sql")), None)
        recorder_shadow = next((p for p in replay if p.name.endswith("_lf_d06_recorder_shadow_v1.sql")), None)
        wait_age = next((p for p in replay if p.name.endswith('_lf_d06_ci_wait_age_producer_v1.sql')), None)
        creator_read = next((p for p in replay if p.name.endswith("_lf_harness_p5_creator_read_evidence_v1.sql")), None)
        if creator_read is not None:
            predecessor, = MIG.glob("*_lf_harness_p5_creator_admission_v1.sql")
            if predecessor not in replay:
                raise RuntimeError("P5C_READ_ADMISSION_PREDECESSOR_REQUIRED")
        creator_admission = next((p for p in replay if p.name.endswith("_lf_harness_p5_creator_admission_v1.sql")), None)
        receiver_migration = next((p for p in replay if p.name.endswith("_lf_harness_agent_receiver_v1.sql")), None)
        if creator_admission is not None and receiver_migration is None:
            raise RuntimeError("P5C_CREATOR_RECEIVER_PREDECESSOR_REQUIRED")
        agent_migration = next((p for p in replay if p.name.endswith("_lf_harness_agent_component_v1.sql")), None)
        if any(path.endswith(("_lf_d07_ekb_order_v1.sql", "/d07_ekb_pg17.sql")) for path in relevant):
            additional_learning += (current07,)
        terminal_claim = next((p for p in replay if p.name.endswith("_lf_harness_dispatch_terminal_reconciliation_v1.sql")), None)
        exact_claim = next((p for p in replay if p.name.endswith("_lf_d07_dispatch_claim_exact_v1.sql")), None)
        recorded_step = next((p for p in replay if p.name.endswith("_lf_d07_recorded_step_recovery_v1.sql")), None)
        required_skill = next((p for p in replay if p.name.endswith("_lf_d06_required_skill_v1.sql")), None)
        child_operation = next((p for p in replay if p.name.endswith("_lf_d06_child_operations_closed_v1.sql")), None)
        # When this PR qualifies the autonomous publication, preserve the exact
        # preimage for the established MN2 campaign, then replay the actual
        # migration (rollback and commit) before the final LF/SALY regression.
        mn2_autonomous = [p for p in replay if p.name.endswith("_lf_nucleo_plataforma_aplicabilidad_autonoma_v1.sql")]
        mn2_campaign = "sandbox/lf_contract_gate_test/nucleo_ci/mn2_applicability_pg17.sql" in relevant
        if len(mn2_autonomous) > 1:
            raise RuntimeError("MN2_AUTONOMOUS_MIGRATION_NOT_UNIQUE")
        for path in replay:
            if mn2_campaign and path in mn2_autonomous:
                continue
            print(f"NUCLEO_CI_REPLAY {path.name}", flush=True)
            if path.name.endswith("_lf_saly_module_context_v1.sql"):
                # The dispatcher preimage and the real guarded migration run in a fresh PG17 database.
                db = "revision_" + uuid.uuid4().hex
                psql(name, f"CREATE DATABASE {db}")
                try:
                    setup, cases = (HERE / "saly_module_context_pg17.sql").read_text().split("-- CANDIDATE")
                    psql(name, setup, database=db)
                    psql(name, path.read_text(), database=db)
                    psql(name, cases, database=db)
                    print("SALY_MODULE_CONTEXT_PG17_PASS", flush=True)
                finally:
                    psql(name, f"DROP DATABASE {db}")
                continue
            if path.name.endswith("_lf_profile_typed_context_v1.sql"):
                # #6967: replay both published predecessors; then run the exact guarded candidate.
                module, = MIG.glob("*_lf_saly_module_context_v1.sql")
                ad, = MIG.glob("*_lf_saly_ad_piece_context_v1.sql")
                module_setup, module_cases = (HERE / "saly_module_context_pg17.sql").read_text().split("-- CANDIDATE")
                ad_setup, ad_cases = (HERE / "saly_ad_piece_context_pg17.sql").read_text().split("-- CANDIDATE")
                setup, cases = (HERE / "profile_typed_context_pg17.sql").read_text().split("-- CANDIDATE")
                cases, real_source_cases = cases.split("-- Real-source stage integration:")
                source_bytes = (ROOT / "docs/harness/consumo/saly_admin_empresas_corporaciones.md").read_bytes()
                assert hashlib.sha256(source_bytes).hexdigest() == "dfde869f509e55b74d137aa1a0286e3e516a67ad1d31902aef5e84fed3d4ea7e"
                assert hashlib.sha1(b"blob " + str(len(source_bytes)).encode() + b"\x00" + source_bytes).hexdigest() == "c7b501a48fce95110d870e6b1ee4b27d15e18a0f"

                # Only incorrect foreign-kind routing expectations change. All old positive and
                # negative cases still run, including receipts, budget and source drift.
                old_expectation = "->>'status' IS DISTINCT FROM 'LF'"
                new_expectation = "->>'status' IS DISTINCT FROM 'BLOCKED'"
                assert module_cases.count(old_expectation) == 1 and ad_cases.count(old_expectation) == 2
                for label, checks in (
                        ("MODULE_REGRESSION", module_cases.replace(old_expectation, new_expectation)),
                        ("AD_REGRESSION", ad_cases.replace(old_expectation, new_expectation)),
                        ("TYPED_CONTEXT", cases)):
                    db = "typed_ctx_" + uuid.uuid4().hex
                    psql(name, f"CREATE DATABASE {db}")
                    try:
                        psql(name, module_setup, database=db)
                        psql(name, module.read_text(), database=db)
                        psql(name, ad_setup, database=db)
                        psql(name, ad.read_text(), database=db)
                        psql(name, setup, database=db)
                        load_published_discovery(name, db)
                        psql(name, path.read_text(), database=db)
                        psql(name, checks, database=db)
                        if label == "TYPED_CONTEXT":
                            # Two independent PG17 sessions contend for one execution and one source.
                            # The first holds the transaction open; the second must wait and reuse its pin.
                            from concurrent.futures import ThreadPoolExecutor
                            call = """SELECT public.lf_profile_execution_channel_context_v1(
                                execution_id,'{}',manifest->'router_profile_handoff')->>'status'
                                FROM public.lf_operation_execution WHERE execution_id='dynamic-race';"""
                            with ThreadPoolExecutor(max_workers=2) as pool:
                                first = pool.submit(psql, name, "BEGIN;"+call+"SELECT pg_sleep(4);COMMIT;", database=db)
                                for _ in range(25):
                                    sleeping = psql(name, "SELECT count(*) FROM pg_stat_activity WHERE datname=current_database() AND wait_event='PgSleep';", database=db)
                                    if int(sleeping.stdout.strip()) > 0:
                                        break
                                    time.sleep(0.1)
                                else:
                                    raise RuntimeError("PROFILE_PROGRESSIVE_FIRST_SESSION_NOT_OBSERVED")
                                second = pool.submit(psql, name, call, database=db)
                                for _ in range(20):
                                    waiting = psql(name, "SELECT count(*) FROM pg_stat_activity WHERE datname=current_database() AND wait_event_type='Lock';", database=db)
                                    if int(waiting.stdout.strip()) > 0:
                                        break
                                    time.sleep(0.1)
                                else:
                                    raise RuntimeError("PROFILE_PROGRESSIVE_CONTENTION_NOT_OBSERVED")
                                assert "READY" in first.result().stdout.splitlines()
                                assert "READY" in second.result().stdout.splitlines()
                            psql(name, """DO $race$ BEGIN
                              IF (SELECT count(*) FROM public.lf_capability_binding
                                  WHERE execution_id='dynamic-race' AND capability_code='FIXTURE_NEW_SOURCE'
                                    AND binding_state='PINNED' AND step_count_at_bind=5 AND rebind_count=0)<>1
                              OR (SELECT count(*) FROM public.lf_capability_binding WHERE execution_id='dynamic-race')<>1
                              THEN RAISE EXCEPTION 'PROFILE_PROGRESSIVE_CONCURRENCY_FAIL'; END IF;
                            END $race$;""", database=db)
                            print("PROFILE_PROGRESSIVE_CONTEXT_PG17_PASS 6/6 (same-stage cursor port; concurrent first-use/retry)", flush=True)
                            psql(name, "-- Real-source stage integration:" + real_source_cases, database=db)
                            print("PROFILE_CONTEXT_REAL_SOURCE_STAGE_PG17_PASS", flush=True)
                        print(f"PROFILE_TYPED_CONTEXT_PG17_PASS {label}", flush=True)
                    finally:
                        psql(name, f"DROP DATABASE {db}")
                continue
            if path.name.endswith(("_lf_profile_business_context_v1.sql", "_lf_profile_context_lf_home_document_source_v1.sql")):
                # Reuse the published context/qualification fixture for an immutable new data source.
                document_source = path.name.endswith("_lf_profile_context_lf_home_document_source_v1.sql")
                business, = MIG.glob("*_lf_profile_business_context_v1.sql")
                # Every typed-context decision again on the new function, then the business cases.
                module, = MIG.glob("*_lf_saly_module_context_v1.sql")
                ad, = MIG.glob("*_lf_saly_ad_piece_context_v1.sql")
                typed, = MIG.glob("*_lf_profile_typed_context_v1.sql")
                module_setup = (HERE / "saly_module_context_pg17.sql").read_text().split("-- CANDIDATE")[0]
                ad_setup = (HERE / "saly_ad_piece_context_pg17.sql").read_text().split("-- CANDIDATE")[0]
                typed_setup, typed_cases = (HERE / "profile_typed_context_pg17.sql").read_text().split("-- CANDIDATE")
                setup, cases = (HERE / "profile_business_context_pg17.sql").read_text().split("-- CANDIDATE")
                db = "business_ctx_" + uuid.uuid4().hex
                psql(name, f"CREATE DATABASE {db}")
                try:
                    for text in (module_setup, module.read_text(), ad_setup, ad.read_text(), typed_setup):
                        psql(name, text, database=db)
                    load_published_discovery(name, db)
                    for text in (typed.read_text(), setup, business.read_text()):
                        psql(name, text, database=db)
                    if document_source:
                        # Verify the exact already-existing evidence blob; never execute its old patch.
                        source = subprocess.check_output(["git", "show", "ad2cef36d4012ebfebf8c9e7b307325428bdd4c9:supabase/migrations/20261222153600_lf_product_document_context_v1.sql"], cwd=ROOT)
                        assert hashlib.sha256(source).hexdigest() == "fe2ab440de8aa27ce14af6461cc2166a16757776a6942178d9634c7495c271f8"
                        assert hashlib.sha1(b"blob " + str(len(source)).encode() + b"\x00" + source).hexdigest() == "9d0464b3a2f09ad7d07eaf7393b0ba0b153b7f78"
                        # Parameterize only the isolated test vector, not the runtime or judge.
                        ordinary, real = typed_cases.split("-- Real-source stage integration:")
                        psql(name, ordinary, database=db)
                        target = path.stem
                        actor = "EXEC-DB-TRAIN-PR6969-" + target[:14] + "-R10003"
                        psql(name, f"""INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,target_type,target_repo,target_code,target_path)
                          VALUES('{actor}','ACTUALIZACION_DB_LF','IN_PROGRESS',
                          '{{"producer":"lf-migration-merge-train","pr":"6969","train_run_id":"10003"}}','MIGRATION',
                          'cristhianlujan/claude-persona-lf-patch','{target}','supabase/migrations/{target}.sql');""", database=db)
                        psql(name, path.read_text(), database=db)
                        swaps = (
                            ("PROFILE_CONTEXT_SOURCE_SALY_ADMIN_DOCUMENT", "PROFILE_CONTEXT_SOURCE_LF_HOME_DOCUMENT"),
                            ("ref constant text:='docs/harness/consumo/saly_admin_empresas_corporaciones.md';", "ref constant text:='H-021';"),
                            ("'target_hint',ref", "'target_hint','LF H-021 REQ_HOME_01 y REQ_HOME_02, documentos candidatos V2 de mayo de 2026'"),
                            ("'business','SALY','profile_code','PROFILE_TEST_A'", "'business','LF','profile_code','PROFILE_TEST_A'"),
                            ("'{business}','\"LF\"'", "'{business}','\"SALY\"'"),
                            ("c7b501a48fce95110d870e6b1ee4b27d15e18a0f", "9d0464b3a2f09ad7d07eaf7393b0ba0b153b7f78"),
                            ("dfde869f509e55b74d137aa1a0286e3e516a67ad1d31902aef5e84fed3d4ea7e", "fe2ab440de8aa27ce14af6461cc2166a16757776a6942178d9634c7495c271f8"),
                            ("'DOCUMENTARY_PROPOSAL_ONLY'", "'CANDIDATO V2 · mayo 2026 · pendiente legal'"),
                        )
                        for before, after in swaps:
                            if real.count(before) != 1:
                                raise RuntimeError("PROFILE_DOCUMENT_TEST_ANCHOR_DRIFT:" + before)
                            real = real.replace(before, after)
                        psql(name, "-- Real-source stage integration:" + real, database=db)
                        print("PROFILE_LF_DOCUMENT_SOURCE_PG17_PASS reuse=CANONICAL_QUALIFICATION stages=45,47,50,70", flush=True)
                    else:
                        psql(name, typed_cases, database=db)
                    psql(name, cases, database=db)
                    print("PROFILE_BUSINESS_CONTEXT_PG17_PASS typed regression + business cases", flush=True)
                    modules, = MIG.glob("*_lf_profile_business_modules_v1.sql")
                    port, module_cases = (HERE / "profile_business_modules_pg17.sql").read_text().split("-- CANDIDATE")
                    for text in (port, modules.read_text(), module_cases):
                        psql(name, text, database=db)
                    print("PROFILE_BUSINESS_MODULES_PG17_PASS", flush=True)
                    subjects, = MIG.glob("*_lf_profile_registered_subjects_v1.sql")
                    port, subject_cases = (HERE / "profile_registered_subjects_pg17.sql").read_text().split("-- CASES")
                    for text in (port, subjects.read_text(), subject_cases):
                        psql(name, text, database=db)
                    print("PROFILE_REGISTERED_SUBJECTS_PG17_PASS", flush=True)
                    port, cases = (HERE / "profile_dimensions_context_pg17.sql").read_text().split("-- CANDIDATE")
                    for text in (port, profile_dimensions_sql(1, 2), cases):
                        psql(name, text, database=db)
                    print("PROFILE_DIMENSIONS_CONTEXT_PG17_PASS", flush=True)
                finally:
                    psql(name, f"DROP DATABASE {db}")
                continue
            if path.name.endswith(tuple(ISOLATED_CASES)):
                case_file, code = next(v for k, v in ISOLATED_CASES.items() if path.name.endswith(k))
                case = runpy.run_path(str(HERE / case_file))
                psql(name, f"CREATE DATABASE {case['DATABASE']}")
                try:
                    def query(sql, **values):
                        names = [arg for key, value in values.items() for arg in ("-v", f"{key}={value}")]
                        done = run_cmd(["docker", "exec", "-i", name, "psql", "-X", "-U", "postgres", "-d", case["DATABASE"],
                                        "-v", "ON_ERROR_STOP=1", "-qAt", *names], data=sql, check=False)
                        if done.returncode:
                            raise RuntimeError(code + ":" + done.stderr[-1500:])
                        return done.stdout.strip()
                    case["qualify"](ROOT, query, path)
                finally:
                    psql(name, f"DROP DATABASE {case['DATABASE']}")
                continue
            if path.name.endswith(("_lf_profile_business_modules_v1.sql", "_lf_profile_registered_subjects_v1.sql")):
                # Executed above, each on top of its real predecessor.
                continue
            if path.name.endswith("_lf_saly_ad_piece_context_v1.sql"):
                # Real predecessor, real candidate, and the module cases again on top of the candidate.
                predecessor, = MIG.glob("*_lf_saly_module_context_v1.sql")
                module_setup, module_cases = (HERE / "saly_module_context_pg17.sql").read_text().split("-- CANDIDATE")
                setup, cases = (HERE / "saly_ad_piece_context_pg17.sql").read_text().split("-- CANDIDATE")
                for label, checks in (("AD_PIECE", cases), ("MODULE_REGRESSION", module_cases)):
                    db = "ad_piece_" + uuid.uuid4().hex
                    psql(name, f"CREATE DATABASE {db}")
                    try:
                        psql(name, module_setup, database=db)
                        psql(name, predecessor.read_text(), database=db)
                        psql(name, setup, database=db)
                        psql(name, path.read_text(), database=db)
                        psql(name, checks, database=db)
                        print(f"SALY_AD_PIECE_CONTEXT_PG17_PASS {label}", flush=True)
                    finally:
                        psql(name, f"DROP DATABASE {db}")
                continue
            if path.name.endswith("_lf_profile_revision_compatibility_v1.sql"):
                # All preimages and the real guarded migration run in a fresh PG17 database.
                db = "revision_" + uuid.uuid4().hex
                psql(name, f"CREATE DATABASE {db}")
                try:
                    setup, cases = (HERE / "revision_compatibility_pg17.sql").read_text().split("-- CANDIDATE")
                    pre = (HERE / "revision_compatibility_sources_pg17.sql").read_text()
                    psql(name, setup + pre, database=db)
                    psql(name, path.read_text(), database=db)
                    psql(name, cases, database=db)
                    print("PROFILE_REVISION_COMPATIBILITY_PG17_PASS", flush=True)
                finally:
                    psql(name, f"DROP DATABASE {db}")
                continue
            if path.name.endswith(("_lf_profile_skill_scope_v1.sql", "_lf_profile_catalog_policy_v1.sql")):
                db = "skill_scope_" + uuid.uuid4().hex
                psql(name, f"CREATE DATABASE {db}")
                try:
                    psql(name, skill_scope_sql(path), database=db)
                    print("SKILL_SCOPE_PG17_PASS", flush=True)
                finally:
                    psql(name, f"DROP DATABASE {db}")
                continue
            if path.name.endswith("_lf_d06_step_failure_v1.sql"):
                # The nucleus replay database lacks the live recorder, bridge and D07.
                # Apply the complete migration, including all five guards and revokes,
                # against the pinned sources in a sibling database, then test the ports.
                db = "step_failure_" + uuid.uuid4().hex
                psql(name, f"CREATE DATABASE {db}")
                try:
                    source = path.read_text()
                    pre = (HERE / "step_failure_preimages_pg17.sql").read_text()
                    setup, cases = (HERE / "step_failure_pg17.sql").read_text().split("-- SOURCE")
                    decision = source.split("-- BEGIN RECORDER FAILURE")[1].split("-- END RECORDER FAILURE")[0]
                    psql(name, setup + pre + "COMMIT;", database=db)
                    psql(name, source, database=db)
                    psql(name, "BEGIN;" + cases.replace("-- DECISION", decision), database=db)
                    print("D06_STEP_FAILURE_PG17_PASS", flush=True)
                finally:
                    psql(name, f"DROP DATABASE {db}")
                continue
            if re.fullmatch(r"\d{14}_lf_component_fact_producer_d03_consume_v1\.sql", path.name):
                replay_fact_producer_d03_registry(path)
                continue
            if re.fullmatch(r"\d{14}_lf_creator_flexible_r08_v1\.sql", path.name):
                run_creator_flexible_r08(path)
                continue
            if path.name.endswith("_lf_normative_direct_consumption_v1.sql"):
                psql(name, "CREATE SCHEMA IF NOT EXISTS private;")
            # The actual governed stage catalog is not part of the Núcleo-only
            # replay. Hydrate only its exact DDL/seed in isolated PG17, never a
            # second production catalog. Drop only the disposable source fixture.
            if path.name.endswith("_lf_nucleo_plataforma_stage_nodes_v1.sql"):
                stage_sources = list(MIG.glob("*_lf_harness_lifecycle_generic_v1.sql"))
                if len(stage_sources) != 1:
                    raise RuntimeError("MN3_STAGE_SOURCE_NOT_UNIQUE")
                stage_text = stage_sources[0].read_text()
                start = "CREATE TABLE private.lf_lifecycle_stages_v1("
                end = "-- 2. Step -> stage"
                if stage_text.count(start) != 1 or stage_text.count(end) != 1:
                    raise RuntimeError("MN3_STAGE_SOURCE_ANCHOR")
                # A Harness lifecycle extension in the same PR already replayed the real stage source.
                stage_present = psql(name, "SELECT to_regclass('private.lf_lifecycle_stages_v1') IS NOT NULL;").stdout.strip() != "f"
                if stage_present and stage_sources[0].name not in replayed_names:
                    raise RuntimeError("MN3_STAGE_FIXTURE_ALREADY_PRESENT")
                if not stage_present:
                    psql(name, "CREATE SCHEMA IF NOT EXISTS private;\n" + stage_text[stage_text.index(start):stage_text.index(end)])
                stage_sql = path.read_text().rstrip()
                if not stage_sql.startswith("--") or stage_sql.count("\nBEGIN;") != 1 or not stage_sql.endswith("\nCOMMIT;"):
                    raise RuntimeError("MN3_STAGE_TRANSACTION_BOUNDARY")
                before = psql(name, "SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM plataforma.nucleo_nodos n;").stdout
                if str(path.relative_to(ROOT)) in relevant:
                    trial = psql(name, stage_sql[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                    print(trial.stdout + trial.stderr, flush=True)
                    if trial.returncode or "MN3_STAGE_NODES_PASS 13/13" not in trial.stderr or psql(name, "SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM plataforma.nucleo_nodos n;").stdout != before:
                        raise RuntimeError("MN3_STAGE_ROLLBACK_FAILED")
                    mutant_sql = stage_sql.replace("\nBEGIN;", "\nBEGIN;\nUPDATE private.lf_lifecycle_stages_v1 SET nucleo_nodo='ETAPA.ZZT_WRONG' WHERE stage='E1';", 1)
                    mutant = psql(name, mutant_sql, check=False)
                    if not mutant.returncode or "MN3_STAGE_SOURCE_DRIFT" not in mutant.stderr or psql(name, "SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM plataforma.nucleo_nodos n;").stdout != before:
                        raise RuntimeError("MN3_STAGE_SOURCE_MUTATION_FAILED")
                    print("MN3_STAGE_ROLLBACK_AND_SOURCE_MUTATION_PASS", flush=True)
                stage_replay = psql(name, stage_sql, check=False)
                print(stage_replay.stdout + stage_replay.stderr, flush=True)
                if stage_replay.returncode or "MN3_STAGE_NODES_PASS 13/13" not in stage_replay.stderr:
                    raise RuntimeError("MN3_STAGE_REPLAY_FAILED")
                if psql(name, "SELECT count(*) FROM plataforma.nucleo_nodos WHERE codigo LIKE 'ETAPA.%';").stdout.strip() != "13":
                    raise RuntimeError("MN3_STAGE_COMMITTED_READBACK_FAILED")
                print("MN3_STAGE_COMMITTED_READBACK_PASS 13/13", flush=True)
                if not stage_present:
                    psql(name, "DROP TABLE private.lf_lifecycle_stages_v1;")
                continue
            # A consumer migration outside the Núcleo replays on the minimal LF execution surface, with a
            # synthetic Train execution for its exact file name so its own authority block runs unchanged.
            migration_text = path.read_text(encoding="utf-8")
            normative_replay = ("CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(" in migration_text
                                and "private.lf_evidence_resolver_registry_v1" in migration_text
                                and "plataforma.nucleo_regla_versiones" in migration_text)
            if not normative_replay and not CORE_NAME.fullmatch(path.name) and "lf_router_downstream_authority_validate_v1" in migration_text:
                psql(name, (HERE / "harness_consumer_pg17.sql").read_text())
                code = path.name[:-4]
                psql(name, "INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) "
                     f"VALUES ('EXEC-DB-TRAIN-PR1-{code[:14]}-R1','ACTUALIZACION_DB_LF','MIGRATION','{code}','cristhianlujan/claude-persona-lf-patch',"
                     f"'supabase/migrations/{path.name}','IN_PROGRESS','{{\"producer\":\"lf-migration-merge-train\",\"pr\":\"1\",\"train_run_id\":\"1\"}}') ON CONFLICT DO NOTHING;")
            if "_lf_nucleo_piloto_publicacion_2_v1.sql" in path.name:
                # Preserve original DP-IG-03 legacy-only cases on their original
                # screen before publication; after replay run them on unaffected 43.
                base_test = psql(name, (HERE / "dpig03_lectura_pg17.sql").read_text(), check=False)
                print(base_test.stdout + base_test.stderr, flush=True)
                if base_test.returncode or base_test.stderr.count("DPIG03_TEST_PASS ") != 14 or "DPIG03_ROLLBACK_PASS 14/14" not in base_test.stderr:
                    raise RuntimeError("PILOT_PRE_PUBLICATION_DPIG03_FAILED")
                # Exact migration under outer rollback before replaying its commit.
                snapshot = """SELECT jsonb_build_object(
                  'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                  'core',(SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM lf_ops.nucleo_reglas n),
                  'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones v),
                  'eval',(SELECT jsonb_agg(to_jsonb(e) ORDER BY id) FROM lf_ops.nucleo_evaluaciones e),
                  'history',(SELECT jsonb_agg(to_jsonb(d) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones d));"""
                prior = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("PILOT_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("PILOT_PASS ") != 10
                        or trial.stderr.count("PILOT_PUBLISHED ") != 2
                        or trial.stderr.count("PILOT_DEPRECATED_TEST ") != 2
                        or psql(name, snapshot).stdout != prior):
                    raise RuntimeError("PILOT_OUTER_ROLLBACK_FAILED")
                print("PILOT_OUTER_ROLLBACK_PASS exact baseline, 10/10", flush=True)
            if "_lf_nucleo_m1_candidatas_v1.sql" in path.name:
                psql(name, (HERE / "m1_source_fixture_pg17.sql").read_text())
                snapshot = """SELECT jsonb_build_object(
                  'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.v_reglas_compat_v1 r),
                  'core',(SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM lf_ops.nucleo_reglas n),
                  'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones v),
                  'facts',(SELECT jsonb_agg(to_jsonb(h) ORDER BY codigo) FROM lf_ops.nucleo_hechos h),
                  'vocab',(SELECT jsonb_agg(to_jsonb(v) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario v),
                  'eval',(SELECT jsonb_agg(to_jsonb(e) ORDER BY id) FROM lf_ops.nucleo_evaluaciones e));"""
                prior = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M1_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("M1_PROPOSE ") != 6 or trial.stderr.count("M1_EVALUATE ") != 6 or "M1_NEGATIVE_FIXED_COMMISSION" not in trial.stderr or "M1_PASS 6/6" not in trial.stderr or psql(name, snapshot).stdout != prior:
                    raise RuntimeError("M1_OUTER_ROLLBACK_FAILED")
                print("M1_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m1_juicios_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'apps',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones r),
                    'juicios',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r));"""
                prior = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M1_JUDGE_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("M1_JUDGE_RESULT ") != 6
                        or trial.stderr.count("M1_JUDGE_PASS ") != 1
                        or psql(name, snapshot).stdout != prior):
                    raise RuntimeError("M1_JUDGE_OUTER_ROLLBACK_FAILED")
                print("M1_JUDGE_OUTER_ROLLBACK_PASS exact baseline, six honest DEVOLVER", flush=True)
            if "_lf_saly_procesos_ekb_hallazgos_v1.sql" in path.name:
                # Fixture EKB solo para esta migracion, sin red ni datos productivos.
                psql(name, (HERE / "saly_ekb_hallazgos_fixture_pg17.sql").read_text())
                candidate = path.read_text()
                h1 = "SALY-PROCESOS-PANTALLA-CANAL-PENDIENTE-20261123-001"
                h2 = "SALY-PROCESOS-MODULO-NODOS-AUSENTES-20261123-001"
                query = ("SELECT count(*)||'|'||min(frecuencia)||'|'||max(frecuencia) "
                         "FROM transversal.error_knowledge WHERE codigo IN ('" + h1 + "','" + h2 + "');")
                # Positivo: ambas altas; ROLLBACK real elimina ambas.
                trial = psql(name, "BEGIN;\n" + candidate + "\n" + query + "\nROLLBACK;\n", check=False)
                if trial.returncode or "2|1|1" not in trial.stdout.splitlines() or "SALY_EKB_HALLAZGOS_2_2_PASS" not in trial.stderr:
                    raise RuntimeError("SALY_EKB_PG17_INSERT_OR_ROLLBACK_FAILED " + trial.stderr)
                if psql(name, "SELECT count(*) FROM transversal.error_knowledge;").stdout.strip() != "0":
                    raise RuntimeError("SALY_EKB_PG17_FIRST_ROLLBACK_RESIDUE")
                # Recurrencia exacta: H1 preexistente aumenta 2->3; H2 entra nueva.
                seed = ("INSERT INTO transversal.error_knowledge"
                        "(codigo,categoria,titulo,frecuencia,estado) VALUES ('" + h1 + "',"
                        "'QA','QA existente',2,'ACTIVO');\n")
                again = psql(name, "BEGIN;\n" + seed + candidate + "\n" +
                             "SELECT frecuencia FROM transversal.error_knowledge WHERE codigo='" + h1 + "';\n" +
                             "SELECT frecuencia FROM transversal.error_knowledge WHERE codigo='" + h2 + "';\n" +
                             "ROLLBACK;\n", check=False)
                if again.returncode or again.stdout.splitlines().count("3") != 1 or again.stdout.splitlines().count("1") != 1:
                    raise RuntimeError("SALY_EKB_PG17_RECURRENCE_FAILED " + again.stderr)
                if psql(name, "SELECT count(*) FROM transversal.error_knowledge;").stdout.strip() != "0":
                    raise RuntimeError("SALY_EKB_PG17_SECOND_ROLLBACK_RESIDUE")
                print("SALY_EKB_PG17_INSERT_RECURRENCE_ROLLBACK_PASS 2/2", flush=True)
            if "_lf_nucleo_m1_c03_revision_v2.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                prior = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M1_C03_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or "M1_C03_TESTS_PASS 7/7" not in trial.stderr
                        or "M1_C03_STALE_REPLAY_REJECTED" not in trial.stderr
                        or "M1_C03_V2_PASS" not in trial.stderr
                        or psql(name, snapshot).stdout != prior):
                    raise RuntimeError("M1_C03_ROLLBACK_OR_NEGATIVE_FAILED")
                print("M1_C03_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m1_5_revisiones_v2.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'apps',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M1_FIVE_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("M1_FIVE_CASES ") != 5
                        or trial.stderr.count("M1_FIVE_V2_RESULT ") != 5
                        or "M1_FIVE_V2_PASS 5/5" not in trial.stderr
                        or psql(name, snapshot).stdout != before):
                    raise RuntimeError("M1_FIVE_ROLLBACK_OR_TEST_FAILED")
                print("M1_FIVE_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m2_offers_candidatas_v1.sql" in path.name:
                fixture_sql = (HERE / "m2_53_fixture_pg17.sql").read_text()
                seeded = psql(name, fixture_sql)
                if "M2_PG17_SOURCE_FIXTURE 53" not in seeded.stderr:
                    raise RuntimeError("M2_PG17_SOURCE_FIXTURE_FAIL")
                print("M2_PG17_SOURCE_SEEDED 53 synthetic-only", flush=True)
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'apps',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M2_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("M2_CASES ") != 6
                        or trial.stderr.count("M2_CANDIDATE ") != 6
                        or "M2_PASS 6/6 candidate-only" not in trial.stderr
                        or psql(name, snapshot).stdout != before):
                    raise RuntimeError("M2_ROLLBACK_OR_NEGATIVE_FAILED")
                print("M2_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m3_financial_candidatas_v1.sql" in path.name:
                seed = psql(name, (HERE / "m3_16_fixture_pg17.sql").read_text())
                if "M3_PG17_SOURCE_FIXTURE 16" not in seed.stderr:
                    raise RuntimeError("M3_PG17_SOURCE_FIXTURE_FAILED")
                print("M3_PG17_SOURCE_SEEDED 16 synthetic-only", flush=True)
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'apps',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M3_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("M3_CASES ") != 5
                        or trial.stderr.count("M3_CANDIDATE ") != 5
                        or "M3_PASS 5/5 candidate-only" not in trial.stderr
                        or psql(name, snapshot).stdout != before):
                    raise RuntimeError("M3_ROLLBACK_OR_NEGATIVE_FAILED")
                print("M3_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m4_security_candidatas_v1.sql" in path.name:
                seeded = psql(name, (HERE / "m4_112_fixture_pg17.sql").read_text())
                if "M4_PG17_SOURCE_FIXTURE 112" not in seeded.stderr:
                    raise RuntimeError("M4_SOURCE_FIXTURE_FAILED")
                print("M4_PG17_SOURCE_SEEDED 112 synthetic-only", flush=True)
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'apps',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,nodo) FROM lf_ops.nucleo_aplicaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M4_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("M4_CASES ") != 8
                        or trial.stderr.count("M4_CANDIDATE ") != 8
                        or "M4_PASS 8/8 candidate-only" not in trial.stderr
                        or psql(name, snapshot).stdout != before):
                    raise RuntimeError("M4_ROLLBACK_OR_NEGATIVE_FAILED")
                print("M4_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m4b_otp_session_rate_candidatas_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M4B_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("M4B_CASES ") != 8 or trial.stderr.count("M4B_CANDIDATE ") != 8 or "M4B_PASS 8/8 candidate-only" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("M4B_ROLLBACK_OR_CASES_FAILED")
                print("M4B_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m2_lote2_siete_grupos_candidatas_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M2L2_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("M2L2_CASES ") != 7 or trial.stderr.count("M2L2_CANDIDATE ") != 7 or "M2L2_PASS 7/7 candidate-only" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("M2L2_ROLLBACK_OR_CASES_FAILED")
                print("M2L2_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_m4c_b2b_auth_candidatas_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'tests',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'eval',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("M4C_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("M4C_CASES ") != 8 or trial.stderr.count("M4C_CANDIDATE ") != 8 or "M4C_PASS 8/8 candidate-only" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("M4C_ROLLBACK_OR_CASES_FAILED")
                print("M4C_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_piloto_cinco_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("PILOT_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("PILOT_RESULT ") != 5 or "PILOT_PASS 5/5 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("PILOT_ROLLBACK_OR_RESULTS_FAILED")
                print("PILOT_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda1_diez_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA1_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("TANDA1_RESULT ") != 10 or "TANDA1_PASS 10/10 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("TANDA1_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA1_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda2_nueve_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA2_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("TANDA2_RESULT ") != 9 or "TANDA2_PASS 9/9 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("TANDA2_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA2_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda3_ocho_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA3_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("TANDA3_RESULT ") != 8 or "TANDA3_PASS 8/8 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("TANDA3_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA3_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda4_ocho_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA4_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("TANDA4_RESULT ") != 8 or "TANDA4_PASS 8/8 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("TANDA4_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA4_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda5_ocho_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA5_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("TANDA5_RESULT ") != 8 or "TANDA5_PASS 8/8 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("TANDA5_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA5_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda6_siete_juicios_seis_auto_y_revision_v4.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'proofs',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA6_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("TANDA6_RESULT ") != 7 or
                    trial.stderr.count("TANDA6_V4_RESULT ") != 1 or
                    "TANDA6_PASS 7/7 judged" not in trial.stderr or
                    psql(name, snapshot).stdout != before):
                    raise RuntimeError("TANDA6_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA6_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_tanda7_reg_chk_004_v4_juicio_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'proofs',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("TANDA7_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("TANDA7_RESULT ") != 1 or
                    "TANDA7_PASS 1/1 judged" not in trial.stderr or
                    psql(name, snapshot).stdout != before):
                    raise RuntimeError("TANDA7_ROLLBACK_OR_RESULTS_FAILED")
                print("TANDA7_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_reg_chk_007_revision_v2_candidata_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'proofs',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("CHK007_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("CHK007_V2_RESULT ") != 1 or
                    "CHK007_V2_PASS candidate only" not in trial.stderr or
                    psql(name, snapshot).stdout != before):
                    raise RuntimeError("CHK007_ROLLBACK_OR_RESULTS_FAILED")
                print("CHK007_OUTER_ROLLBACK_PASS exact baseline", flush=True)
            if "_lf_nucleo_security_s1c01_candidata_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("S1_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("S1_RESULT ")!=1 or "S1_PASS 8/8 candidate only" not in trial.stderr or psql(name,snapshot).stdout!=before:
                    raise RuntimeError("S1_ROLLBACK_FAILED")
                print("S1_OUTER_ROLLBACK_PASS exact baseline",flush=True)
            if "_lf_nucleo_reg_chk_007_revision_v3_operativa_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'proofs',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("CHK007_V3_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("CHK007_V3_RESULT ")!=1 or
                    "CHK007_V3_HASH_NEGATIVE_PASS" not in trial.stderr or
                    "CHK007_V3_PASS 11/11" not in trial.stderr or
                    psql(name,snapshot).stdout != before):
                    raise RuntimeError("CHK007_V3_ROLLBACK_FAILED")
                print("CHK007_V3_OUTER_ROLLBACK_PASS exact baseline",flush=True)
            if "_lf_nucleo_tanda8_dos_juicios_publicacion_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object('legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name,snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;")!=1:
                    raise RuntimeError("TANDA8_BOUNDARY")
                trial = psql(name,source[:-len("COMMIT;")]+"ROLLBACK;\n",check=False)
                print(trial.stdout+trial.stderr,flush=True)
                if (trial.returncode or trial.stderr.count("TANDA8_RESULT ")!=2 or
                    "TANDA8_PASS 2/2 judged" not in trial.stderr or
                    psql(name,snapshot).stdout!=before):
                    raise RuntimeError("TANDA8_ROLLBACK_FAILED")
                print("TANDA8_OUTER_ROLLBACK_PASS exact baseline",flush=True)
            if "_lf_nucleo_security_cinco_candidatas_s1c02_s1c06_v1.sql" in path.name:
                snapshot = """SELECT jsonb_build_object(
                    'legacy',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.reglas r),
                    'core',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones r),
                    'proofs',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version,n) FROM lf_ops.nucleo_regla_pruebas r),
                    'facts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM lf_ops.nucleo_hechos r),
                    'vocab',(SELECT jsonb_agg(to_jsonb(r) ORDER BY familia,hecho) FROM lf_ops.nucleo_familia_vocabulario r),
                    'judges',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_juicios r),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM lf_ops.nucleo_evaluaciones r),
                    'deprec',(SELECT jsonb_agg(to_jsonb(r) ORDER BY regla,version) FROM lf_ops.nucleo_deprecaciones r),
                    'ekb',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM public.lf_error_knowledge r));"""
                before = psql(name,snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("SECURITY_NEW_BOUNDARY")
                trial = psql(name,source[:-len("COMMIT;")]+"ROLLBACK;\n",check=False)
                print(trial.stdout+trial.stderr,flush=True)
                if (trial.returncode or trial.stderr.count("SECURITY_NEW_RESULT ")!=5 or
                    "SECURITY_NEW_PASS 5/5" not in trial.stderr or
                    psql(name,snapshot).stdout!=before):
                    raise RuntimeError("SECURITY_NEW_ROLLBACK_FAILED")
                print("SECURITY_NEW_OUTER_ROLLBACK_PASS exact baseline",flush=True)
            if re.fullmatch(r"\d{14}_.+", path.name) and path.name[15:] == "lf_saly_onboarding_errores_funcionales_v1.sql":
                psql(name, (HERE / "saly_onb_errores_catalogo_fixture_pg17.sql").read_text())
                snapshot = "SELECT coalesce(jsonb_agg(to_jsonb(e) ORDER BY codigo),'[]'::jsonb) FROM saly.errores_catalogo e;"
                before = psql(name, snapshot).stdout
                if before.strip() != "[]":
                    raise RuntimeError("SALY_ONB_ERRORS_FIXTURE_NOT_EMPTY")
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("SALY_ONB_ERRORS_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or "SALY_ONB_ERRORS_DRAFT 71" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("SALY_ONB_ERRORS_ROLLBACK_FAILED")
                print("SALY_ONB_ERRORS_ROLLBACK_PASS 71/71", flush=True)
            if path.name[15:] == "lf_saly_nucleo_juicios_componente_tanda10_v1.sql":
                snapshot = """SELECT jsonb_build_object(
                    'rules',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM saly.nucleo_reglas r),
                    'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM saly.nucleo_regla_versiones v),
                    'judges',(SELECT jsonb_agg(to_jsonb(j) ORDER BY id) FROM saly.nucleo_juicios j),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(e) ORDER BY id) FROM saly.nucleo_evaluaciones e),
                    'decisions',(SELECT jsonb_agg(to_jsonb(d) ORDER BY id) FROM saly.nucleo_decisiones d));"""
                before = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("SALY_COMPONENT_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if trial.returncode or trial.stderr.count("SALY_COMPONENT_RESULT ") != 10 or "SALY_COMPONENT_PASS 10/10 judged" not in trial.stderr or psql(name, snapshot).stdout != before:
                    raise RuntimeError("SALY_COMPONENT_ROLLBACK_FAILED")
                print("SALY_COMPONENT_OUTER_ROLLBACK_PASS", flush=True)
            if "_lf_nucleo_instancia_plataforma_v1.sql" in path.name:
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;"):
                    raise RuntimeError("PLATAFORMA_TRANSACTION_BOUNDARY")
                rollback_trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(rollback_trial.stdout + rollback_trial.stderr, flush=True)
                if rollback_trial.returncode or psql(name, "SELECT to_regnamespace('plataforma') IS NULL;").stdout.strip() != "t":
                    raise RuntimeError("PLATAFORMA_MIGRATION_ROLLBACK_FAILED")
                print("PLATAFORMA_MIGRATION_ROLLBACK_PASS", flush=True)
            if "_lf_nucleo_plataforma_zero_cost_only_v1.sql" in path.name:
                # Certify the empty platform baseline before inserting its first real rule.
                candidate = (HERE / "plataforma_instance_pg17.sql").read_text()
                positive = psql(name, candidate, check=False)
                print(positive.stdout + positive.stderr, flush=True)
                if (positive.returncode or positive.stderr.count("PLATAFORMA_CORE_PASS ") != 7
                        or "PLATAFORMA_RLS_PASS 23/23" not in positive.stderr
                        or "PLATAFORMA_ISOLATION_STRUCTURE_PASS" not in positive.stderr
                        or "PLATAFORMA_LIFECYCLE_ISOLATION_PASS" not in positive.stderr):
                    raise RuntimeError("PLATAFORMA_CANDIDATE_TEST_FAILED")
                clean = "SELECT NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas) AND NOT EXISTS(SELECT 1 FROM plataforma.nucleo_familias) AND NOT EXISTS(SELECT 1 FROM plataforma.nucleo_autoridades);"
                if psql(name, clean).stdout.strip() != "t":
                    raise RuntimeError("PLATAFORMA_ROLLBACK_RESIDUE")
                marker = "DO $test$"
                if candidate.count(marker) != 1:
                    raise RuntimeError("PLATAFORMA_MUTATION_ANCHOR")
                mutant = candidate.replace(marker, "ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT zzt_external_fk FOREIGN KEY(campo_id) REFERENCES saly.campos(id);\n" + marker)
                negative_platform = psql(name, mutant, check=False)
                print(negative_platform.stdout + negative_platform.stderr, flush=True)
                if not negative_platform.returncode or "PLATAFORMA_EXTERNAL_FK" not in negative_platform.stderr:
                    raise RuntimeError("PLATAFORMA_MUTANT_NOT_DETECTED")
                if psql(name, clean).stdout.strip() != "t" or psql(name, "SELECT NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='zzt_external_fk');").stdout.strip() != "t":
                    raise RuntimeError("PLATAFORMA_NEGATIVE_ROLLBACK_RESIDUE")
                print("PLATAFORMA_PG17_PASS 7/7 core suites; RLS 23/23; lifecycle isolation; external FK rejected; rollback clean", flush=True)
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;"):
                    raise RuntimeError("ZERO_COST_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or "ZERO_COST_PROPOSAL_PASS 14/14" not in trial.stderr
                        or "ZERO_COST_PACKAGE_HASH a877252559e7aa647d26fdeafb72bbcda45d3b1a150d4f7ac948849ab0755b65" not in trial.stderr
                        or "ZERO_COST_PROMOTION_PASS " not in trial.stderr):
                    raise RuntimeError("ZERO_COST_ROLLBACK_TRIAL_FAILED")
                if psql(name, "SELECT NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='ZERO_COST_ONLY');").stdout.strip() != "t":
                    raise RuntimeError("ZERO_COST_ROLLBACK_RESIDUE")
                print("ZERO_COST_OUTER_ROLLBACK_PASS", flush=True)
            if "_lf_nucleo_plataforma_native_executor_v1.sql" in path.name:
                native_source = path.read_text().rstrip()
                if not native_source.endswith("\nCOMMIT;"):
                    raise RuntimeError("NATIVE_TRANSACTION_BOUNDARY")
                native_trial = psql(name, native_source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(native_trial.stdout + native_trial.stderr, flush=True)
                if (native_trial.returncode or "NATIVE_PROPOSAL_PASS 22/22" not in native_trial.stderr
                        or "NATIVE_PACKAGE_HASH 13930165c23ad66117b868232c2ff5012589d75bbeb97ceb910c41a3967401f5" not in native_trial.stderr
                        or "NATIVE_PROMOTION_PASS " not in native_trial.stderr):
                    raise RuntimeError("NATIVE_ROLLBACK_TRIAL_FAILED")
                if psql(name, "SELECT NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='NATIVE_EXECUTOR_PROVENANCE') AND EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='ZERO_COST_ONLY' AND estado='VIGENTE');").stdout.strip() != "t":
                    raise RuntimeError("NATIVE_ROLLBACK_RESIDUE")
                print("NATIVE_OUTER_ROLLBACK_PASS", flush=True)
            if "_lf_nucleo_plataforma_source_resolution_v1.sql" in path.name:
                source_resolution = path.read_text().rstrip()
                if not source_resolution.endswith("\nCOMMIT;"):
                    raise RuntimeError("SOURCE_TRANSACTION_BOUNDARY")
                source_trial = psql(name, source_resolution[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(source_trial.stdout + source_trial.stderr, flush=True)
                if (source_trial.returncode or "SOURCE_PROPOSAL_PASS SOURCE_AUTHORITY_RESOLUTION 16/16" not in source_trial.stderr
                        or "SOURCE_PROPOSAL_PASS NO_ZIP_MIGRATIONS 17/17" not in source_trial.stderr
                        or source_trial.stderr.count("SOURCE_PACKAGE_HASH ") != 2
                        or source_trial.stderr.count("SOURCE_PROMOTION_PASS ") != 2):
                    raise RuntimeError("SOURCE_ROLLBACK_TRIAL_FAILED")
                if psql(name, "SELECT count(*)=0 FROM plataforma.nucleo_reglas WHERE codigo IN ('SOURCE_AUTHORITY_RESOLUTION','NO_ZIP_MIGRATIONS');").stdout.strip() != "t":
                    raise RuntimeError("SOURCE_ROLLBACK_RESIDUE")
                print("SOURCE_OUTER_ROLLBACK_PASS", flush=True)
            if "_lf_nucleo_plataforma_exigibilidad_continuidad_v2.sql" in path.name:
                timing_sql = path.read_text().rstrip()
                if not timing_sql.endswith("\nCOMMIT;"):
                    raise RuntimeError("TIMING_TRANSACTION_BOUNDARY")
                timing_trial = psql(name, timing_sql[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(timing_trial.stdout + timing_trial.stderr, flush=True)
                if (timing_trial.returncode or timing_trial.stderr.count("EXEC_RULE_PACKAGE_HASH ") != 11
                        or timing_trial.stderr.count("EXEC_RULE_PROPOSAL_PASS ") != 11
                        or timing_trial.stderr.count("EXIGIBILITY_PACKAGE_HASH ") != 4
                        or timing_trial.stderr.count("EXIGIBILITY_PROPOSAL_PASS ") != 4
                        or timing_trial.stderr.count("TIMING_PROMOTION_PASS ") != 15):
                    raise RuntimeError("TIMING_ROLLBACK_TRIAL_FAILED")
                if psql(name, "SELECT count(*)=4 AND count(*) FILTER(WHERE version=1 AND estado='PUBLICADA' AND vigente_hasta IS NULL)=4 FROM plataforma.nucleo_regla_versiones;").stdout.strip() != "t":
                    raise RuntimeError("TIMING_ROLLBACK_RESIDUE")
                print("TIMING_OUTER_ROLLBACK_PASS", flush=True)
            if "_lf_nucleo_plataforma_construction_safeguards_v1.sql" in path.name:
                # Synthetic PG17 source fixture only: exact readback values from canonical ADRs.
                # This proves source binding behavior, not live authority.
                psql(name, """CREATE SCHEMA IF NOT EXISTS transversal;
CREATE TABLE transversal.decision_log (adr text PRIMARY KEY, estado text NOT NULL, decision text NOT NULL);
INSERT INTO transversal.decision_log VALUES
('ADR-EKB-007','vigente','Todo trabajo operativo o handoff comienza verificando herramientas y scopes mediante discovery y una operación mínima real. El agente no puede asumir ni disponibilidad ni ausencia de acceso.'),
('ADR-EKB-035','vigente','Ante defectos cuya causa o solución no esté demostrada, separar obligatoriamente HYPOTHESIS → ISOLATED_EXPERIMENT → VERIFIED/REJECTED → IMPLEMENTATION → REGRESSION → AUDIT. No modificar código productivo por una solución plausible. Para el frente OCR/visión, los 12 casos observados funcionan como microbenchmark causal fijo y sólo una técnica que demuestre mejora de familia sin regresiones pasa a implementación.');""")
                safeguards_sql = path.read_text().rstrip()
                if not safeguards_sql.endswith("\nCOMMIT;"):
                    raise RuntimeError("SAFEGUARDS_TRANSACTION_BOUNDARY")
                fingerprint_query = """SELECT jsonb_build_object('rules',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM plataforma.nucleo_reglas r),'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v),'facts',(SELECT jsonb_agg(to_jsonb(h) ORDER BY codigo) FROM plataforma.nucleo_hechos h),'families',(SELECT jsonb_agg(to_jsonb(f) ORDER BY codigo) FROM plataforma.nucleo_familias f),'authorities',(SELECT jsonb_agg(to_jsonb(a) ORDER BY codigo) FROM plataforma.nucleo_autoridades a),'vocab',(SELECT jsonb_agg(to_jsonb(v) ORDER BY familia,hecho) FROM plataforma.nucleo_familia_vocabulario v));"""
                before = psql(name, fingerprint_query).stdout.strip()
                if psql(name, "SELECT count(*)=15 FROM plataforma.nucleo_reglas WHERE estado='VIGENTE';").stdout.strip() != "t":
                    raise RuntimeError("SAFEGUARDS_WRONG_BASELINE")
                authority_negative = safeguards_sql.replace("BEGIN;\n", "BEGIN;\nUPDATE transversal.decision_log SET decision=decision||' alterada' WHERE adr='ADR-EKB-007';\n", 1)
                negative = psql(name, authority_negative, check=False)
                if not negative.returncode or "SAFEGUARDS_ADR_NOT_CURRENT" not in negative.stderr:
                    raise RuntimeError("SAFEGUARDS_AUTHORITY_MUTATION_NOT_REJECTED")
                if psql(name, fingerprint_query).stdout.strip() != before:
                    raise RuntimeError("SAFEGUARDS_NEGATIVE_RESIDUE")
                trial = psql(name, safeguards_sql[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("SAFEGUARDS_PACKAGE_HASH ") != 28
                        or trial.stderr.count("SAFEGUARDS_PROPOSAL_PASS ") != 28
                        or trial.stderr.count("SAFEGUARDS_PROMOTION_PASS ") != 28):
                    raise RuntimeError("SAFEGUARDS_TRIAL_FAILED")
                observed_cases = [line.split()[-1] for line in trial.stderr.splitlines()
                                  if "NOTICE:  SAFEGUARDS_PROPOSAL_PASS " in line]
                if (len(observed_cases) != 28 or any(int(c.split("/")[0]) != int(c.split("/")[1]) for c in observed_cases)
                        or sum(int(c.split("/")[0]) for c in observed_cases) != 370):
                    raise RuntimeError("SAFEGUARDS_CASE_CENSUS_MISMATCH")
                if psql(name, fingerprint_query).stdout.strip() != before:
                    raise RuntimeError("SAFEGUARDS_OUTER_ROLLBACK_RESIDUE")
                print("SAFEGUARDS_OUTER_ROLLBACK_PASS 28 promotions / 370 cases / 114 missing facts; authority tampering rejected", flush=True)
            if "_lf_nucleo_plataforma_construction_safeguards_v1.sql" in path.name:
                before_safeguards_predecessors = psql(name, """SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v;""").stdout.strip()
            # Final MN2 delta: exact transaction rollback and isolated commit, no new consumer activation.
            mn2_final_focal = (path.name.endswith("_lf_nucleo_plataforma_aplicabilidad_final_v1.sql")
                               and str(path.relative_to(ROOT)) in relevant)
            if mn2_final_focal:
                snapshot = """SELECT jsonb_build_object(
                    'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v),
                    'tests',(SELECT jsonb_agg(to_jsonb(t) ORDER BY regla,version,n) FROM plataforma.nucleo_regla_pruebas t),
                    'judgments',(SELECT jsonb_agg(to_jsonb(j) ORDER BY id) FROM plataforma.nucleo_juicios j),
                    'evaluations',(SELECT jsonb_agg(to_jsonb(e) ORDER BY id) FROM plataforma.nucleo_evaluaciones e));"""
                prior = psql(name, snapshot).stdout
                source = path.read_text().rstrip()
                if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                    raise RuntimeError("MN2_FINAL_TRANSACTION_BOUNDARY")
                trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
                print(trial.stdout + trial.stderr, flush=True)
                if (trial.returncode or trial.stderr.count("MN2_FINAL_PUBLISHED ") != 2
                        or "MN2_FINAL_PUBLICATION_PASS rules=2 cases=23 current=43" not in trial.stderr
                        or psql(name, snapshot).stdout != prior):
                    raise RuntimeError("MN2_FINAL_OUTER_ROLLBACK_FAILED")
                print("MN2_FINAL_OUTER_ROLLBACK_PASS 2/2, 23/23", flush=True)
            # A cross-module producer migration needs the existing Harness
            # source projection as well as the actual Núcleo catalog. Do not
            # drop it from replay or synthesize a successful normative receipt.
            migration_sql = path.read_text(encoding="utf-8")
            if path.name.endswith("_lf_d06_package_enforcement_v1.sql"):
                p3b_source = (HERE.parent / "transversal_assets/d06_package_enforcement_v1.sql").read_text(encoding="utf-8").strip()
                if migration_sql.split("-- BEGIN EXACT P3 CONSUMER (parity verified in PG17)\n")[1].split("\n-- END EXACT P3 CONSUMER")[0].strip() != p3b_source:
                    raise RuntimeError("D06_P3B_CONSUMER_SOURCE_DRIFT")
                hydrate_p3b_transition_replay_dependencies(name)
            # Resolve declared DDL predecessor by unique source suffix and
            # chronological order. No PR/hash, runtime writes or fake receipt.
            marker = "-- LF_NORMATIVE_REPLAY_DDL_PREDECESSOR:"
            declarations = [line for line in migration_sql.splitlines()
                            if line.startswith(marker)]
            if declarations:
                if len(declarations) != 1:
                    raise RuntimeError("NORMATIVE_REPLAY_PREDECESSOR_DECLARATION_NOT_UNIQUE")
                match = re.fullmatch(re.escape(marker) + r" (lf_[a-z0-9_]+)", declarations[0])
                if not match:
                    raise RuntimeError("NORMATIVE_REPLAY_PREDECESSOR_DECLARATION_INVALID")
                predecessor = match.group(1)
                sources = list(MIG.glob("*_" + predecessor + ".sql"))
                if len(sources) != 1 or sources[0].name >= path.name:
                    raise RuntimeError("NORMATIVE_REPLAY_PREDECESSOR_SOURCE_UNRESOLVED")
                hydrate_normative_producer_replay_dependencies(name, materializer_predecessor=predecessor)
            elif ("CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(" in migration_sql
                    and "private.lf_evidence_resolver_registry_v1" in migration_sql
                    and "plataforma.nucleo_regla_versiones" in migration_sql):
                hydrate_normative_producer_replay_dependencies(name)
                if "lf_router_downstream_authority_validate_v1" in migration_sql:
                    # Existing isolated Train transport fixture, after the full schema.
                    transport = (HERE / "harness_consumer_pg17.sql").read_text()
                    authority_start = "CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_validate_v1("
                    if transport.count(authority_start) != 1:
                        raise RuntimeError("NORMATIVE_REPLAY_TRAIN_FIXTURE_SOURCE_UNRESOLVED")
                    psql(name, transport[transport.index(authority_start):])
                    code = path.stem
                    fixture_pr = str(uuid.uuid4().int % (10**12) + 1)
                    fixture_run = str(uuid.uuid4().int % (10**12) + 1)
                    fixture_id = "EXEC-DB-TRAIN-PR" + fixture_pr + "-" + code[:14] + "-R" + fixture_run
                    manifest = {"producer": "lf-migration-merge-train", "pr": fixture_pr,
                                "train_run_id": fixture_run, "fixture_only": True, "effect_authority": False}
                    values = [fixture_id, "ACTUALIZACION_DB_LF", "MIGRATION", code,
                              git("config", "--get", "remote.origin.url").strip(), str(path.relative_to(ROOT)),
                              "IN_PROGRESS", json.dumps(manifest), fixture_id]
                    psql(name, "INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,"
                         "target_repo,target_path,status,manifest,created_by_execution_id) VALUES ("
                         + ",".join(sql_literal(x) for x in values) + ");")
            r2_business = path.name.endswith("_lf_nucleo_rule_business_v1.sql")
            if r2_business:
                # Reduced core replay ends at #6041. Restore the exact two published successors.
                previous, = MIG.glob("*_lf_profile_same_context_judge_v1.sql")
                source = previous.read_text()
                start = source.rindex("GRANT lf_governance_owner_v3 TO postgres")
                psql(name, "BEGIN;\n" + source[start:])
            r_p2 = path.name.endswith("_lf_nucleo_rules_as_data_oidc_v1.sql")
            if r_p2:
                psql(name, (ROOT / "supabase/tests/lf_nucleo_rules_oidc_dependencies_pg17.sql").read_text(encoding="utf-8"))
            r_p1 = path.name.endswith("_lf_nucleo_rules_as_data_p1_v1.sql")
            r_p1b = path.name.endswith("_lf_nucleo_rules_as_data_p1b_v1.sql")
            if r_p1 or r_p1b:
                r_p1_snapshot = """SELECT jsonb_build_object(
                    'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v),
                    'applications',(SELECT jsonb_agg(to_jsonb(a) ORDER BY regla,nodo) FROM plataforma.nucleo_aplicaciones a),
                    'rules',(SELECT jsonb_agg(to_jsonb(r) ORDER BY codigo) FROM plataforma.nucleo_reglas r));"""
                r_p1_before = psql(name, r_p1_snapshot).stdout.strip()
            if path.name.endswith("_lf_harness_p5_creator_agent_v1.sql") or path in (live_validation, wait_age, agent_migration, recorder_shadow, exact_claim, recorded_step, occurrence, terminal_claim, receiver_migration, creator_admission, creator_read, required_skill, child_operation):
                # Executed below after #6058 on the full native clone.
                continue
            if path.name.endswith(("_lf_profile_private_semantic_rejection_v1.sql", "_lf_profile_semantic_retry_v1.sql",)):
                # Applied from the exact candidate source in the existing D06/D07 clone.
                continue
            if path.name.endswith(("_lf_profile_dimensions_v1.sql", "_lf_profile_dimensions_pinned_cutover_v1.sql", "_lf_profile_dimensions_step50_gate_v1.sql")):
                # Se prueban con sus funciones publicadas: paso 45 y paso 70, arriba.
                continue
            if path in (qualified_profile_delta, qualified_not_due):
                # Already applied with the exact step-70 predecessor and drift check
                # in profile_judge_pg17.sql. The reduced catalog has no profile judge.
                continue
            if path in additional_learning:
                # Replay exact data with the actual writer on the full native clone.
                continue
            if path.name.endswith("_lf_d07_ci_learning_v1.sql"):
                # The reduced Núcleo DB has no full pipeline EKB writer substrate.
                # Replay this exact migration on the existing full native clone,
                # with the original writer, gate-negative and idempotence readback.
                # Do not replace the writer or omit migration execution.
                bridge=runpy.run_path(str(HERE/"d07_return_pg17.py"))
                bridge["qualify"](name,ROOT,psql,live_validation,wait_age,agent_migration,recorder_shadow,additional_learning=additional_learning,exact_claim=exact_claim,recorded_step=recorded_step,occurrence=occurrence,terminal_claim=terminal_claim,receiver_migration=receiver_migration,creator_admission=creator_admission,creator_read=creator_read,required_skill=required_skill,child_operation=child_operation)
                d07_learning_replayed = True
                print("D07_LEARNING_MIGRATION_REPLAY_PASS exact_source=true isolated_clone=true",flush=True)
                continue
            if path.name.endswith("_lf_nucleo_saly_aprobacion_perfil_v1.sql"):
                before_perfil = psql(name, OTHER_BUSINESS_SQL).stdout.strip()
            replay,recovery = replay_governed_migration(
                name,path,migration_sql,admitted=admitted_recovery)
            if replay.returncode:
                # A repaired sandbox artifact is not an exact-HEAD PASE PASS.
                # The admitted port owns continuation and independent revalidation.
                replay.check_returncode()
            r2_event = path.name.endswith("_lf_nucleo_business_event_v1.sql")
            if path.name.endswith("_lf_nucleo_saly_aprobacion_perfil_v1.sql"):
                source = (ROOT / "supabase/tests/lf_nucleo_saly_aprobacion_perfil_pg17.sql").read_text(encoding="utf-8")
                probe = psql(name, source.replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(60), 1), check=False)
                print(probe.stdout + probe.stderr, flush=True)
                if probe.returncode or "AP PASS" not in probe.stderr:
                    raise RuntimeError("NUCLEO_APROBACION_PERFIL_PG17: corregir el caso indicado y repetir la prueba")
                others = psql(name, OTHER_BUSINESS_SQL).stdout.strip()
                if others != before_perfil:
                    raise RuntimeError("NUCLEO_APROBACION_PERFIL_REGRESION: lf_ops o plataforma cambiaron")
                print("NUCLEO_APROBACION_PERFIL_PG17 PASS lf_ops=igual plataforma=igual", flush=True)
            if path.name.endswith("_lf_nucleo_modulos_v1.sql"):
                source = (ROOT / "supabase/tests/lf_nucleo_modulos_pg17.sql").read_text(encoding="utf-8")
                probe = psql(name, source.replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(60), 1), check=False)
                print(probe.stdout + probe.stderr, flush=True)
                if probe.returncode or "MO PASS" not in probe.stderr:
                    raise RuntimeError("NUCLEO_MODULOS_PG17: corregir el caso indicado y repetir la prueba")
            if path.name.endswith("_lf_nucleo_programado_v1.sql"):
                source = (ROOT / "supabase/tests/lf_nucleo_programado_pg17.sql").read_text(encoding="utf-8")
                for schema in ("lf_ops", "saly", "plataforma"):
                    probe = psql(name, source.replace("@SCHEMA@", schema), check=False)
                    print(probe.stderr, flush=True)
                    if probe.returncode or probe.stderr.count("PG_OK " + schema + " ") != 20:
                        raise RuntimeError("NUCLEO_PROGRAMADO_PG17 " + schema + ": corregir el caso indicado y repetir la prueba")
            if path.name.endswith("_lf_nucleo_programado_via_v1.sql"):
                modulos = (ROOT / "supabase/tests/lf_nucleo_modulos_pg17.sql").read_text(encoding="utf-8")
                probe = psql(name, modulos.replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(60), 1), check=False)
                print(probe.stdout + probe.stderr, flush=True)
                if probe.returncode or "MO PASS" not in probe.stderr:
                    raise RuntimeError("NUCLEO_MODULOS_PG17: la puerta ampliada cambió los módulos; conservar su comportamiento")
                source = (ROOT / "supabase/tests/lf_nucleo_programado_via_pg17.sql").read_text(encoding="utf-8")
                for schema in ("lf_ops", "saly", "plataforma"):
                    probe = psql(name, source.replace("@SCHEMA@", schema).replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(20), 1), check=False)
                    print(probe.stderr, flush=True)
                    if probe.returncode or probe.stderr.count("PV_OK " + schema + " ") != 12:
                        raise RuntimeError("NUCLEO_PROGRAMADO_VIA_PG17 " + schema + ": corregir el caso indicado y repetir la prueba")
            if path.name.endswith("_lf_nucleo_descartar_candidata_v1.sql"):
                source = (ROOT / "supabase/tests/lf_nucleo_descartar_candidata_pg17.sql").read_text(encoding="utf-8")
                for schema in ("lf_ops", "saly", "plataforma"):
                    probe = psql(name, source.replace("@SCHEMA@", schema).replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(20), 1), check=False)
                    print(probe.stderr, flush=True)
                    if probe.returncode or probe.stderr.count("DS_OK " + schema + " ") != 11:
                        raise RuntimeError("NUCLEO_DESCARTAR_PG17 " + schema + ": corregir el caso indicado y repetir la prueba")
            if path.name.endswith("_lf_nucleo_aviso_perfil_pantallas_v1.sql"):
                source = (ROOT / "supabase/tests/lf_nucleo_aviso_perfil_pantallas_pg17.sql").read_text(encoding="utf-8")
                probe = psql(name, source.replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(20), 1), check=False)
                print(probe.stderr, flush=True)
                if probe.returncode or probe.stderr.count("AV_OK ") != 11:
                    raise RuntimeError("NUCLEO_AVISO_PERFIL_PG17: corregir el caso indicado y repetir la prueba")
            if r2_business or r2_event:
                legacy = (ROOT / "supabase/tests/lf_nucleo_rules_oidc_pg17.sql").read_text()
                old = psql(name, legacy.replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(), 1))
                print("R2 legacy", old.stderr, flush=True)
                if "R_P2_PG17_PASS 12/12" not in old.stderr:
                    raise RuntimeError("R2_LEGACY: restaurar compatibilidad con P2 y repetir sus 12 casos")
                source = (ROOT / "supabase/tests/lf_nucleo_rule_business_pg17.sql").read_text()
                if r2_event:
                    contract = (ROOT / "supabase/tests/lf_nucleo_business_event_pg17.sql").read_text()
                    source = source.replace("ROLLBACK;", contract + "\nROLLBACK;")
                probe = psql(name, source.replace("BEGIN;", "BEGIN;\n" + r_p2_signed_fixture(10), 1))
                print(probe.stderr, flush=True)
                if "R2 PASS 14/14" not in probe.stderr:
                    raise RuntimeError("R2_INCOMPLETE: revisar el lote y repetir las 14 pruebas PG17")
            if r_p1:
                if psql(name, r_p1_snapshot).stdout.strip() != r_p1_before:
                    raise RuntimeError("R_P1_RULE_HISTORY_DRIFT")
                r_p1_test = ROOT / "supabase/tests/lf_rules_as_data_p1_pg17.sql"
                r_p1_result = psql(name, r_p1_test.read_text(encoding="utf-8"), check=False)
                print(r_p1_result.stdout + r_p1_result.stderr, flush=True)
                if (r_p1_result.returncode or "R_P1_E1_E2_E3_PG17_PASS 16/16" not in r_p1_result.stderr
                        or psql(name, r_p1_snapshot).stdout.strip() != r_p1_before):
                    raise RuntimeError("R_P1_PG17_OR_HISTORY_FAILED")
            if r_p1b:
                if psql(name, r_p1_snapshot).stdout.strip() != r_p1_before:
                    raise RuntimeError("R_P1B_RULE_HISTORY_DRIFT")
                r_p1b_result = psql(name, (ROOT / "supabase/tests/lf_rules_as_data_p1b_pg17.sql").read_text(encoding="utf-8"), check=False)
                print(r_p1b_result.stdout + r_p1b_result.stderr, flush=True)
                if (r_p1b_result.returncode or "R_P1B_PG17_PASS 29/29" not in r_p1b_result.stderr
                        or psql(name, r_p1_snapshot).stdout.strip() != r_p1_before):
                    raise RuntimeError("R_P1B_PG17_OR_HISTORY_FAILED")
            if r_p2:
                parser = run_cmd(["python3","-m","unittest","discover","-s",str(HERE.parent / "profile_execution_runtime"),"-p","test_profile_resume_issue_request.py"],check=False)
                print(parser.stdout+parser.stderr,flush=True)
                if parser.returncode:
                    raise RuntimeError("R_P2_ISSUE_PARSER_FAILED")
                source = (ROOT / "supabase/tests/lf_nucleo_rules_oidc_pg17.sql").read_text(encoding="utf-8")
                r_p2_result = psql(name, source.replace("BEGIN;", "BEGIN;\n"+r_p2_signed_fixture(),1), check=False)
                print(r_p2_result.stdout + r_p2_result.stderr, flush=True)
                if r_p2_result.returncode or "R_P2_PG17_PASS 12/12" not in r_p2_result.stderr:
                    raise RuntimeError("R_P2_PG17_FAILED")
            if path.name.endswith("_lf_nucleo_ci_observation_v1.sql"):
                # Hydrate the existing timestamp parser only if the isolated
                # catalog lacks it. Replay its exact prior source, not a
                # rewritten candidate validator or a substitute parser.
                if psql(name, "SELECT to_regprocedure('private.fn_lf_try_timestamptz(text)') IS NULL;").stdout.strip() == "t":
                    dependency = (ROOT / "sandbox/lf_contract_gate_test/PR93_V7_RUNTIME_BASE.sql").read_text(encoding="utf-8")
                    first = "create or replace function private.fn_lf_try_timestamptz(p_value text)"
                    if dependency.count(first) != 1:
                        raise RuntimeError("R_P2B_TIMESTAMP_DEPENDENCY_SOURCE_UNRESOLVED")
                    a = dependency.index(first)
                    b = dependency.index("$function$;", a) + len("$function$;")
                    psql(name, dependency[a:b])
                    print("R_P2B_TIMESTAMP_DEPENDENCY_HYDRATED exact prior source", flush=True)
                requests = [json.loads((HERE / "r_p2b" / file).read_text(encoding="utf-8"))
                            for file in ("ci_pending.json", "ci_stalled.json", "ci_rejected.json")]
                source = (ROOT / "supabase/tests/lf_nucleo_ci_observation_pg17.sql").read_text(encoding="utf-8")
                probe = psql(name, source.replace("BEGIN;", "BEGIN;\nSET LOCAL lf.r_p2b_requests = "
                             + sql_literal(json.dumps(requests, ensure_ascii=False)) + ";", 1), check=False)
                print(probe.stdout + probe.stderr, flush=True)
                common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
                report = common["ValidationReport"](("pg17", "coverage"), name="nucleo-ci-observation")
                report.check("pg17", probe.returncode == 0, "R_P2B_PG17_FAILED", {"action": "Correct the reported PG17 failure and rerun exact source"})
                report.check("coverage", "R_P2B_PG17_PASS 36/36" in probe.stderr, "R_P2B_CASES_INCOMPLETE",
                             {"action": "Execute every exact CI observation and proposal case"})
                report.raise_if_failed()
            if path.name.endswith("_lf_nucleo_rule_governed_judgement_v1.sql"):
                source = (ROOT / "supabase/tests/lf_nucleo_rule_governed_judgement_pg17.sql").read_text(encoding="utf-8")
                probe = psql(name, source.replace("BEGIN;", "BEGIN;\n"+r_p2_signed_fixture(),1), check=False)
                print(probe.stdout+probe.stderr, flush=True)
                common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
                report = common["ValidationReport"](("pg17","coverage"), name="nucleo-judgement")
                report.check("pg17", probe.returncode == 0, "R_P2A_PG17_FAILED", {"action":"Correct causal PG17 failure and rerun exact source"})
                report.check("coverage","R_P2A_PG17_PASS 7/7" in probe.stderr,"R_P2A_CASES_INCOMPLETE",{"action":"Execute all judgement cases"})
                report.raise_if_failed()
            if mn2_final_focal:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("MN2_FINAL_PUBLISHED ") != 2
                        or "MN2_FINAL_PUBLICATION_PASS rules=2 cases=23 current=43" not in replay.stderr):
                    raise RuntimeError("MN2_FINAL_COMMITTED_REPLAY_FAILED")
                committed = psql(name, """SELECT count(*)=43 AND count(*) FILTER(WHERE ficha->'aplicabilidad'->>'binding_state'='UNBOUND')=43
                    FROM plataforma.nucleo_regla_versiones WHERE estado='PUBLICADA' AND vigente_hasta IS NULL;""").stdout.strip()
                if committed != "t":
                    raise RuntimeError("MN2_FINAL_COMMITTED_READBACK_FAILED")
                print("MN2_FINAL_COMMITTED_READBACK_PASS 43/43 isolated", flush=True)
            if "_lf_nucleo_plataforma_construction_safeguards_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("SAFEGUARDS_PROMOTION_PASS ") != 28:
                    raise RuntimeError("SAFEGUARDS_COMMITTED_PROMOTION_COUNT")
                committed = psql(name, """SELECT count(*)=43 AND count(*) FILTER(WHERE plazo_dias=0 AND publicada_desde=exigible_desde)=43 FROM plataforma.nucleo_regla_versiones WHERE estado='PUBLICADA' AND vigente_hasta IS NULL;""").stdout.strip()
                if committed != "t":
                    raise RuntimeError("SAFEGUARDS_COMMITTED_READBACK_FAILED")
                import json
                old_versions = json.loads(before_safeguards_predecessors)
                after_versions = json.loads(psql(name, """SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v;""").stdout.strip())
                old_codes = {v["regla"] for v in old_versions}
                if [v for v in after_versions if v["regla"] in old_codes] != old_versions:
                    raise RuntimeError("SAFEGUARDS_PREDECESSOR_DRIFT")
                print("SAFEGUARDS_COMMITTED_READBACK_PASS 43 immediate; 15 predecessor rules preserved", flush=True)
            if path.name[15:] == "lf_saly_nucleo_juicios_componente_tanda10_v1.sql":
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("SALY_COMPONENT_RESULT ") != 10 or "SALY_COMPONENT_PASS 10/10 judged" not in replay.stderr:
                    raise RuntimeError("SALY_COMPONENT_REPLAY_FAILED")
                committed = psql(name, snapshot).stdout
                duplicate = psql(name, source, check=False)
                if duplicate.returncode == 0 or "SALY_COMPONENT_JUDGMENT_DUPLICATE" not in duplicate.stderr or psql(name, snapshot).stdout != committed:
                    raise RuntimeError("SALY_COMPONENT_DUPLICATE_GUARD_FAILED")
                print("SALY_COMPONENT_PG17_PASS 10/10; no promotion", flush=True)
            if re.fullmatch(r"\d{14}_.+", path.name) and path.name[15:] == "lf_saly_onboarding_errores_funcionales_v1.sql":
                print(replay.stdout + replay.stderr, flush=True)
                if "SALY_ONB_ERRORS_DRAFT 71" not in replay.stderr:
                    raise RuntimeError("SALY_ONB_ERRORS_REPLAY_FAILED")
                counts = psql(name, """SELECT count(*), count(DISTINCT codigo), count(*) FILTER (WHERE estado='BORRADOR' AND NOT vigente AND mapeo_proveedor='{}'::jsonb AND NOT reintentable AND http_status IS NULL), count(*) FILTER (WHERE codigo='SALY-RESUME-FAILED') FROM saly.errores_catalogo;""").stdout.strip()
                if counts != "71|71|71|0":
                    raise RuntimeError("SALY_ONB_ERRORS_READBACK_FAILED " + counts)
                committed = psql(name, snapshot).stdout
                duplicate = psql(name, source, check=False)
                if duplicate.returncode == 0 or "SALY_ONB_ERROR_ALREADY_EXISTS" not in duplicate.stderr or psql(name, snapshot).stdout != committed:
                    raise RuntimeError("SALY_ONB_ERRORS_DUPLICATE_GUARD_FAILED")
                print("SALY_ONB_ERRORS_PG17_PASS 71/71; duplicate rejected; catalog unchanged", flush=True)
            if "_lf_nucleo_security_cinco_candidatas_s1c02_s1c06_v1.sql" in path.name:
                print(replay.stdout+replay.stderr,flush=True)
                if replay.stderr.count("SECURITY_NEW_RESULT ")!=5 or "SECURITY_NEW_PASS 5/5" not in replay.stderr:
                    raise RuntimeError("SECURITY_NEW_REPLAY_FAILED")

            if "_lf_nucleo_tanda8_dos_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout+replay.stderr,flush=True)
                if replay.stderr.count("TANDA8_RESULT ")!=2 or "TANDA8_PASS 2/2 judged" not in replay.stderr:
                    raise RuntimeError("TANDA8_REPLAY_FAILED")

            if "_lf_nucleo_reg_chk_007_revision_v3_operativa_v1.sql" in path.name:
                print(replay.stdout + replay.stderr,flush=True)
                if replay.stderr.count("CHK007_V3_RESULT ")!=1 or "CHK007_V3_PASS 11/11" not in replay.stderr:
                    raise RuntimeError("CHK007_V3_REPLAY_FAILED")

            if "_lf_nucleo_security_s1c01_candidata_v1.sql" in path.name:
                print(replay.stdout + replay.stderr,flush=True)
                if replay.stderr.count("S1_RESULT ")!=1 or "S1_PASS 8/8 candidate only" not in replay.stderr:
                    raise RuntimeError("S1_REPLAY_FAILED")

            if "_lf_nucleo_reg_chk_007_revision_v2_candidata_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("CHK007_V2_RESULT ") != 1 or
                    "CHK007_V2_PASS candidate only" not in replay.stderr):
                    raise RuntimeError("CHK007_REPLAY_FAILED")

            if "_lf_nucleo_tanda7_reg_chk_004_v4_juicio_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("TANDA7_RESULT ") != 1 or
                    "TANDA7_PASS 1/1 judged" not in replay.stderr):
                    raise RuntimeError("TANDA7_REPLAY_FAILED")

            if "_lf_nucleo_tanda6_siete_juicios_seis_auto_y_revision_v4.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("TANDA6_RESULT ") != 7 or
                    replay.stderr.count("TANDA6_V4_RESULT ") != 1 or
                    "TANDA6_PASS 7/7 judged" not in replay.stderr):
                    raise RuntimeError("TANDA6_REPLAY_FAILED")

            if "_lf_nucleo_tanda5_ocho_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("TANDA5_RESULT ") != 8 or "TANDA5_PASS 8/8 judged" not in replay.stderr:
                    raise RuntimeError("TANDA5_REPLAY_FAILED")

            if "_lf_nucleo_tanda4_ocho_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("TANDA4_RESULT ") != 8 or "TANDA4_PASS 8/8 judged" not in replay.stderr:
                    raise RuntimeError("TANDA4_REPLAY_FAILED")

            if "_lf_nucleo_tanda3_ocho_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("TANDA3_RESULT ") != 8 or "TANDA3_PASS 8/8 judged" not in replay.stderr:
                    raise RuntimeError("TANDA3_REPLAY_FAILED")

            if "_lf_nucleo_tanda2_nueve_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("TANDA2_RESULT ") != 9 or "TANDA2_PASS 9/9 judged" not in replay.stderr:
                    raise RuntimeError("TANDA2_REPLAY_FAILED")

            if "_lf_nucleo_tanda1_diez_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("TANDA1_RESULT ") != 10 or "TANDA1_PASS 10/10 judged" not in replay.stderr:
                    raise RuntimeError("TANDA1_REPLAY_FAILED")

            if "_lf_nucleo_piloto_cinco_juicios_publicacion_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("PILOT_RESULT ") != 5 or "PILOT_PASS 5/5 judged" not in replay.stderr:
                    raise RuntimeError("PILOT_REPLAY_FAILED")

            if "_lf_nucleo_m4c_b2b_auth_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("M4C_CASES ") != 8 or replay.stderr.count("M4C_CANDIDATE ") != 8 or "M4C_PASS 8/8 candidate-only" not in replay.stderr:
                    raise RuntimeError("M4C_REPLAY_FAILED")

            if "_lf_nucleo_m2_lote2_siete_grupos_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("M2L2_CASES ") != 7 or replay.stderr.count("M2L2_CANDIDATE ") != 7 or "M2L2_PASS 7/7 candidate-only" not in replay.stderr:
                    raise RuntimeError("M2L2_REPLAY_FAILED")

            if "_lf_nucleo_m4b_otp_session_rate_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("M4B_CASES ") != 8 or replay.stderr.count("M4B_CANDIDATE ") != 8 or "M4B_PASS 8/8 candidate-only" not in replay.stderr:
                    raise RuntimeError("M4B_REPLAY_FAILED")

            if "_lf_nucleo_m4_security_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("M4_CASES ") != 8
                        or replay.stderr.count("M4_CANDIDATE ") != 8
                        or "M4_PASS 8/8 candidate-only" not in replay.stderr):
                    raise RuntimeError("M4_REPLAY_FAILED")
            if "_lf_nucleo_m3_financial_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("M3_CASES ") != 5
                        or replay.stderr.count("M3_CANDIDATE ") != 5
                        or "M3_PASS 5/5 candidate-only" not in replay.stderr):
                    raise RuntimeError("M3_REPLAY_FAILED")
            if "_lf_nucleo_m2_offers_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("M2_CASES ") != 6
                        or replay.stderr.count("M2_CANDIDATE ") != 6
                        or "M2_PASS 6/6 candidate-only" not in replay.stderr):
                    raise RuntimeError("M2_REPLAY_NOT_EVIDENCED")
            if "_lf_nucleo_m1_5_revisiones_v2.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if (replay.stderr.count("M1_FIVE_CASES ") != 5
                        or replay.stderr.count("M1_FIVE_V2_RESULT ") != 5
                        or "M1_FIVE_V2_PASS 5/5" not in replay.stderr):
                    raise RuntimeError("M1_FIVE_REPLAY_FAILED")
            if "_lf_nucleo_m1_c03_revision_v2.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if ("M1_C03_TESTS_PASS 7/7" not in replay.stderr
                        or "M1_C03_STALE_REPLAY_REJECTED" not in replay.stderr
                        or "M1_C03_V2_PASS" not in replay.stderr):
                    raise RuntimeError("M1_C03_REPLAY_MISSING_PASS")
            if "_lf_nucleo_m1_juicios_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("M1_JUDGE_RESULT ") != 6 or replay.stderr.count("M1_JUDGE_PASS ") != 1:
                    raise RuntimeError("M1_JUDGE_REPLAY_FAILED")
            if "_lf_nucleo_m1_candidatas_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if "M1_PASS 6/6" not in replay.stderr:
                    raise RuntimeError("M1_REPLAY_FAILED")
            if "_lf_nucleo_piloto_publicacion_2_v1.sql" in path.name:
                print(replay.stdout + replay.stderr, flush=True)
                if replay.stderr.count("PILOT_PASS ") != 10 or replay.stderr.count("PILOT_PUBLISHED ") != 2:
                    raise RuntimeError("PILOT_REPLAY_EVIDENCE_MISSING")

            if "_lf_nucleo_am_checkout_piloto_v1.sql" in path.name:
                lines = [line for line in replay.stderr.splitlines()
                         if "AM_CHECKOUT_RESULT " in line or "AM_CHECKOUT_NEGATIVE_" in line or "AM_CHECKOUT_PASS " in line]
                if sum("AM_CHECKOUT_RESULT " in line for line in lines) != 10 or sum("AM_CHECKOUT_NEGATIVE_HASH " in line for line in lines) != 10 or sum("AM_CHECKOUT_NEGATIVE_PUBLICATION " in line for line in lines) != 9 or sum("AM_CHECKOUT_PASS " in line for line in lines) != 1:
                    raise RuntimeError("AM_CHECKOUT_INCOMPLETE_REPLAY_EVIDENCE")
                print("\n".join(lines), flush=True)
            if "_lf_nucleo_am_checkout_revisiones_v2.sql" in path.name:
                lines = [line for line in replay.stderr.splitlines()
                         if "AM_V2_RESULT " in line or "AM_V2_PASS " in line]
                if sum("AM_V2_RESULT " in line for line in lines) != 8 or sum("AM_V2_PASS " in line for line in lines) != 1:
                    raise RuntimeError("AM_V2_INCOMPLETE_REPLAY_EVIDENCE")
                print("\n".join(lines), flush=True)
            if "_lf_nucleo_am_checkout_revisiones_v3.sql" in path.name:
                lines = [line for line in replay.stderr.splitlines()
                         if "AM_V3_RESULT " in line or "AM_V3_PASS " in line]
                if sum("AM_V3_RESULT " in line for line in lines) != 6 or sum("AM_V3_PASS " in line for line in lines) != 1:
                    raise RuntimeError("AM_V3_INCOMPLETE_REPLAY_EVIDENCE")
                print("\n".join(lines), flush=True)
            if "_lf_nucleo_f0_vocab36_enums_v1.sql" in path.name:
                lines = [line for line in replay.stderr.splitlines() if "F0_VOCAB_PASS " in line]
                if len(lines) != 1 or "36/36 familias" not in lines[0] or "25 CHECK, 94 valores" not in lines[0]:
                    raise RuntimeError("F0_VOCAB36_INCOMPLETE_REPLAY_EVIDENCE")
                print(lines[0], flush=True)
            if "_lf_nucleo_saly_14_candidatas_v1.sql" in path.name:
                lines = [line for line in replay.stderr.splitlines()
                         if "SALY_AM14_RESULT " in line or "SALY_AM14_PASS " in line]
                if sum("SALY_AM14_RESULT " in line for line in lines) != 14 or sum("SALY_AM14_PASS " in line for line in lines) != 1:
                    raise RuntimeError("SALY_AM14_INCOMPLETE_REPLAY_EVIDENCE")
                print("\n".join(lines), flush=True)
        # F4: verify committed TS against the real PostgreSQL-17 catalog; mutate a
        # family in the disposable DB under BEGIN/ROLLBACK and require drift detection.
        if any("_lf_nucleo_f4_tipos_constantes_v1.sql" in n for n in replayed_names):
            codegen = HERE / "f4_codegen.py"
            generated = ROOT / "sdk" / "lf_nucleo_catalog.generated.ts"
            if not codegen.is_file() or not generated.is_file():
                raise RuntimeError("F4_CODEGEN_SOURCE_MISSING")
            cmd = ["python3", str(codegen), "--verify", str(generated)]
            raw_catalog = psql(name, "SELECT lf_ops.f4_tipos_catalogo_v1();").stdout
            positive = run_cmd(cmd, data=raw_catalog, check=False)
            if positive.returncode != 0 or "F4_CODEGEN_PASS families=64 enum_groups=25 enum_values=94" not in positive.stdout:
                raise RuntimeError("F4_CODEGEN_PRODUCTION_SOURCE_MISMATCH " + positive.stderr)
            print(positive.stdout.strip(), flush=True)
            mutation = psql(name, """BEGIN;
              INSERT INTO lf_ops.nucleo_familias
                (codigo,dominio,origen,descripcion,estado,min_pruebas,tipo)
              VALUES ('F4_MUTANTE_PG17','CALIDAD','NUEVA',
                      'Familia de mutación descartable para la prueba de tipado F4',
                      'EN_FORMACION',2,'TECNICA');
              SELECT lf_ops.f4_tipos_catalogo_v1();
              ROLLBACK;""")
            docs = [line for line in mutation.stdout.splitlines() if line.strip().startswith("{")]
            if len(docs) != 1:
                raise RuntimeError("F4_CODEGEN_MUTATION_PAYLOAD_MISSING")
            rejected = run_cmd(cmd, data=docs[0], check=False)
            if rejected.returncode == 0 or "F4_CODEGEN_DRIFT" not in rejected.stderr:
                raise RuntimeError("F4_CODEGEN_MUTANT_WAS_ACCEPTED")
            print("F4_CODEGEN_MUTATION_REJECTED", flush=True)
            if psql(name, "SELECT COUNT(*) FROM lf_ops.nucleo_familias WHERE codigo='F4_MUTANTE_PG17';").stdout.strip() != "0":
                raise RuntimeError("F4_CODEGEN_MUTATION_ROLLBACK_FAILED")
            again = run_cmd(cmd, data=psql(name, "SELECT lf_ops.f4_tipos_catalogo_v1();").stdout, check=False)
            if again.returncode != 0:
                raise RuntimeError("F4_CODEGEN_AFTER_ROLLBACK_FAILED " + again.stderr)
            print("F4_CODEGEN_AFTER_ROLLBACK_PASS", flush=True)
        if any("_lf_nucleo_dpig03_contrato_lectura_v1.sql" in n for n in replayed_names):
            dpig03_test = HERE / "dpig03_lectura_pg17.sql"
            if not dpig03_test.is_file():
                raise RuntimeError("DPIG03_TEST_MISSING")
            dpig03_sql = dpig03_test.read_text()
            if any("_lf_nucleo_piloto_publicacion_2_v1.sql" in n for n in replayed_names):
                # The published checkout rules resolve on screen 59 and M3-C04
                # now resolves on B2B screen 43. Preserve the fixture's required
                # legacy-only oracle on legal screen 36, verified as native-empty.
                native_count = psql(name, """SELECT COALESCE(jsonb_array_length(
                    (lf_ops.lf_nucleo_lectura_transicion_v1(
                    36,'INPUT_GOVERNANCE','DIRECTAS'))->'nativas'),0);""").stdout.strip()
                if native_count != "0":
                    raise RuntimeError("DPIG03_LEGACY_ONLY_ORACLE_DRIFT_SCREEN36 " + native_count)
                dpig03_sql = re.sub(r"(?<![0-9])59(?![0-9])", "36", dpig03_sql)
            dpig03 = psql(name, dpig03_sql, check=False)
            print(dpig03.stdout + dpig03.stderr, flush=True)
            if (dpig03.returncode or dpig03.stderr.count("DPIG03_TEST_PASS ") != 14
                    or "DPIG03_ROLLBACK_PASS 14/14" not in dpig03.stderr):
                raise RuntimeError("DPIG03_TEST_OR_ROLLBACK_FAILED")
        f4_conformance.run(name, ROOT, args.base, args.head, psql)
        if any("_lf_nucleo_deprecacion_gobernada_v1.sql" in n for n in replayed_names):
            dep_fixture = (HERE / "deprecacion_pg17.sql").read_text()
            for schema in ("lf_ops", "saly"):
                dep = psql(name, "BEGIN;\n" + dep_fixture.replace("@SCHEMA@", schema) + "\nROLLBACK;", check=False)
                print(dep.stdout + dep.stderr, flush=True)
                if dep.returncode or dep.stderr.count("DEP_PASS " + schema + " ") != 10:
                    raise RuntimeError("DEP_TEST_FAILED " + schema)
                for table in ("nucleo_reglas", "nucleo_deprecaciones"):
                    field = "codigo" if table == "nucleo_reglas" else "regla"
                    residue = psql(name, f"SELECT count(*) FROM {schema}.{table} WHERE {field}='ZZT-DEPRECACION';").stdout.strip()
                    if residue != "0":
                        raise RuntimeError("DEP_ROLLBACK_FAILED " + schema + "." + table)
                print("DEP_ROLLBACK_PASS " + schema + " 10/10", flush=True)
        if any(n.startswith("sandbox/lf_contract_gate_test/nucleo_ci/procesos_saly/") for n in relevant):
            # Candidato Procesos SALY: PG17 aislado, base saly_test_*, TCP 127.0.0.1 dentro del contenedor.
            psql(name, "CREATE DATABASE saly_test_procesos;")
            run_cmd(["docker", "cp", str(HERE / "procesos_saly"), name + ":/tmp/procesos_saly"])
            for sql_name, marks in (("pruebas_evolucion_v2.sql", ("QA_453: PASS", "Rollback: PASS")),
                                    ("pruebas_adicionales.sql", ("PROCESOS_EXTRA_PASS", "EXTRA_ROLLBACK_PASS"))):
                res = run_cmd(["docker", "exec", "-w", "/tmp/procesos_saly", name, "psql", "-X", "-h", "127.0.0.1",
                               "-U", "postgres", "-d", "saly_test_procesos", "-v", "ON_ERROR_STOP=1", "-f", sql_name], check=False)
                print(res.stdout + res.stderr, flush=True)
                if res.returncode or any(m not in res.stderr for m in marks):
                    raise RuntimeError("PROCESOS_SALY_TEST_FAILED " + sql_name)
            if psql(name, "SELECT to_regclass('saly.procesos') IS NULL;").stdout.strip() != "t":
                raise RuntimeError("PROCESOS_SALY_ROLLBACK_RESIDUE")
            psql(name, "CREATE DATABASE saly_test_conc;")
            conc = run_cmd(["docker", "exec", "-w", "/tmp/procesos_saly", name, "bash", "concurrencia_pg17.sh"], check=False)
            print(conc.stdout + conc.stderr, flush=True)
            if conc.returncode or "PROCESOS_CONC_PASS" not in conc.stdout:
                raise RuntimeError("PROCESOS_SALY_CONCURRENCY_FAILED")
            print("PROCESOS_SALY_PG17_PASS", flush=True)
        if any("_lf_nucleo_instancia_plataforma_v1.sql" in n for n in replayed_names) and not any("_lf_nucleo_plataforma_zero_cost_only_v1.sql" in n for n in replayed_names):
            candidate = (HERE / "plataforma_instance_pg17.sql").read_text()
            positive = psql(name, candidate, check=False)
            print(positive.stdout + positive.stderr, flush=True)
            if (positive.returncode or positive.stderr.count("PLATAFORMA_CORE_PASS ") != 7
                    or "PLATAFORMA_RLS_PASS 23/23" not in positive.stderr
                    or "PLATAFORMA_ISOLATION_STRUCTURE_PASS" not in positive.stderr
                    or "PLATAFORMA_LIFECYCLE_ISOLATION_PASS" not in positive.stderr):
                raise RuntimeError("PLATAFORMA_CANDIDATE_TEST_FAILED")
            clean = "SELECT NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas) AND NOT EXISTS(SELECT 1 FROM plataforma.nucleo_familias) AND NOT EXISTS(SELECT 1 FROM plataforma.nucleo_autoridades);"
            if psql(name, clean).stdout.strip() != "t":
                raise RuntimeError("PLATAFORMA_ROLLBACK_RESIDUE")
            marker = "DO $test$"
            if candidate.count(marker) != 1:
                raise RuntimeError("PLATAFORMA_MUTATION_ANCHOR")
            mutant = candidate.replace(marker, "ALTER TABLE plataforma.nucleo_hechos ADD CONSTRAINT zzt_external_fk FOREIGN KEY(campo_id) REFERENCES saly.campos(id);\n" + marker)
            negative_platform = psql(name, mutant, check=False)
            print(negative_platform.stdout + negative_platform.stderr, flush=True)
            if not negative_platform.returncode or "PLATAFORMA_EXTERNAL_FK" not in negative_platform.stderr:
                raise RuntimeError("PLATAFORMA_MUTANT_NOT_DETECTED")
            if psql(name, clean).stdout.strip() != "t" or psql(name, "SELECT NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='zzt_external_fk');").stdout.strip() != "t":
                raise RuntimeError("PLATAFORMA_NEGATIVE_ROLLBACK_RESIDUE")
            print("PLATAFORMA_PG17_PASS 7/7 core suites; RLS 23/23; lifecycle isolation; external FK rejected; rollback clean", flush=True)
        if "sandbox/lf_contract_gate_test/nucleo_ci/mn2_applicability_pg17.sql" in relevant:
            # Candidate proof only: no deploy and no grants outside the disposable DB.
            mn2 = HERE / "mn2_applicability_pg17.sql"
            fingerprint = """SELECT encode(sha256(convert_to(jsonb_build_object(
              'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v),
              'config',(SELECT jsonb_agg(to_jsonb(g) ORDER BY scope,config_key,valid_from) FROM plataforma.config_global g),
              'contracts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY puerta,version) FROM plataforma.nucleo_contratos c),
              'eval_fn',pg_get_functiondef('plataforma.nucleo_eval_v1(jsonb,jsonb)'::regprocedure),
              'hash_fn',pg_get_functiondef('plataforma.nucleo_hash_paquete_v1(text,integer)'::regprocedure),
              'proposal_fn',pg_get_functiondef('plataforma.nucleo_regla_proponer_v1(jsonb,boolean)'::regprocedure),
              'helpers',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                WHERE n.nspname='plataforma' AND p.proname IN ('nucleo_particion_condicion_valida_v1','nucleo_paquete_historico_ref_v1','nucleo_parametro_historico_ref_v1','nucleo_aplicabilidad_grupos_v1','nucleo_aplicabilidad_current_v1','nucleo_aplicabilidad_resultado_v1','nucleo_detalle_historico_v1','nucleo_condicion_parametros_fijados_v1','nucleo_evaluacion_historica_v1','nucleo_consumo_listar_v1','nucleo_consumo_paquete_v1','nucleo_consumo_paquete_releer_v1','nucleo_contexto_consumo_v1','nucleo_momento_coincide_v1','nucleo_consumo_decision_calcular_v1','nucleo_aplicabilidad_metadata_problema_v1','nucleo_recibo_fuente_releer_v1','nucleo_hecho_fuente_resolver_v1','nucleo_vinculo_hijo_releer_v1','nucleo_paquetes_padre_hijo_v1','nucleo_consumo_desde_recibos_v1'))
            )::text,'UTF8')),'hex');"""
            before_mn2 = psql(name, fingerprint).stdout.strip()
            trial = psql(name, mn2.read_text(), check=False)
            print(trial.stdout + trial.stderr, flush=True)
            if trial.returncode or "MN2_HELPERS_PASS 18/18" not in trial.stderr or "MN2_HASH_BINDING_PASS 7/7" not in trial.stderr or "MN2_SELECTION_PASS 10/10" not in trial.stderr or "MN2_CURRENT_PASS 8/8" not in trial.stderr or "MN2_FACT_TRANSITION_PASS 10/10" not in trial.stderr or "MN2_HISTORICAL_PASS 10/10" not in trial.stderr or "MN2_LIST_PASS 9/9" not in trial.stderr or "MN2_PACKAGE_PASS 7/7" not in trial.stderr or "MN2_ADAPTER_PASS 7/7" not in trial.stderr or "MN2_DECISION_PASS 6/6" not in trial.stderr:
                raise RuntimeError("MN2_PG17_FAILED")
            if psql(name, fingerprint).stdout.strip() != before_mn2:
                raise RuntimeError("MN2_ROLLBACK_RESIDUE")
            print("MN2_PG17_PASS 92/92; isolated rollback", flush=True)
            release = HERE / "mn2_release_candidate_rollback.sql"
            # Verify the standalone normative design against the real Núcleo replay,
            # without a producer, carrier, event mapping or fabricated authority.
            design = HERE / "mn2_normative_obligations_design_v1.json"
            design_sql = "CREATE TEMP TABLE mn2_design_doc(doc jsonb) ON COMMIT DROP;\nINSERT INTO mn2_design_doc VALUES (" + sql_literal(design.read_text()) + "::jsonb);\n"
            design_sql += r"""
DO $normative_design$
DECLARE d jsonb;r jsonb;g jsonb;req jsonb;sub0 jsonb;v record;paths jsonb;actual jsonb;
 rc int:=0;gc int:=0;fc int:=0;nrules int;tc int:=0;pc int:=0;meta jsonb;proposal jsonb;result0 jsonb;
 t record;original jsonb;group_value jsonb;combined boolean;negative0 jsonb;
 candidate record; prior_digest text;candidate_digest text; candidate_tests jsonb;old_tests jsonb;registered int:=0;blocked_count int:=0;
BEGIN
 SELECT doc INTO STRICT d FROM mn2_design_doc;
 IF d->>'schema_version' IS DISTINCT FROM 'MN2_NORMATIVE_OBLIGATIONS_DESIGN_V1'
 OR d->>'state' IS DISTINCT FROM 'CANDIDATE_DESIGN_NOT_PUBLISHED'
 OR jsonb_typeof(d->'rules') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'MN2_NORMATIVE_DESIGN_CONTRACT';END IF;
 SELECT count(*) INTO nrules FROM plataforma.nucleo_regla_versiones WHERE estado='PUBLICADA' AND vigente_hasta IS NULL;
 IF jsonb_array_length(d->'rules')<>nrules OR nrules<>(SELECT count(DISTINCT x->>'rule_code') FROM jsonb_array_elements(d->'rules') x)
 THEN RAISE EXCEPTION 'MN2_NORMATIVE_DESIGN_COVERAGE %',nrules;END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(d->'rules') LOOP
  SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones WHERE regla=r->>'rule_code'
   AND version=(r->>'revision')::int AND estado='PUBLICADA' AND vigente_hasta IS NULL;
  IF v.hash IS DISTINCT FROM r->>'version_hash' OR v.condicion IS DISTINCT FROM r->'condition_tree'
   OR v.efecto IS DISTINCT FROM r->>'effect' OR nullif(btrim(r->>'rule_scope_semantic'),'') IS NULL
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_DESIGN_SOURCE_DRIFT %',v.regla;END IF;
  SELECT jsonb_agg(value->'condition_path') INTO paths FROM jsonb_array_elements(r->'groups');
  IF plataforma.nucleo_particion_condicion_valida_v1(v.condicion,paths) IS NOT TRUE
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_DESIGN_PARTITION %',v.regla;END IF;
  FOR g IN SELECT value FROM jsonb_array_elements(r->'groups') LOOP
   sub0:=v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
   SELECT coalesce(jsonb_agg(k ORDER BY k COLLATE "C"),'[]'::jsonb) INTO actual
    FROM (SELECT DISTINCT x.value#>>'{}' AS k FROM jsonb_path_query(sub0,'$.**.hecho') AS x(value)) a;
   IF actual IS DISTINCT FROM g->'required_facts' OR jsonb_array_length(g->'requirements')<>jsonb_array_length(actual)
   OR (SELECT count(DISTINCT x->>'fact_code') FROM jsonb_array_elements(g->'requirements') x)<>jsonb_array_length(actual)
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_DESIGN_FACT_COVERAGE % %',v.regla,g->'condition_path';END IF;
   FOR req IN SELECT value FROM jsonb_array_elements(g->'requirements') LOOP
    IF NOT actual ? (req->>'fact_code') OR nullif(btrim(req->>'when_due_semantic'),'') IS NULL
    OR NOT EXISTS (SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=req->>'fact_code' AND h.tipo_dato=req->>'value_type')
    THEN RAISE EXCEPTION 'MN2_NORMATIVE_DESIGN_FACT % %',v.regla,req;END IF;
    fc:=fc+1;
   END LOOP;
   gc:=gc+1;
  END LOOP;
  -- Existing rule tests are the normative oracle, not invented caller observations.
  FOR t IN SELECT * FROM plataforma.nucleo_regla_pruebas WHERE regla=v.regla AND version=v.version ORDER BY n LOOP
   original:=plataforma.nucleo_eval_v1(v.condicion,t.entrada);
   IF original IS DISTINCT FROM t.esperado OR jsonb_typeof(original) IS DISTINCT FROM 'boolean'
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_ORACLE_DRIFT % %',v.regla,t.n;END IF;
   combined:=false;
   FOR g IN SELECT value FROM jsonb_array_elements(r->'groups') LOOP
    sub0:=v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
    group_value:=plataforma.nucleo_eval_v1(sub0,t.entrada);
    IF jsonb_typeof(group_value) IS DISTINCT FROM 'boolean'
     THEN RAISE EXCEPTION 'MN2_NORMATIVE_GROUP_TYPE % %',v.regla,t.n;END IF;
    combined:=combined OR (group_value='true'::jsonb);
   END LOOP;
   IF to_jsonb(combined) IS DISTINCT FROM original THEN RAISE EXCEPTION 'MN2_NORMATIVE_GROUP_PARITY % %',v.regla,t.n;END IF;
   tc:=tc+1;
  END LOOP;
  meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','UNBOUND',
   'scope_semantic',r->>'rule_scope_semantic','groups',r->'groups');
  IF plataforma.nucleo_aplicabilidad_metadata_problema_v1(v.condicion,meta) IS NOT NULL
  THEN RAISE EXCEPTION 'MN2_NORMATIVE_INTERNAL_METADATA %',v.regla;END IF;
  -- Submit to the actual proposal door without persisting or claiming judgment.
  proposal:=v.ficha||jsonb_build_object('tipo','CAMBIO','aplicabilidad',meta,
   'pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',casuistica,'entrada',entrada,'esperado',esperado) ORDER BY n)
    FROM plataforma.nucleo_regla_pruebas WHERE regla=v.regla AND version=v.version));
  result0:=plataforma.nucleo_regla_proponer_v1(proposal,false);
  IF result0->>'resultado' IS DISTINCT FROM 'EVALUADA_SIN_ESCRIBIR' OR result0->'bloqueantes' IS DISTINCT FROM '0'::jsonb
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_INTERNAL_PROPOSAL % %',v.regla,result0;END IF;
  IF plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,meta,'{}')->>'reason' IS DISTINCT FROM 'INTEGRATION_BINDING_PENDING'
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_UNBOUND_NOT_CLOSED %',v.regla;END IF;
  pc:=pc+1;
  rc:=rc+1;
 END LOOP;
 -- Mutate one field of a real rule's metadata; the canonical proposal door
 -- must reject it for the exact expected control, not an unrelated SQL error.
 SELECT value INTO STRICT r FROM jsonb_array_elements(d->'rules') WHERE value->>'rule_code'='ZERO_COST_ONLY';
 SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones WHERE regla=r->>'rule_code' AND version=(r->>'revision')::int;
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','UNBOUND',
 'scope_semantic',r->>'rule_scope_semantic','groups',r->'groups');
 negative0:=jsonb_set(meta,'{groups,0,requirements,0,value_type}','"text"'::jsonb);
 IF plataforma.nucleo_aplicabilidad_metadata_problema_v1(v.condicion,negative0) IS DISTINCT FROM 'UNBOUND_FACT_REQUIREMENT_INVALID'
 THEN RAISE EXCEPTION 'MN2_NORMATIVE_TYPE_MUTANT_SURVIVED';END IF;
 proposal:=v.ficha||jsonb_build_object('tipo','CAMBIO','aplicabilidad',negative0,
  'pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',casuistica,'entrada',entrada,'esperado',esperado) ORDER BY n)
   FROM plataforma.nucleo_regla_pruebas WHERE regla=v.regla AND version=v.version));
 result0:=plataforma.nucleo_regla_proponer_v1(proposal,false);
 IF result0->>'resultado' IS DISTINCT FROM 'RECHAZADA' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(result0->'controles') x
 WHERE x->>'control'='Metadatos de aplicabilidad' AND x->'ok'='false'::jsonb AND x->>'detalle'='UNBOUND_FACT_REQUIREMENT_INVALID')
 THEN RAISE EXCEPTION 'MN2_NORMATIVE_PROPOSAL_TYPE_MUTANT_SURVIVED';END IF;
 RAISE NOTICE 'MN2_NORMATIVE_DESIGN_STRUCTURAL_PASS rules=% groups=% requirements=%',rc,gc,fc;
 RAISE NOTICE 'MN2_NORMATIVE_INTERNAL_PASS oracle=% proposals=%; unbound fail closed; mutant rejected',tc,pc;
 -- Rehearse actual candidate insertion through the established proposal door.
 -- No synthetic judge or human decision; confirm that promotion is denied.
 FOR r IN SELECT value FROM jsonb_array_elements(d->'rules') LOOP
  SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones
   WHERE regla=r->>'rule_code' AND version=(r->>'revision')::int AND estado='PUBLICADA' AND vigente_hasta IS NULL;
  prior_digest:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
  SELECT jsonb_agg(jsonb_build_object('casuistica',p.casuistica,'entrada',p.entrada,'esperado',p.esperado) ORDER BY p.n)
    INTO old_tests FROM plataforma.nucleo_regla_pruebas p WHERE p.regla=v.regla AND p.version=v.version;
  meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','UNBOUND',
   'scope_semantic',r->>'rule_scope_semantic','groups',r->'groups');
  proposal:=v.ficha||jsonb_build_object('tipo','CAMBIO','aplicabilidad',meta,'pruebas',old_tests);
  result0:=plataforma.nucleo_regla_proponer_v1(proposal,true);
  IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR result0->'bloqueantes' IS DISTINCT FROM '0'::jsonb
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_REGISTER % %',v.regla,result0;END IF;
  SELECT * INTO STRICT candidate FROM plataforma.nucleo_regla_versiones
   WHERE regla=v.regla AND version=(result0->>'version')::int AND estado='CANDIDATA';
  candidate_digest:=plataforma.nucleo_hash_paquete_v1(candidate.regla,candidate.version);
  SELECT jsonb_agg(jsonb_build_object('casuistica',p.casuistica,'entrada',p.entrada,'esperado',p.esperado) ORDER BY p.n)
    INTO candidate_tests FROM plataforma.nucleo_regla_pruebas p WHERE p.regla=candidate.regla AND p.version=candidate.version;
  IF candidate.version<=v.version OR candidate.publicada_desde IS NOT NULL OR candidate.exigible_desde IS NOT NULL
   OR candidate.vigente_hasta IS NOT NULL OR candidate.ficha->'aplicabilidad' IS DISTINCT FROM meta
   OR candidate.condicion IS DISTINCT FROM v.condicion OR candidate.efecto IS DISTINCT FROM v.efecto
   OR candidate.autoridad IS DISTINCT FROM v.autoridad OR candidate_tests IS DISTINCT FROM old_tests
   OR candidate_digest IS NULL OR candidate_digest=prior_digest
   OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones old
    WHERE old.regla=v.regla AND old.version=v.version AND old.estado='PUBLICADA' AND old.vigente_hasta IS NULL
      AND old.hash=v.hash AND plataforma.nucleo_hash_paquete_v1(old.regla,old.version)=prior_digest)
  THEN RAISE EXCEPTION 'MN2_NORMATIVE_REGISTER_READBACK %',v.regla;END IF;
  result0:=plataforma.nucleo_regla_promover_v1(v.regla,NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'BLOQUEADA' OR result0->>'hash_paquete' IS DISTINCT FROM candidate_digest
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(result0->'motivos') x WHERE x->>'dimension'='JUICIO')
    OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=candidate.regla AND x.version=candidate.version AND x.estado='CANDIDATA' AND x.publicada_desde IS NULL)
  THEN RAISE EXCEPTION 'MN2_NORMATIVE_PREMATURE_PROMOTION % %',v.regla,result0;END IF;
  RAISE NOTICE 'MN2_NORMATIVE_CANDIDATE % % %',candidate.regla,candidate.version,candidate_digest;
  registered:=registered+1;blocked_count:=blocked_count+1;
 END LOOP;
 RAISE NOTICE 'MN2_NORMATIVE_REGISTRATION_PASS candidates=% promotion_denied_without_judgment=%',registered,blocked_count;
END $normative_design$;
"""
            # Real contextual judgments by GPT in the current conversation, not fixture PASSes.
            # Bind to exact observed package and keep concurrent rules unpromoted.
            judgments = HERE / "mn2_normative_contextual_judgments_v1.json"
            design_sql += "\nCREATE TEMP TABLE mn2_judgment_doc(doc jsonb) ON COMMIT DROP;\nINSERT INTO mn2_judgment_doc VALUES (" + sql_literal(judgments.read_text()) + "::jsonb);\n"
            design_sql += r"""
DO $normative_promote$
DECLARE d jsonb;j jsonb;e jsonb;v record;old record;count0 int:=0;auto0 int:=0;manual0 int:=0;blocked0 int:=0;
 old_digest text;actual_digest text;
BEGIN
 SELECT doc INTO STRICT d FROM mn2_judgment_doc;
 IF d->>'schema_version' IS DISTINCT FROM 'MN2_CONTEXTUAL_JUDGMENTS_V1'
 OR d->>'state' IS DISTINCT FROM 'CONTEXTUAL_REVIEW_EVIDENCE_NOT_REGISTERED'
 OR jsonb_array_length(d->'judgments')<>41 OR jsonb_array_length(d->'pending')<>2
 OR (SELECT count(DISTINCT x->>'regla') FROM jsonb_array_elements(d->'judgments') x)<>41
 THEN RAISE EXCEPTION 'MN2_NORMATIVE_JUDGMENT_INVENTORY';END IF;
 FOR j IN SELECT value FROM jsonb_array_elements(d->'judgments') LOOP
  SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones WHERE regla=j->>'regla' AND estado='CANDIDATA';
  actual_digest:=plataforma.nucleo_hash_paquete_v1(v.regla,v.version);
  IF v.version IS DISTINCT FROM (j->>'version')::int OR actual_digest IS DISTINCT FROM j->>'hash_evaluado'
   OR j->>'modo' IS DISTINCT FROM 'CONTEXTO_ACTUAL' OR j->'revisor_es_productor' IS DISTINCT FROM 'true'::jsonb
   OR j->>'veredicto' IS DISTINCT FROM 'PASS' OR v.regla IN ('AUTHORIZED_RESTRICTION_PROVENANCE','STAGE_APPROPRIATE_GENERIC_CONTRACT')
  THEN RAISE EXCEPTION 'MN2_NORMATIVE_JUDGMENT_BINDING % %',v.regla,actual_digest;END IF;
  SELECT * INTO STRICT old FROM plataforma.nucleo_regla_versiones WHERE regla=v.regla AND estado='PUBLICADA' AND vigente_hasta IS NULL;
  old_digest:=plataforma.nucleo_hash_paquete_v1(old.regla,old.version);
  PERFORM plataforma.nucleo_juicio_registrar_v1(j);
  e:=plataforma.nucleo_regla_promover_v1(v.regla,NULL);
  IF e->>'hash_paquete' IS DISTINCT FROM actual_digest THEN RAISE EXCEPTION 'MN2_NORMATIVE_PROMOTE_HASH %',v.regla;END IF;
  IF e->>'resultado'='PROMOVIDA_AUTO' THEN
   IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=v.regla AND x.version=v.version
    AND x.estado='PUBLICADA' AND x.publicada_desde IS NOT NULL AND x.exigible_desde IS NOT NULL AND x.vigente_hasta IS NULL
    AND x.ficha->'aplicabilidad' IS NOT DISTINCT FROM v.ficha->'aplicabilidad'
    AND plataforma.nucleo_hash_paquete_v1(x.regla,x.version)=actual_digest)
   OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=old.regla AND x.version=old.version
    AND x.estado='PUBLICADA' AND x.vigente_hasta IS NOT NULL
    AND plataforma.nucleo_hash_paquete_v1(x.regla,x.version)=old_digest)
   THEN RAISE EXCEPTION 'MN2_NORMATIVE_PROMOTE_READBACK %',v.regla;END IF;
   auto0:=auto0+1;
  ELSIF e->>'resultado'='PENDIENTE_DECISION' THEN manual0:=manual0+1;
  ELSE blocked0:=blocked0+1;RAISE NOTICE 'MN2_NORMATIVE_PROMOTION_NOT_AUTO % %',v.regla,e;END IF;
  count0:=count0+1;
 END LOOP;
 IF (SELECT count(*) FROM plataforma.nucleo_regla_versiones WHERE estado='CANDIDATA'
 AND regla IN ('AUTHORIZED_RESTRICTION_PROVENANCE','STAGE_APPROPRIATE_GENERIC_CONTRACT'))<>2
 THEN RAISE EXCEPTION 'MN2_NORMATIVE_CONCURRENT_SCOPE_CHANGED';END IF;
 RAISE NOTICE 'MN2_NORMATIVE_PROMOTION_REHEARSAL judgments=% auto=% manual=% other=%; concurrent=2',count0,auto0,manual0,blocked0;
END $normative_promote$;
"""
            release_sql = release.read_text()
            anchor = "DO $release_readback$"
            if release_sql.count(anchor) != 1:
                raise RuntimeError("MN2_NORMATIVE_DESIGN_RELEASE_ANCHOR")
            trial = psql(name, release_sql.replace(anchor, design_sql + "\n" + anchor, 1), check=False)
            print(trial.stdout + trial.stderr, flush=True)
            if trial.returncode or "MN2_RELEASE_DEFINITIONS_PASS" not in trial.stderr or "MN2_CONTRACT_REGISTRY_PASS 5/5" not in trial.stderr or "MN2_SOURCE_BINDING_PASS" not in trial.stderr or "MN2_RELATION_READBACK_PASS" not in trial.stderr or "MN2_CONSUMER_INTERFACE_PASS 5/5" not in trial.stderr or "MN2_NORMATIVE_DESIGN_STRUCTURAL_PASS rules=43 groups=160 requirements=171" not in trial.stderr or "MN2_NORMATIVE_INTERNAL_PASS oracle=514 proposals=43" not in trial.stderr or "MN2_NORMATIVE_REGISTRATION_PASS candidates=43 promotion_denied_without_judgment=43" not in trial.stderr or "MN2_NORMATIVE_PROMOTION_REHEARSAL judgments=41 auto=41 manual=0 other=0; concurrent=2" not in trial.stderr:
                raise RuntimeError("MN2_RELEASE_DEFINITIONS_FAILED")
            if psql(name, fingerprint).stdout.strip() != before_mn2:
                raise RuntimeError("MN2_RELEASE_ROLLBACK_RESIDUE")
            print("MN2_RELEASE_ROLLBACK_PASS; 21 new definitions, proposal/hash adjustments, contract/source/relationship/consumer rehearsal", flush=True)
        if mn2_campaign and mn2_autonomous:
            path = mn2_autonomous[0]
            source = path.read_text().rstrip()
            if not source.endswith("\nCOMMIT;") or source.count("\nCOMMIT;") != 1:
                raise RuntimeError("MN2_AUTONOMOUS_TRANSACTION_BOUNDARY")
            snapshot = """SELECT encode(sha256(convert_to(jsonb_build_object(
              'versions',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v),
              'tests',(SELECT jsonb_agg(to_jsonb(t) ORDER BY regla,version,n) FROM plataforma.nucleo_regla_pruebas t),
              'judges',(SELECT jsonb_agg(to_jsonb(j) ORDER BY id) FROM plataforma.nucleo_juicios j),
              'eval',(SELECT jsonb_agg(to_jsonb(e) ORDER BY id) FROM plataforma.nucleo_evaluaciones e),
              'contracts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY puerta,version) FROM plataforma.nucleo_contratos c),
              'functions',(SELECT jsonb_agg(pg_get_functiondef(p.oid) ORDER BY p.proname,p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                WHERE n.nspname='plataforma' AND p.prokind='f')
            )::text,'UTF8')),'hex');"""
            before = psql(name, snapshot).stdout.strip()
            trial = psql(name, source[:-len("COMMIT;")] + "ROLLBACK;\n", check=False)
            print(trial.stdout + trial.stderr, flush=True)
            if (trial.returncode or trial.stderr.count("NOTICE:  MN2_AUTONOMOUS_PUBLISHED ") != 41
                    or "MN2_AUTONOMOUS_PUBLICATION_PASS rules=41" not in trial.stderr
                    or psql(name, snapshot).stdout.strip() != before):
                raise RuntimeError("MN2_AUTONOMOUS_EXACT_ROLLBACK_FAILED")
            print("MN2_AUTONOMOUS_EXACT_ROLLBACK_PASS 41/41", flush=True)
            committed = psql(name, source, check=False)
            print(committed.stdout + committed.stderr, flush=True)
            if (committed.returncode or committed.stderr.count("NOTICE:  MN2_AUTONOMOUS_PUBLISHED ") != 41
                    or "MN2_AUTONOMOUS_PUBLICATION_PASS rules=41" not in committed.stderr
                    or psql(name, """SELECT count(*)=41 FROM plataforma.nucleo_regla_versiones
                       WHERE estado='PUBLICADA' AND vigente_hasta IS NULL AND ficha->'aplicabilidad'->>'binding_state'='UNBOUND';""").stdout.strip() != "t"):
                raise RuntimeError("MN2_AUTONOMOUS_COMMITTED_READBACK_FAILED")
            print("MN2_AUTONOMOUS_COMMITTED_READBACK_PASS 41/41 isolated", flush=True)
        if any(name.endswith("_lf_normative_direct_consumption_v1.sql") for name in replayed_names):
            direct = psql(name, (HERE / "normative_direct_consumption_pg17.sql").read_text(), check=False)
            print(direct.stdout + direct.stderr, flush=True)
            if direct.returncode or "LF_NORMATIVE_DIRECT_CONSUMPTION_PASS 7/7" not in direct.stderr or "LF_NORMATIVE_EVIDENCE_READBACK_PASS 5/5" not in direct.stderr or "LF_NORMATIVE_RECEIPTS_FLOW_PASS 1/1" not in direct.stderr or "LF_NORMATIVE_OCCURRENCE_ADAPTER_PASS 4/4" not in direct.stderr:
                raise RuntimeError("LF_NORMATIVE_DIRECT_CONSUMPTION_FAILED")
        # P3b reuses the exact migration and actual official transition/recorder.
        # Provider and legacy input fixtures exist only in a rolled-back transaction.
        if any(p.endswith("_lf_d06_package_enforcement_v1.sql") for p in replayed_names):
            requests = [json.loads((HERE / "r_p2b" / f).read_text(encoding="utf-8"))
                        for f in ("ci_pending.json", "ci_stalled.json", "ci_rejected.json")]
            cases = ("empty_legacy", "reader_unavailable", "shadow", "wait", "repair",
                     "forged_success", "wrong_subject", "invalid_claim", "omission_no_bypass",
                     "expired_wait", "block", "permit", "legacy_block_preserved",
                     "wrong_sha", "stalled", "reader_backoff", "pending_deadline")
            common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
            snapshot = "SELECT jsonb_build_object('rules',(SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v),'receipts',(SELECT count(*) FROM private.lf_execution_transition_receipts_v1));"
            before = psql(name, snapshot).stdout.strip()
            trial = psql(name, "BEGIN;\nSET LOCAL lf.r_p2b_requests = " + sql_literal(json.dumps(requests)) + ";\n"
                         + (HERE / "d06_p3b_transition_pg17.sql").read_text(encoding="utf-8") + "\nROLLBACK;", check=False)
            print(trial.stdout + trial.stderr, flush=True)
            report = common["ValidationReport"](("execution", "rollback", *cases), name="d06-p3b-transition-pg17")
            report.check("execution", trial.returncode == 0, "D06_P3B_PG17_FAILED",
                         {"action":"Recover the exact transition/fixture error and rerun PG17."})
            rows = [json.loads(line.split("D06_P3B_CASE ", 1)[1]) for line in trial.stderr.splitlines()
                    if "NOTICE:  D06_P3B_CASE " in line]
            for case in cases:
                matched = [row for row in rows if row["name"] == case]
                report.check(case, len(matched) == 1 and matched[0].get("ok") is True,
                             "D06_P3B_CASE_FAILED", {"action":"Inspect the exact transition and recorder readback.", "cases":matched})
            report.check("rollback", psql(name, snapshot).stdout.strip() == before,
                         "D06_P3B_FIXTURE_RESIDUE", {"action":"Rollback all isolated fixtures."})
            print("D06_P3B_PG17_CASES " + str(sum(row.get("ok") is True for row in rows)) + "/" + str(len(cases)), flush=True)
            report.raise_if_failed()
            # D07c.3: project actual PG17 D06 receipts, not hand-built PASS
            # or a substitute for the missing governed actuator.
            project=runpy.run_path(str(HERE.parent/"transversal_assets/d07_ci_repair_order.py"))["project_ci_repair_order"]
            d07_cases={"stalled":"TIMEOUT_RETRY_CI_STALLED",
                       "pending_deadline":"TIMEOUT_RETRY_CI_WAIT_EXPIRED",
                       "repair":"TESTING_OBLIGATIONS_CI_JOB_FAILED",
                       "expired_wait":"TIMEOUT_RETRY_CI_READER_EXHAUSTED","empty_legacy":None}
            d07_report=common["ValidationReport"](tuple(d07_cases),name="d07-ci-repair-order-pg17")
            for case,code in d07_cases.items():
                def evaluate(report,case=case,code=code):
                    row=next(x for x in rows if x["name"]==case)
                    r=row["response"]
                    order=project({"execution_id":r["execution_id"],"step_id":r["step_id"],"event":r["event"],
                                   "ci_run_id":r["d06_ci"]["requested_run_id"]},r)
                    valid=(order is None if code is None else
                        order["transition_receipt_sha256"]==r["receipt_sha256"]
                        and order["ci_receipt_sha256"]==r["d06_ci"]["receipt_sha256"]
                        and order["actions"]==r["d06_ci"]["repair"]["actions"]
                        and any(x["code"]==code for x in order["actions"]))
                    report.check(case,valid,"D07_CI_ORDER_PG17_FAILED",
                        {"action":"Recover exact source and preserve all normative actions.","case":case})
                    print("D07_CI_ORDER_PG17_CASE "+json.dumps({"case":case,"ok":bool(valid),"order":order}),flush=True)
                d07_report.run_domain(case,evaluate)
            d07_report.raise_if_failed()
            print("D07_CI_ORDER_PG17_PASS 5/5; projection only; no repair authority",flush=True)
            tick=run_cmd([sys.executable, "-m", "unittest", "discover", "-s",
                str(HERE.parent / "profile_execution_runtime"), "-p", "test_profile_resume_issue_request.py", "-k", "test_p3b_ci_tick"], check=False)
            print(tick.stdout + tick.stderr, flush=True)
            if tick.returncode or "Ran 5 tests" not in tick.stderr or "OK" not in tick.stderr:
                raise RuntimeError("D06_P3B_DISPATCH_TICKS_FAILED: Correct bounded tick transport and rerun.")
            print("D06_P3B_DISPATCH_TICKS_PASS 5/5", flush=True)
            if not d07_learning_replayed:
                bridge=runpy.run_path(str(HERE/"d07_return_pg17.py"))
                bridge["qualify"](name,ROOT,psql,live_validation,wait_age,agent_migration,recorder_shadow,additional_learning=additional_learning,exact_claim=exact_claim,recorded_step=recorded_step,occurrence=occurrence,terminal_claim=terminal_claim,receiver_migration=receiver_migration,creator_admission=creator_admission,creator_read=creator_read,required_skill=required_skill,child_operation=child_operation)
        # The authenticated native carrier can consume the exact same replay
        # without the synthetic P3 publications. The ordinary PASE path below
        # still runs every candidate and legacy test.
        if live_ci is not None:
            return live_ci(name, psql)
        requests = [json.loads((HERE / "r_p2b" / file).read_text(encoding="utf-8"))
                    for file in ("ci_pending.json", "ci_stalled.json", "ci_rejected.json")]
        common = runpy.run_path(str(HERE.parent / "transversal_assets/validation_report/validation_report.py"))
        # P3: actual Núcleo package and P2b payloads; fixture rollback only.
        p3_source = HERE.parent / "transversal_assets/d06_package_enforcement_v1.sql"
        p3_tests = HERE / "d06_p3_pg17.sql"
        if p3_source.is_file() and p3_tests.is_file():
            p3_names = ("legacy_empty", "shadow", "no_run", "queued", "running",
                        "stalled", "rejected", "success", "unclassified", "wait_expired", "block", "permit")
            p3_snapshot = "SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v;"
            p3_before = psql(name, p3_snapshot).stdout.strip()
            p3_sql = ("BEGIN;\nSET LOCAL lf.r_p2b_requests = " +
                      sql_literal(json.dumps(requests, ensure_ascii=False)) + ";\n" +
                      (p3_source.read_text(encoding="utf-8") if psql(name, "SELECT to_regprocedure('private.lf_d06_package_enforcement_v1(jsonb,jsonb,jsonb,timestamptz,timestamptz)') IS NULL;").stdout.strip() == "t" else "") + "\n" +
                      p3_tests.read_text(encoding="utf-8") + "\nROLLBACK;")
            p3 = psql(name, p3_sql, check=False)
            print(p3.stdout + p3.stderr, flush=True)
            p3_report = common["ValidationReport"](("execution", "rollback", "automatic_reconsult", "legacy_equivalence", *p3_names), name="d06-p3-pg17")
            p3_report.check("execution", p3.returncode == 0, "D06_P3_PG17_FAILED",
                            {"action": "Correct exact fixture or consumer failure and rerun PG17."})
            p3_rows = [json.loads(line.split("D06_P3_CASE ", 1)[1])
                       for line in p3.stderr.splitlines() if "NOTICE:  D06_P3_CASE " in line]
            for case in p3_names:
                matches = [row for row in p3_rows if row["name"] == case]
                p3_report.check(case, len(matches) == 1 and matches[0].get("ok") is True,
                                "D06_P3_CASE_FAILED", {"action": "Inspect exact rule and receipt readback.", "cases": matches})
            # Drive the actual PEP loop using the real SQL receipts
            # returned by the same PG17 fixture (no generated verdict).
            def p3_loop(domain_report):
                rows = {row["name"]: row for row in p3_rows if row.get("ok") is True}
                names = ("queued", "running", "success")
                if not all(k in rows for k in names):
                    domain_report.check("automatic_reconsult", False, "D06_P3_RECEIPTS_MISSING",
                                        {"action": "Recover the three exact PG17 receipts."})
                    return
                observed = iter(names)
                receipts = []
                elapsed = [0]
                poll = runpy.run_path(str(HERE.parent / "transversal_assets/d06_package_enforcement.py"))["poll_current"]
                subject = rows["queued"]["response"]["expected_subject"]
                got = poll(observe=lambda _: next(observed),
                           consume=lambda obs, _: rows[obs]["response"],
                           record=receipts.append, expected_subject=subject,
                           legacy=lambda receipt: receipt, deadline=10, interval=1,
                           clock=lambda: elapsed[0], sleep=lambda n: elapsed.__setitem__(0,elapsed[0]+n))
                domain_report.check("automatic_reconsult",
                                    got == rows["success"]["response"] and receipts == [rows[k]["response"] for k in names]
                                    and elapsed[0] == 2, "D06_P3_RECONSULT_FAILED",
                                    {"action": "Keep polling the same subject until its existing gate can continue."})
            p3_report.run_domain("automatic_reconsult", p3_loop)
            # Compatibility: empty CI subpackage returns exactly the old
            # gate result and invokes it once; the protective gate remains
            # in control even when an explicit PERMITIR rule matches.
            def p3_legacy(domain_report):
                rows = {row["name"]: row for row in p3_rows if row.get("ok") is True}
                if not all(k in rows for k in ("legacy_empty","permit","block")):
                    domain_report.check("legacy_equivalence", False, "D06_P3_LEGACY_RECEIPTS_MISSING",
                                        {"action":"Recover exact empty, permit and block receipts."})
                    return
                poll = runpy.run_path(str(HERE.parent / "transversal_assets/d06_package_enforcement.py"))["poll_current"]
                for name in ("legacy_empty","permit","block"):
                    receipt = rows[name]["response"]
                    calls, written = [], []
                    # Deliberately blocked predecessor output. PERMITIR
                    # must not bypass an unrelated legacy protection.
                    prior = {"decision":"BLOCK","codes":["EXISTING_GUARD"],"effect_authority":False}
                    got = poll(observe=lambda _: None,consume=lambda obs, _: receipt,
                               record=written.append,expected_subject=receipt["expected_subject"],
                               legacy=lambda r: calls.append(r) or prior,deadline=10,interval=1,clock=lambda:0)
                    domain_report.check("legacy_equivalence",written == [receipt] and
                        (got == receipt and calls == [] if name == "block" else got == prior and calls == [receipt]),
                        "D06_P3_LEGACY_GATE_REGRESSION",{"action":"Preserve exact prior decision and recorder.","case":name})
            p3_report.run_domain("legacy_equivalence", p3_legacy)

            p3_report.check("rollback", psql(name, p3_snapshot).stdout.strip() == p3_before,
                            "D06_P3_FIXTURE_RESIDUE", {"action": "Remove fixture-only changes through rollback."})
            print("D06_P3_PG17_CASES " + str(sum(row.get("ok") is True for row in p3_rows)) + "/" + str(len(p3_names)), flush=True)
            p3_report.raise_if_failed()
        if any(path.endswith(("_lf_nucleo_proceso_flujo_v1.sql", "/d2_flujo_pg17.sql",
                              "/d2_corregir.json", "/d2_esperar.json")) for path in relevant):
            requests = [json.loads((HERE / f"d2_{op}.json").read_text(encoding="utf-8"))
                        for op in ("corregir", "esperar")]
            sql = ("BEGIN;\n" + r_p2_signed_fixture(extra_count=7)
                   + "SET LOCAL lf.d2_requests = " + sql_literal(json.dumps(requests)) + ";\n"
                   + (HERE / "d2_flujo_pg17.sql").read_text(encoding="utf-8") + "\nROLLBACK;")
            trial = psql(name, sql, check=False)
            print(trial.stdout + trial.stderr, flush=True)
            trial.check_returncode()
        if len(TESTS) != 17:
            raise RuntimeError("NUCLEO_CI_TEST_INVENTORY_DRIFT")
        result = psql(name, suite_sql(args.force_fail), check=False)
        print(result.stdout + result.stderr, flush=True)
        if result.returncode:
            raise RuntimeError("NUCLEO_CI_AUTOTESTS_FAILED")
        if result.stderr.count("NUCLEO_CI_OK ") != len(TESTS) or "AM_COEX_LEGACY_PARITY_OK" not in result.stderr:
            raise RuntimeError("NUCLEO_CI_INCOMPLETE_EVIDENCE")
        # Use precisely the same SQL gate; its failure must be caused by the injected verdict.
        negative = psql(name, suite_sql(True), check=False)
        if negative.returncode == 0 or "NUCLEO_CI_BAD_VERDICT lf_ops.nucleo_autotest_puerta_v1: PUERTA 0/26" not in negative.stderr:
            raise RuntimeError("NUCLEO_CI_NEGATIVE_NOT_DETECTED")
        print("NUCLEO_CI_NEGATIVE_DETECTED exit=" + str(negative.returncode), flush=True)
        restored = psql(name, suite_sql(), check=False)
        if restored.returncode or restored.stderr.count("NUCLEO_CI_OK ") != len(TESTS):
            raise RuntimeError("NUCLEO_CI_ROLLBACK_OR_RETEST_FAILED")
        print("NUCLEO_CI_PASS 17/17; negative detected; 17/17 after rollback", flush=True)
    except subprocess.CalledProcessError as err:
        print(err.stdout or "", err.stderr or "", flush=True)
        raise
    finally:
        run_cmd(["docker", "rm", "-f", name], check=False)


# T06: identical command and fixture for R02, R03 and R04. No reuse across runs.
def _creator_changed_paths():
    return git("diff", "--name-only", sys.argv[sys.argv.index("--base") + 1],
               sys.argv[sys.argv.index("--head") + 1]).splitlines()


def _creator_registry_pg17():
    with tempfile.TemporaryDirectory(prefix="lf-r02-registry-pg17-") as tmp:
        run_cmd(["npm", "install", "--prefix", tmp, "--no-audit", "--no-fund", "@electric-sql/pglite@0.3.16"])
        result = run_cmd(["node", str(ROOT / "supabase/tests/lf_evaluator_independent_revision_pg17.mjs"),
            str(pathlib.Path(tmp) / "node_modules/@electric-sql/pglite/dist"),
            str(ROOT / "supabase/tests/fixtures/lf_evaluator_creator_fixture_v1.json")], check=False)
    print(result.stdout + result.stderr, flush=True)
    return result


def run_creator_registry_checks(changed):
    result = None

    def once():
        nonlocal result
        if result is None:
            result = _creator_registry_pg17()
        return result

    run_creator_flexible_r02(changed, once)
    run_creator_flexible_r03(changed, once)
    # Keep the existing order. R06 runs a different program and cannot reuse this result.
    run_creator_flexible_r06(changed)
    run_creator_flexible_r09(changed)
    run_creator_flexible_r04(changed, once)


# R02 uses the existing isolated component carrier, not the Núcleo-only
# replay fixture. Additive: no modification of other fronts or their checks.
def run_creator_flexible_r02(changed=None, carrier=None):
    # Deprecated standalone entry point. Retained for isolated replay.
    if changed is None:
        changed = _creator_changed_paths()
    if not any(re.fullmatch(r"supabase/migrations/\d{14}_lf_creator_flexible_r02_v1\.sql", path) for path in changed):
        return
    sources = list(MIG.glob("*_lf_creator_flexible_r02_v1.sql"))
    common = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    expected = ("registration_no_activation", "static_resolvers", "unknown_type_and_all_failures",
                "missing_resolvers_fail_closed", "l09_operation_step_successor")
    report = common["ValidationReport"](("source", "carrier", *expected), name="creator-flexible-r02")
    report.check("source", len(sources) == 1, "R02_SOURCE_NOT_UNIQUE", {"action": "Resolve the single exact R02 migration"})
    if len(sources) == 1:
        result = (carrier or _creator_registry_pg17)()
        report.check("carrier", result.returncode == 0 and "PASS PG17" in result.stdout,
                     "R02_PG17_CARRIER_FAILED", {"action": "Correct the first causal PG17 failure and rerun"})
        lines = result.stdout.splitlines()
        for case in expected:
            report.check(case, lines.count("R02_PG17_PASS " + case) == 1,
                         "R02_CASE_NOT_ATTESTED", {"case": case, "action": "Run and pass the exact missing case"})
    else:
        for domain in ("carrier", *expected):
            report.check(domain, False, "R02_SOURCE_UNAVAILABLE", {"action": "Restore the exact migration and rerun"})
    report.raise_if_failed()
    print("R02_CREATOR_FLEXIBLE_PG17_PASS 5/5 fixture_only=true", flush=True)

# R03 graph qualification, using the established component registry carrier.
def run_creator_flexible_r03(changed=None, carrier=None):
    # Deprecated standalone entry point. Retained for isolated replay.
    if changed is None:
        changed = _creator_changed_paths()
    if not any(re.fullmatch(r"supabase/migrations/\d{14}_lf_creator_flexible_r03_v1\.sql", path) for path in changed):
        return
    sources = list(MIG.glob("*_lf_creator_flexible_r03_v1.sql"))
    common = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    expected = ("legacy_explicit_order_and_judges", "mixed_legacy_and_explicit",
                "all_failures_cycle_inactive_missing_major_order", "absent_and_ambiguous_order", "scale_120_steps")
    report = common["ValidationReport"](("source", "carrier", *expected), name="creator-flexible-r03")
    report.check("source", len(sources) == 1, "R03_SOURCE_NOT_UNIQUE", {"action": "Resolve the single exact R03 migration"})
    if len(sources) == 1:
        result = (carrier or _creator_registry_pg17)()
        report.check("carrier", result.returncode == 0 and "PASS PG17" in result.stdout,
                     "R03_PG17_CARRIER_FAILED", {"action": "Correct causal PG17 failure and rerun"})
        lines = result.stdout.splitlines()
        for case in expected:
            report.check(case, lines.count("R03_PG17_PASS " + case) == 1,
                         "R03_CASE_NOT_ATTESTED", {"case": case, "action": "Run and pass the exact missing case"})
    else:
        for domain in ("carrier", *expected):
            report.check(domain, False, "R03_SOURCE_UNAVAILABLE", {"action": "Restore exact migration and rerun"})
    report.raise_if_failed()
    print("R03_CREATOR_FLEXIBLE_PG17_PASS 5/5 fixture_only=true", flush=True)

# R04 extends the same exact registry and historical Creator PG17 carrier.
def run_creator_flexible_r04(changed=None, carrier=None):
    # Standalone launch retained for replay and rollback.
    if changed is None:
        changed = _creator_changed_paths()
    if not any(re.fullmatch(r"supabase/migrations/\d{14}_lf_creator_flexible_r04_v1\.sql", path) for path in changed):
        return
    common = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    expected = ("v1_and_in_progress_unchanged", "leaf_only", "root_descendants_only", "historical_revision_stable", "no_fabricated_pin_fail_closed")
    report = common["ValidationReport"](("carrier", *expected), name="creator-flexible-r04")
    result = (carrier or _creator_registry_pg17)()
    report.check("carrier", result.returncode == 0 and "PASS PG17" in result.stdout,
                 "R04_PG17_CARRIER_FAILED", {"action": "Correct the causal PG17 regression"})
    lines = result.stdout.splitlines()
    for case in expected:
        report.check(case, lines.count("R04_PG17_PASS " + case) == 1,
                     "R04_CASE_NOT_ATTESTED", {"case": case, "action": "Run and pass the exact case"})
    report.raise_if_failed()
    print("R04_CREATOR_FLEXIBLE_PG17_PASS 5/5 fixture_only=true no_cutover=true", flush=True)

# R06 runs its independent live-policy snapshot carrier (no live writes).
def run_creator_flexible_r06(changed=None):
    if changed is None:
        changed = _creator_changed_paths()
    migrations = [path for path in changed if re.fullmatch(r"supabase/migrations/\d{14}_lf_creator_flexible_r06_v1\.sql", path)]
    if not migrations:
        return
    sources = list(MIG.glob("*_lf_creator_flexible_r06_v1.sql"))
    if len(migrations) != 1 or len(sources) != 1 or sources[0] != ROOT / migrations[0]:
        raise RuntimeError("R06_REPLAY_SOURCE_NOT_UNIQUE")
    print("R06_REPLAY_SOURCE " + migrations[0], flush=True)
    common = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    expected = ("equivalence_10_profiles", "late_binding", "precedence_and_exclusion", "fail_closed_and_reference_integrity", "read_only_acl")
    report = common["ValidationReport"](("carrier", *expected, "equivalence_marker", "late_binding_marker"), name="creator-flexible-r06")
    with tempfile.TemporaryDirectory(prefix="lf-r06-skills-pg17-") as tmp:
        run_cmd(["npm", "install", "--prefix", tmp, "--no-audit", "--no-fund", "@electric-sql/pglite@0.3.16"])
        result = run_cmd(["node", str(ROOT / "supabase/tests/lf_creator_flexible_r06_pg17.mjs"), str(pathlib.Path(tmp) / "node_modules/@electric-sql/pglite/dist")], check=False)
    print(result.stdout + result.stderr, flush=True)
    report.check("carrier", result.returncode == 0, "R06_PG17_CARRIER_FAILED", {"action": "Correct the exact causal regression"})
    lines = result.stdout.splitlines()
    for case in expected:
        report.check(case, sum(line.startswith("R06_PG17_PASS " + case) for line in lines) == 1,
                     "R06_CASE_NOT_ATTESTED", {"case": case, "action": "Run and pass the exact case"})
    report.check("equivalence_marker", sum(line.startswith("R06_EQUIVALENCE_PASS 10/10 ") for line in lines) == 1,
                 "R06_EQUIVALENCE_MARKER_MISSING", {"action": "Accredit the exact ten-profile comparison"})
    report.check("late_binding_marker", lines.count("R06_LATE_BINDING_PASS") == 1,
                 "R06_LATE_BINDING_MARKER_MISSING", {"action": "Accredit late binding without profile changes"})
    report.raise_if_failed()
    print("R06_CREATOR_FLEXIBLE_PG17_PASS 5/5 fixture_only=true", flush=True)

# R08 uses exact Núcleo inheritance functions with isolated capability rows.
def run_creator_flexible_r09(changed):
    migrations = [p for p in changed if re.fullmatch(r"supabase/migrations/\d{14}_lf_creator_flexible_r09_v1\.sql", p)]
    reference_test = {"supabase/tests/lf_r09_reference_materialization_pg17.mjs", "supabase/tests/fixtures/lf_r09_reference_materialization_v1.json", "supabase/tests/lf_creator_flexible_r09_pg17.mjs"}.intersection(changed)
    reference_migrations = [p for p in changed if re.fullmatch(r"supabase/migrations/\d{14}_lf_r09_reference_consumption_v1\.sql", p)]
    if not migrations and not reference_test and not reference_migrations:
        return
    sources = list(MIG.glob("*_lf_creator_flexible_r09_v1.sql"))
    common = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    expected = ("first_observation", "reselection_idempotent", "retired_history", "metrics_and_all_failures", "bridge_regression")
    report = common["ValidationReport"](("source", "carrier", *expected, "bridge_marker", "reference_replay", "reference_rollback"), name="creator-flexible-r09")
    unique = len(sources) == 1 and (not migrations or (len(migrations) == 1 and sources[0] == ROOT / migrations[0]))
    report.check("source", unique, "R09_SOURCE_NOT_UNIQUE", {"action": "Resolve the single exact R09 migration"})
    if unique:
        with tempfile.TemporaryDirectory(prefix="lf-r09-receipts-pg17-") as tmp:
            run_cmd(["npm", "install", "--prefix", tmp, "--no-audit", "--no-fund", "@electric-sql/pglite@0.3.16"])
            result = run_cmd(["node", str(ROOT / "supabase/tests/lf_creator_flexible_r09_pg17.mjs"),
                str(pathlib.Path(tmp) / "node_modules/@electric-sql/pglite/dist")], check=False)
        print(result.stdout + result.stderr, flush=True)
        report.check("carrier", result.returncode == 0, "R09_PG17_CARRIER_FAILED", {"action": "Correct the exact causal failure and rerun"})
        lines = result.stdout.splitlines()
        for case in expected:
            report.check(case, lines.count("R09_PG17_PASS " + case) == 1,
                         "R09_CASE_NOT_ATTESTED", {"case": case, "action": "Run and pass the missing exact case"})
        report.check("bridge_marker", lines.count("R09_BRIDGE_REGRESSION_PASS") == 1,
                     "R09_BRIDGE_REGRESSION_MARKER_MISSING", {"action": "Compare the entire actual bridge output before and after R09"})
        report.check("reference_replay", sum(line.startswith("R09_MATERIALIZATION_REPLAY_PASS ") for line in lines)==1,
                     "R09_REFERENCE_REPLAY_MISSING", {"action":"Replay exact candidate migration and both consumer invocations"})
        report.check("reference_rollback", lines.count("R09_MATERIALIZATION_ROLLBACK_PASS")==1,
                     "R09_REFERENCE_ROLLBACK_MISSING", {"action":"Verify isolated transaction rollback"})
    else:
        for domain in ("carrier", *expected, "bridge_marker", "reference_replay", "reference_rollback"):
            report.check(domain, False, "R09_SOURCE_UNAVAILABLE", {"action": "Restore the exact migration and rerun"})
    report.raise_if_failed()
    print("R09_CREATOR_FLEXIBLE_PG17_PASS 5/5 fixture_only=true", flush=True)


def run_creator_flexible_r08(path):
    # Registry dependencies belong to the independent exact-source PG17 carrier.
    sources = list(MIG.glob("*_lf_creator_flexible_r08_v1.sql"))
    if sources != [path]:
        raise RuntimeError("R08_REPLAY_SOURCE_NOT_UNIQUE")
    source_sha = hashlib.sha256(path.read_bytes()).hexdigest()
    common = runpy.run_path(str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    expected = ("native_promoted_minor_no_profile_change", "major_coexistence_subscription", "exact_existing_binding", "all_reference_failures", "nucleus_inheritance_and_no_effect")
    report = common["ValidationReport"](("carrier", *expected), name="creator-flexible-r08")
    with tempfile.TemporaryDirectory(prefix="lf-r08-capability-pg17-") as tmp:
        run_cmd(["npm", "install", "--prefix", tmp, "--no-audit", "--no-fund", "@electric-sql/pglite@0.3.16"])
        result = run_cmd(["node", str(ROOT / "supabase/tests/lf_creator_flexible_r08_pg17.mjs"), str(pathlib.Path(tmp) / "node_modules/@electric-sql/pglite/dist")], check=False)
    print(result.stdout + result.stderr, flush=True)
    report.check("carrier", result.returncode == 0, "R08_PG17_CARRIER_FAILED", {"action": "Correct the causal PG17 regression"})
    lines = result.stdout.splitlines()
    for case in expected:
        report.check(case, lines.count("R08_PG17_PASS " + case) == 1,
                     "R08_CASE_NOT_ATTESTED", {"case": case, "action": "Run and pass the exact case"})
    report.raise_if_failed()
    if hashlib.sha256(path.read_bytes()).hexdigest() != source_sha:
        raise RuntimeError("R08_REPLAY_SOURCE_DRIFT")
    print("R08_CREATOR_FLEXIBLE_PG17_PASS 5/5 fixture_only=true; native_lineage_not_L09 sha256=" + source_sha, flush=True)

def run_profile_distribution():
    import sys
    base = sys.argv[sys.argv.index("--base") + 1]
    head = sys.argv[sys.argv.index("--head") + 1]
    if not {"supabase/migrations/20261221155530_lf_profile_distribution_v1.sql",
            "supabase/migrations/20261221160842_lf_transport_d_v1.sql"}.intersection(git("diff", "--name-only", base, head).splitlines()):
        return
    with tempfile.TemporaryDirectory(prefix="lf-distribution-pg17-") as tmp:
        run_cmd(["npm", "install", "--prefix", tmp, "--no-audit", "--no-fund", "@electric-sql/pglite@0.3.16"])
        result = run_cmd(["node", str(ROOT / "supabase/tests/lf_profile_distribution_pg17.mjs"), str(pathlib.Path(tmp) / "node_modules/@electric-sql/pglite/dist")])
        print(result.stdout, flush=True)


if __name__ == "__main__":
    from pase_recovery import runtime
    with runtime() as admitted_recovery:
        main(admitted_recovery=admitted_recovery)
        run_creator_registry_checks(_creator_changed_paths())

        run_profile_distribution()
