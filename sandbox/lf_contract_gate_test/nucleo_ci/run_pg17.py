#!/usr/bin/env python3
"""Run the actual LF/SALY migrations and 17 autopruebas in a disposable PG17 container."""
import argparse
import hashlib
import json
import os
import pathlib
import re
import runpy
import subprocess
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

def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True)

def changed_core(base, head):
    if not base or not head or set(base) == {"0"}:
        raise RuntimeError("NUCLEO_CI_MISSING_BASE_OR_HEAD")
    paths = git("diff", "--name-only", base, head).splitlines()
    relevant = []
    if f4_conformance.needed(ROOT, base, head, paths):
        relevant.append(f4_conformance.MANIFEST)
    for path in paths:
        if path == ".github/workflows/pase.yml" or path.startswith(str(HERE.relative_to(ROOT)) + "/"):
            relevant.append(path)
        elif path.startswith("supabase/migrations/") and path.endswith(".sql"):
            diff = git("diff", "--unified=0", base, head, "--", path)
            # Include changed code even if a migration has a nonstandard name.
            if (CORE_NAME.fullmatch(pathlib.Path(path).name) or CORE_TEXT.search(diff)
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


def export_normative_candidate_readback(container, migration_sql, path, destination):
    """Exact isolated proposal readback for competent review; never a judgment."""
    anchor = "-- BEGIN NORMATIVE RELEASE GATE"
    if migration_sql.count(anchor) != 1:
        raise RuntimeError("NORMATIVE_CANDIDATE_REVIEW_BOUNDARY")
    prefix = migration_sql.split(anchor, 1)[0]
    if prefix.count("BEGIN;") != 1 or "COMMIT;" in prefix:
        raise RuntimeError("NORMATIVE_CANDIDATE_REVIEW_TRANSACTION")
    # The query reads only the proposed normative package, not execution
    # manifests, credentials or private runtime data. The candidate digest
    # is computed by the canonical function, never provided by the caller.
    query = """
SELECT jsonb_build_object(
  'schema_version','LF_NORMATIVE_CANDIDATE_REVIEW_READBACK_V1',
  'scope','ISOLATED_PG17_ROLLBACK_ONLY',
  'competent_judgment',false,
  'effect_authority',false,
  'packages',coalesce(jsonb_agg(jsonb_build_object(
    'rule',v.regla,'version',v.version,'package_sha256',
    plataforma.nucleo_hash_paquete_v1(v.regla,v.version),
    'ficha',v.ficha,'condition',v.condicion,'effect',v.efecto,
    'tests',(SELECT coalesce(jsonb_agg(jsonb_build_object(
      'n',t.n,'case',t.casuistica,'input',t.entrada,'expected',t.esperado)
      ORDER BY t.n),'[]'::jsonb) FROM plataforma.nucleo_regla_pruebas t
      WHERE t.regla=v.regla AND t.version=v.version),
    'evaluation',plataforma.nucleo_regla_evaluar_v1(v.regla,false),
    'judgment',(SELECT jsonb_build_object('hash_evaluado',j.hash_evaluado,'veredicto',j.veredicto,
      'modo',j.modo,'revisor_es_productor',j.revisor_es_productor,'llamadas_modelo',j.llamadas_modelo,
      'puntajes',j.puntajes) FROM plataforma.nucleo_juicios j
      WHERE j.regla=v.regla AND j.version=v.version ORDER BY j.id DESC LIMIT 1)
  ) ORDER BY v.regla,v.version),'[]'::jsonb))
FROM plataforma.nucleo_regla_versiones v WHERE v.estado='CANDIDATA';
ROLLBACK;
"""
    probe = psql(container, prefix + "\n" + query, check=False)
    if probe.returncode:
        print(probe.stdout + probe.stderr, flush=True)
        raise RuntimeError("NORMATIVE_CANDIDATE_REVIEW_READBACK_FAILED")
    lines = [line for line in probe.stdout.splitlines()
             if line.startswith("{") and "LF_NORMATIVE_CANDIDATE_REVIEW_READBACK_V1" in line]
    if len(lines) != 1:
        raise RuntimeError("NORMATIVE_CANDIDATE_REVIEW_READBACK_AMBIGUOUS")
    packet = json.loads(lines[0])
    packages = packet["packages"]
    if (not packages or len({(p["rule"],p["version"]) for p in packages}) != len(packages)
            or not all(re.fullmatch(r"[0-9a-f]{64}", p["package_sha256"]) for p in packages)):
        raise RuntimeError("NORMATIVE_CANDIDATE_REVIEW_PACKAGE_INVALID")
    packet.update(source_head=git("rev-parse","HEAD").strip(),
                  migration_path=path.relative_to(ROOT).as_posix(),
                  migration_sha256=hashlib.sha256(migration_sql.encode("utf-8")).hexdigest())
    destination = pathlib.Path(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(packet, ensure_ascii=False, sort_keys=True,
                                       separators=(",",":"))+"\n", encoding="utf-8")
    print("LF_NORMATIVE_CANDIDATE_REVIEW_READBACK count="+str(len(packages))
          +" artifact_sha256="+hashlib.sha256(destination.read_bytes()).hexdigest()
          +" competent_judgment=false effect_authority=false", flush=True)

# L01: read failure values from an isolated reproduction, not post-rollback
# assumptions. This deliberately supports a conservative SQL subset.
_GUARD_TOKEN=re.compile(r"\s+|--[^\n]*|/\*|\$[A-Za-z_][A-Za-z_0-9]*\$|\$\$|'(?:''|[^'])*'|\"(?:\"\"|[^\"])*\"|[A-Za-z_][A-Za-z_0-9]*|[0-9]+|:=|#>>|->>|#>|->|<>|!=|<=|>=|.",re.S)

def guard_tokens(source):
    """Lex SQL, keeping quoted bodies/comments out of the control grammar."""
    out=[]; pos=0
    while pos<len(source):
        hit=_GUARD_TOKEN.match(source,pos)
        if hit is None:
            raise ValueError("unrecognized SQL token")
        token=hit.group(); end=hit.end()
        if token=="/*":
            depth=1
            while depth:
                opening=source.find("/*",end)
                closing=source.find("*/",end)
                if closing<0:
                    raise ValueError("unclosed comment")
                if 0<=opening<closing:
                    depth+=1; end=opening+2
                else:
                    depth-=1; end=closing+2
        elif token.startswith("$") and token.endswith("$") and len(token)>1:
            close=source.find(token,end)
            if close<0:
                raise ValueError("unclosed dollar quote")
            end=close+len(token)
            out.append((source[pos:end],pos,end))
        elif not (token.isspace() or token.startswith("--")):
            if token in ("'",'"',"\\"):
                raise ValueError("unsupported quote or client command")
            out.append((token,pos,end))
        pos=end
    return out

_GUARD_OPERAND=re.compile(r"(?:[a-z_][a-z_0-9]*(?:\.[a-z_][a-z_0-9]*)?(?:\s*(?:->>|->|#>>|#>)\s*'(?:''|[^'\\])*')*|'(?:''|[^'\\])*'|[0-9]+)",re.I)
_GUARD_COMPARISON=re.compile(r"\s*(.*?)\s+(IS\s+(?:NOT\s+)?DISTINCT\s+FROM)\s+(.*?)\s*$",re.I|re.S)

def guarded_value_capture(source, observation):
    """Derive a bounded, rollback-only diagnostic from the exact failed SQL.
    No SQL supplied by the error detail is executed. Only direct local-value
    comparisons in a literal IF/ELSIF ... THEN RAISE are instrumented.
    """
    try:
        top=guard_tokens(source)
        words=[t[0].upper() for t in top]
        if words[:2]!=["BEGIN",";"] or words[-2:]!=["COMMIT",";"]:
            return None
        if any(w in {"BEGIN","COMMIT","ROLLBACK","ABORT","START","SAVEPOINT","PREPARE","END"} for w in words[2:-2]):
            return None
        matches=[]
        for idx,(token,start,end) in enumerate(top):
            if idx==0 or top[idx-1][0].upper()!="DO" or not token.startswith("$"):
                continue
            tag=re.match(r"\$[A-Za-z_0-9]*\$",token).group()
            body=source[start+len(tag):end-len(tag)]
            parts=guard_tokens(body)
            for k in range(3,len(parts)):
                if (parts[k-2][0].upper()=="RAISE" and parts[k-1][0].upper()=="EXCEPTION"
                    and parts[k][0].startswith("'")
                    and parts[k][0][1:-1].replace("''","'")==observation["literal"]
                    and parts[k-3][0].upper()=="THEN"):
                    previous=[i for i in range(k-3) if parts[i][0].upper() in ("IF","ELSIF")
                              and (i==0 or parts[i-1][0].upper()!="END")]
                    if previous:
                        matches.append((start+len(tag),body,parts,previous[-1],k-3,k-2))
        if len(matches)!=1:
            return None
        offset,body,parts,begin,then,raiser=matches[0]
        # Only split OR at the guard's top level. Reject ambiguous CASE/control
        # grammar rather than inventing its short-circuit semantics.
        expr=parts[begin+1:then]
        if not expr or any(t[0].upper() in ("CASE","WHEN","THEN","IF","ELSIF") for t in expr):
            return None
        depth=0; sections=[]; first=0
        for i,t in enumerate(expr):
            if t[0] in ("(","["): depth+=1
            elif t[0] in (")","]"): depth-=1
            if depth<0: return None
            if depth==0 and t[0].upper()=="OR":
                if i==first: return None
                sections.append(expr[first:i]); first=i+1
        if depth or first==len(expr):
            return None
        sections.append(expr[first:])
        terms=[]
        def operand_material(value):
            # Unknown SQL string literals need an explicit type for to_jsonb.
            v=value+"::text" if value.startswith("'") or value.upper()=="NULL" else value
            return "encode(sha256(convert_to(coalesce(to_jsonb("+v+")::text,'null'),'UTF8')),'hex')"
        def producers(value):
            match=re.match(r"[A-Za-z_][A-Za-z_0-9]*",value)
            if not match: return []
            name=match.group().lower()
            hits=[]
            for i,t in enumerate(parts[:begin]):
                if t[0].lower()!=name: continue
                next0=parts[i+1][0].upper() if i+1<len(parts) else ""
                prev0=parts[i-1][0].upper() if i else ""
                if next0==":=" or (prev0=="FOR" and next0=="IN") or prev0=="INTO":
                    line=source.count("\n",0,offset+t[1])+1
                    hits.append({"line":line,"kind":"ASSIGNMENT" if next0==":=" else "LOOP" if prev0=="FOR" else "SELECT_INTO"})
            return hits[-8:]
        for index,section in enumerate(sections):
            raw=body[section[0][1]:section[-1][2]].strip()
            match=_GUARD_COMPARISON.fullmatch(raw)
            # Parenthesized expressions, calls, subqueries and arbitrary casts
            # are never evaluated a second time by this diagnostic.
            if not match or not all(_GUARD_OPERAND.fullmatch(match[i]) for i in (1,3)):
                continue
            left,op,right=match.groups()
            terms.append({"index":index,"left":left,"right":right,"operator":op,
                          "left_sources":producers(left),"right_sources":producers(right),
                          "expression":raw,"left_sql":operand_material(left),"right_sql":operand_material(right)})
        if not terms or len(terms)>32:
            return None
        line=source.count("\n",0,offset+parts[raiser][1])+1
        quote=sql_literal
        payload=[]
        for t in terms:
            payload.append("jsonb_build_object('index',"+str(t["index"])+
                ",'predicate',("+t["expression"]+"),'left_sha256',"+t["left_sql"]+
                ",'right_sha256',"+t["right_sql"]+")")
        marker="LF_D07_GUARD_OPERANDS="
        if marker in source: return None
        notice="RAISE NOTICE '"+marker+"%', jsonb_build_array("+",".join(payload)+"); "
        at=offset+parts[raiser][1]
        # The original exception still executes. Even if the reproduced path
        # diverges, the outer transaction can only roll back.
        diagnostic=source[:at]+notice+source[at:top[-2][1]]+"ROLLBACK"+source[top[-2][2]:]
        return {"sql":diagnostic,"line":line,"terms":[{k:v for k,v in t.items() if k not in ("left_sql","right_sql","expression")} for t in terms],
                "term_count":len(sections),"marker":marker}
    except (ValueError,AttributeError,IndexError,TypeError):
        return None

def diagnostic_clone(container, sql, sql_runner):
    """Replay only in a disposable database copied from the rollback state."""
    mode=subprocess.check_output(["docker","inspect","--format","{{.HostConfig.NetworkMode}}",container],
                                 text=True,timeout=10).strip()
    if mode!="none":
        raise RuntimeError("DIAGNOSTIC_ISOLATION_UNVERIFIED")
    db="lf_d07_diag_"+uuid.uuid4().hex
    created=sql_runner(container,"CREATE DATABASE "+db+" TEMPLATE postgres;",database="template1",check=False)
    if created.returncode:
        raise RuntimeError("DIAGNOSTIC_CLONE_UNAVAILABLE")
    try:
        return sql_runner(container,sql,database=db,check=False)
    finally:
        dropped=sql_runner(container,"DROP DATABASE IF EXISTS "+db+" WITH (FORCE);",database="template1",check=False)
        if dropped.returncode:
            raise RuntimeError("DIAGNOSTIC_CLONE_CLEANUP_UNVERIFIED")

def rollback_only_sql(source):
    """Recognize the same single-transaction subset as operand capture."""
    try:
        tokens=guard_tokens(source)
        words=[t[0].upper() for t in tokens]
        if words[:2]!=["BEGIN",";"] or words[-2:]!=["COMMIT",";"]:
            return None
        if any(w in {"BEGIN","COMMIT","ROLLBACK","ABORT","START","SAVEPOINT","PREPARE","END"} for w in words[2:-2]):
            return None
        return source[:tokens[-2][1]]+"ROLLBACK"+source[tokens[-2][2]:]
    except (ValueError,IndexError,TypeError):
        return None

def read_guard_operands(container, source, observed, plan, sql_runner, observer):
    """Verify the same failure and capture only digests of local values."""
    base={"basis":"POST_ROLLBACK_CLONE_ORIGINAL_FAILURE_REPRODUCTION","line":plan["line"],
          "term_count":plan["term_count"],"source_sha256":hashlib.sha256(source.encode()).hexdigest(),
          "effect_authority":False,"root_cause_verified":False}
    try:
        result=diagnostic_clone(container,plan["sql"],sql_runner)
        rows=[line.split(plan["marker"],1)[1] for line in result.stderr.splitlines() if "NOTICE:" in line and plan["marker"] in line]
        again=observer(result.stderr)
        if (result.returncode==0 or len(rows)!=1 or again["literal"]!=observed["literal"]
                or again["details"]!=observed["details"] or again["context"]!=observed["context"]):
            return {**base,"status":"REPRODUCTION_NOT_EQUIVALENT","operands":[]}
        data=json.loads(rows[0])
        if not isinstance(data,list) or len(data)!=len(plan["terms"]):
            raise ValueError("operand readback shape")
        readback=[]
        for row,term in zip(data,plan["terms"]):
            if (not isinstance(row,dict) or row.get("index")!=term["index"]
                    or type(row.get("predicate")) is not bool or
                    not all(re.fullmatch(r"[0-9a-f]{64}",row.get(k,"")) for k in ("left_sha256","right_sha256"))):
                raise ValueError("operand readback invalid")
            readback.append({**term,**row,"state":"FAILED" if row["predicate"] else "SATISFIED"})
        return {**base,"status":"OBSERVED","operands":readback,
                "unobserved_terms":sorted(set(range(plan["term_count"]))-{r["index"] for r in readback}),
                "terminal_error_sha256":hashlib.sha256(result.stderr.encode()).hexdigest()}
    except (subprocess.SubprocessError,OSError,ValueError,TypeError,KeyError,RuntimeError):
        return {**base,"status":"PROBE_UNAVAILABLE","operands":[]}


# L02: compare an authenticated successful carrier from the same PR, not
# an arbitrary historical PASS or an archive from another mandate.
def governed_replay_notice_text(log,head):
    if not isinstance(log,str) or not re.fullmatch(r"[0-9a-f]{40}",head):
        return None
    plain=re.sub(r"\x1b\[[0-9;]*m","",log)
    plain=re.sub(r"(?m)^\S+Z[ \t]+","",plain)
    groups=re.split(r"(?m)^##\[group\]Run[^\n]*\n",plain)
    command='python3 sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py --base "$LF_NUCLEO_BASE_SHA" --head "$LF_NUCLEO_HEAD_SHA"'
    selected=[]
    for group in groups:
        env,sep,body=group.partition("##[endgroup]")
        if sep and command in env and re.search(r"(?m)^ *LF_NUCLEO_HEAD_SHA: "+head+r" *$",env):
            selected.append(body)
    return selected[0] if len(selected)==1 else None

def stable_notice_fields(log):
    """Only structured, unique digest/count/boolean fields; no free-text data."""
    values={}
    for line in log.splitlines():
        hit=re.search(r"\bNOTICE:\s+([A-Z][A-Z_0-9]{3,80})\s+(.*)$",line)
        if not hit:
            continue
        for field,value in re.findall(r"(?<!\S)([a-zA-Z_][a-zA-Z_0-9]*)=([0-9a-f]{64}|true|false|[0-9]{1,12})(?=\s|$)",hit[2]):
            values.setdefault((hit[1],field),set()).add(value)
    return {key:next(iter(v)) for key,v in values.items() if len(v)==1}

def source_history_readback(receiver,root,logical,current_source,current_stderr,terminal_log_reader):
    """Read a qualified historical baseline; comparisons remain hypotheses.

    Transport is read-only via the admitted receiver. Source identity and
    terminal step are checked independently. No old PASS transfers authority.
    """
    from urllib.parse import urlencode
    base={"status":"HISTORY_UNAVAILABLE","basis":"SAME_PR_SUCCESSFUL_GOVERNED_REPLAY",
          "effect_authority":False,"root_cause_verified":False,"historical_approval_transfer":False}
    def git_local(*args):
        return subprocess.check_output(["git",*args],cwd=root,timeout=20)
    try:
        head=receiver.head
        if (not re.fullmatch(r"[0-9a-f]{40}",head)
            or not re.fullmatch(r"supabase/migrations/[0-9]{14}_[a-zA-Z_0-9]+\.sql",logical)
            or git_local("show",head+":"+logical)!=current_source.encode()):
            return {**base,"reason":"CURRENT_SOURCE_NOT_VERIFIED"}
        api="repos/"+receiver.repo+"/actions"
        query=urlencode({"branch":receiver.branch,"event":"pull_request","status":"success","per_page":30})
        runs=receiver.gh(api+"/workflows/pase.yml/runs?"+query)
        eligible=[]
        for run in runs.get("workflow_runs",[]):
            old=run.get("head_sha","")
            if (type(run.get("id")) is not int or run["id"]>=int(receiver.run)
                or run.get("status")!="completed" or run.get("conclusion")!="success"
                or run.get("event")!="pull_request" or run.get("run_attempt")!=1
                or run.get("head_branch")!=receiver.branch
                or run.get("head_repository",{}).get("full_name")!=receiver.repo
                or not any(p.get("number")==receiver.pr_number for p in run.get("pull_requests",[]))
                or (run.get("path") or "").split("@",1)[0]!=".github/workflows/pase.yml"
                or not re.fullmatch(r"[0-9a-f]{40}",old) or old==head):
                continue
            if subprocess.run(["git","merge-base","--is-ancestor",old,head],cwd=root,
                              capture_output=True,timeout=20).returncode==0:
                eligible.append(run)
        # A bounded comparison probe; no arbitrary or unverified fallback.
        for run in sorted(eligible,key=lambda x:x["id"],reverse=True)[:3]:
            old=run["head_sha"]
            metadata=receiver.gh(api+"/runs/"+str(run["id"])+"/attempts/1/jobs?per_page=100")
            jobs=metadata.get("jobs",[])
            if metadata.get("total_count")!=len(jobs):
                continue
            selected=[j for j in jobs if j.get("name")=="PASE" and j.get("run_id")==run["id"]
                      and j.get("head_sha")==old and j.get("status")=="completed" and j.get("conclusion")=="success"
                      and any(s.get("name")=="Run authenticated governed migration replay"
                              and s.get("status")=="completed" and s.get("conclusion")=="success"
                              for s in j.get("steps",[]))]
            if len(selected)!=1:
                continue
            job=selected[0]
            old_paths=git_local("ls-tree","-r","--name-only",old,"supabase/migrations").decode().splitlines()
            suffix=pathlib.PurePosixPath(logical).name[15:]
            matches=[p for p in old_paths if re.fullmatch(r"supabase/migrations/[0-9]{14}_"+re.escape(suffix),p)]
            if len(matches)!=1:
                continue
            previous_path=matches[0]
            previous=git_local("show",old+":"+previous_path)
            raw=terminal_log_reader(receiver,job)
            if not isinstance(raw,bytes):
                continue
            old_text=governed_replay_notice_text(raw.decode("utf-8","replace"),old)
            if old_text is None:
                continue
            # The terminal step must have replayed the specific source.
            marker="NUCLEO_CI_REPLAY "+pathlib.PurePosixPath(previous_path).name
            markers=list(re.finditer(r"(?m)^NUCLEO_CI_REPLAY [^\r\n]+$",old_text))
            selected_markers=[i for i,m in enumerate(markers) if m.group().strip()==marker]
            if len(selected_markers)!=1:
                continue
            i=selected_markers[0]
            # Scope historical notices to the matched replay interval. Other
            # migrations can emit the same notice names with unrelated values.
            end=markers[i+1].start() if i+1<len(markers) else len(old_text)
            before=stable_notice_fields(old_text[markers[i].end():end])
            after=stable_notice_fields(current_stderr)
            compare=[{"notice":key[0],"field":key[1],"previous":before[key],"current":after[key],
                      "changed":before[key]!=after[key]} for key in sorted(before.keys()&after.keys())]
            changes=git_local("diff","--name-status","--no-renames",old,head).decode().splitlines()
            return {**base,"status":"VERIFIED_BASELINE","baseline":{"run_id":run["id"],"job_id":job["id"],
                "head":old,"terminal_log_sha256":hashlib.sha256(raw).hexdigest(),
                "source_path":previous_path,"source_sha256":hashlib.sha256(previous).hexdigest()},
                "current":{"head":head,"source_path":logical,
                           "source_sha256":hashlib.sha256(current_source.encode()).hexdigest()},
                "path_changed":previous_path!=logical,"source_bytes_equal":previous==current_source.encode(),
                "changed_path_count":len(changes),"changed_paths":changes[:100],
                "notice_comparison":compare,
                "next_action":"TRACE_CHANGED_VALUES_TO_AUTHORIZED_PRODUCERS_AND_TEST_COUNTERFACTUAL"}
        return {**base,"reason":"NO_QUALIFIED_BASELINE_IN_BOUNDED_SEARCH"}
    except (subprocess.SubprocessError,OSError,AttributeError,ValueError,TypeError,KeyError,RuntimeError):
        return {**base,"reason":"READBACK_UNAVAILABLE"}


# L03: derive a minimal historical intervention, not a bypass of a guard.
_LITERAL_TOKEN=re.compile(r"(?:'(?:''|[^'\\])*'|[0-9]+|TRUE|FALSE|NULL)",re.I)

def historical_assignment_intervention(source,previous,operands):
    """A single changed literal at an observed local producer is testable.
    Reject changes to requirements, guards, control flow and other source.
    This limited constructor establishes a causal boundary, never acceptance.
    """
    if operands.get("status")!="OBSERVED" or source==previous:
        return None
    try:
        top=guard_tokens(source)
        prior=guard_tokens(previous)
        if len(top)!=len(prior):
            return None
        changed=[i for i in range(len(top)) if top[i][0]!=prior[i][0]]
        if len(changed)!=1:
            return None
        i=changed[0]
        if i==0 or top[i-1][0].upper()!="DO" or prior[i-1][0].upper()!="DO":
            return None
        current_block,start,end=top[i]
        historical_block,_,_=prior[i]
        tag=re.match(r"\$[A-Za-z_0-9]*\$",current_block)
        if not tag or not historical_block.startswith(tag.group()) or not historical_block.endswith(tag.group()):
            return None
        tag=tag.group()
        a=guard_tokens(current_block[len(tag):-len(tag)])
        b=guard_tokens(historical_block[len(tag):-len(tag)])
        if len(a)!=len(b):
            return None
        diff=[j for j in range(len(a)) if a[j][0]!=b[j][0]]
        if len(diff)!=1:
            return None
        j=diff[0]
        if (j<2 or j+1>=len(a) or a[j-1][0]!=":=" or a[j+1][0]!=";"
                or not _LITERAL_TOKEN.fullmatch(a[j][0]) or not _LITERAL_TOKEN.fullmatch(b[j][0])
                or not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*",a[j-2][0])):
            return None
        # Match the observed failing predicate's left operand and its
        # source-local assignment candidate; do not modify expected/guard.
        name=a[j-2][0]
        line=source.count("\n",0,start+len(tag)+a[j-2][1])+1
        matches=[r for r in operands["operands"] if r["state"]=="FAILED"
                 and r["left"].lower()==name.lower()
                 and any(x["line"]==line and x["kind"]=="ASSIGNMENT" for x in r["left_sources"])]
        if len(matches)!=1:
            return None
        left=start+len(tag)+a[j][1]; right=start+len(tag)+a[j][2]
        candidate=source[:left]+b[j][0]+source[right:]
        # Strong byte equality rejects unrelated formatting and any other
        # semantic change. No source text is accepted from an error payload.
        if candidate!=previous or rollback_only_sql(candidate) is None:
            return None
        return {"candidate":candidate,"line":line,"variable":name,"operand":matches[0]["index"],
                "original_sha256":hashlib.sha256(source.encode()).hexdigest(),
                "counterfactual_sha256":hashlib.sha256(candidate.encode()).hexdigest()}
    except (ValueError,IndexError,TypeError,KeyError):
        return None

def run_assignment_counterfactual(container,source,observed,plan,sql_runner,observer):
    base={"basis":"POST_ROLLBACK_CLONES_SINGLE_HISTORICAL_ASSIGNMENT",
          "root_cause_verified":False,"causal_boundary_verified":False,
          "acceptance_revalidated":False,"effect_authority":False,
          "source_line":plan["line"],"variable":plan["variable"],
          "operand":plan["operand"],"source_sha256":plan["original_sha256"],
          "counterfactual_sha256":plan["counterfactual_sha256"]}
    if hashlib.sha256(source.encode()).hexdigest()!=plan["original_sha256"]:
        return {**base,"status":"SOURCE_MISMATCH"}
    original=rollback_only_sql(source)
    candidate=rollback_only_sql(plan["candidate"])
    if original is None or candidate is None or hashlib.sha256(plan["candidate"].encode()).hexdigest()!=plan["counterfactual_sha256"]:
        return {**base,"status":"UNSAFE_TRANSACTION"}
    try:
        control=diagnostic_clone(container,original,sql_runner)
        if control.returncode==0 or observer(control.stderr)!=observed:
            return {**base,"status":"CONTROL_NOT_REPRODUCED"}
        changed=diagnostic_clone(container,candidate,sql_runner)
        # A passed transaction with ROLLBACK only proves the localized
        # intervention removed the reproduced failure, not business validity.
        confirmed=(changed.returncode==0 and "ROLLBACK" in changed.stdout.splitlines())
        return {**base,"status":"CAUSAL_BOUNDARY_OBSERVED" if confirmed else "COUNTERFACTUAL_INSUFFICIENT",
                "causal_boundary_verified":confirmed,
                "control_sha256":hashlib.sha256((control.stdout+control.stderr).encode()).hexdigest(),
                "counterfactual_readback_sha256":hashlib.sha256((changed.stdout+changed.stderr).encode()).hexdigest(),
                "counterfactual_returncode":changed.returncode,
                "next_action":"VALIDATE_ORIGINAL_ACCEPTANCE_AND_REQUIREMENT" if confirmed else "CONTINUE_CAUSAL_INVESTIGATION"}
    except (subprocess.SubprocessError,OSError,ValueError,TypeError,KeyError,RuntimeError):
        return {**base,"status":"EXPERIMENT_UNAVAILABLE"}

def trace_terminal_replay_failure(container, path, result, *, admitted=None,
                                  source_root=ROOT, sql_runner=psql):
    """Use D07's existing incident entry on a real completed PG17 process.

    This port reads the exact source and isolated catalog. It is not the
    authenticated native repair carrier and cannot reserve an attempt or
    publish. Return unresolved evidence to the existing governed handoff.
    """
    module=runpy.run_path(str(HERE.parent/"adaptive_harness/native_operational_pg17/runner.py"))
    terminal_stderr=result.stderr
    observed=module["observed_process_failure"](terminal_stderr)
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
    guard_plan=guarded_value_capture(source,observed)
    guard_node="condition:operands"
    guard_probe="pg17://condition/operands"
    history_receiver=admitted.get("receiver") if isinstance(admitted,dict) else None
    history_enabled=callable(getattr(history_receiver,"gh",None)) and source_ref.startswith("supabase/migrations/")
    history_node="history:successful_replay"
    history_probe="github://actions/previous-successful-governed-replay"
    experiment_node="counterfactual:historical_assignment"
    experiment_probe="pg17://counterfactual/historical-assignment"
    def experiment_plan():
        history=evidence.get(history_node,{})
        if history.get("status")!="VERIFIED_BASELINE" or history.get("source_bytes_equal") or guard_node not in evidence:
            return None
        baseline=history["baseline"]
        try:
            prior=subprocess.check_output(["git","show",baseline["head"]+":"+baseline["source_path"]],
                                          cwd=source_root,timeout=20)
            if hashlib.sha256(prior).hexdigest()!=baseline["source_sha256"]:
                return None
            return historical_assignment_intervention(source,prior.decode("utf-8"),evidence[guard_node])
        except (OSError,subprocess.SubprocessError,ValueError,KeyError):
            return None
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
                        + ([producer_node] if producer_gaps else [])
                        + ([guard_node] if guard_plan else [])
                        + ([history_node] if history_enabled else [])),
                    "dependencies_complete":len(candidates)==1,"observations":incident["observations"]}
        if key==history_node and history_enabled:
            data=evidence.get(history_node)
            if data is None:
                return {**base,"source_ref":history_probe,"reason":"compare prior exact successful carrier"}
            return {**base,"source_ref":history_probe,
                    "evidence_ref":history_probe+"#"+hashlib.sha256(json.dumps(data,sort_keys=True).encode()).hexdigest(),
                    "history_readback":data,
                    "dependencies":[experiment_node] if experiment_plan() else [],
                    "reason":"historical differences are hypotheses, not verified causal origins"}
        if key==experiment_node:
            data=evidence.get(experiment_node)
            if data is None:
                return {**base,"source_ref":experiment_probe,"reason":"test exact historical producer intervention in separate clones"}
            return {**base,"source_ref":source_ref+"#L"+str(data["source_line"]),
                    "evidence_ref":experiment_probe+"#"+hashlib.sha256(json.dumps(data,sort_keys=True).encode()).hexdigest(),
                    "counterfactual_readback":data,"reason":"local causal boundary does not establish original acceptance"}
        if key==guard_node and guard_plan:
            data=evidence.get(guard_node)
            if data is None:
                return {**base,"source_ref":source_ref+"#L"+str(guard_plan["line"]),
                        "reason":"pre-rollback operand readback required"}
            return {**base,"source_ref":source_ref+"#L"+str(guard_plan["line"]),
                    "evidence_ref":guard_probe+"#"+hashlib.sha256(json.dumps(data,sort_keys=True).encode()).hexdigest(),
                    "operand_readback":data,
                    "dependencies":["operand:"+str(row["index"]) for row in data["operands"]],
                    "reason":"predicate evidence is not yet causal-origin proof"}
        if key.startswith("operand:") and guard_node in evidence:
            data=evidence[guard_node]
            row=next((r for r in data["operands"] if str(r["index"])==key.partition(":")[2]),None)
            if row is not None:
                return {**base,"state":row["state"],"dependencies_complete":row["state"]=="SATISFIED",
                        "source_ref":source_ref+"#L"+str(guard_plan["line"]),
                        "evidence_ref":guard_probe+"#"+hashlib.sha256(json.dumps(row,sort_keys=True).encode()).hexdigest(),
                        "operand":row,
                        "reason":"trace observed mismatch to executed producer; candidate assignments are not proof"}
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
            if experiment_node not in evidence and experiment_plan() and any(g["node"]==experiment_node for g in graph["unresolved"]):
                probes.append({"probe_ref":experiment_probe,"basis_ref":incident["evidence_ref"],
                    "node":experiment_node,"evidence_class":"DIRECT","cost_rank":1,
                    "available":True,"material":True,"read_only":True})
            if history_enabled and history_node not in evidence and any(g["node"]==history_node for g in graph["unresolved"]):
                probes.append({"probe_ref":history_probe,"basis_ref":incident["evidence_ref"],
                    "node":history_node,"evidence_class":"HISTORY","cost_rank":0,
                    "available":True,"material":True,"read_only":True})
            if guard_plan and guard_node not in evidence and any(g["node"]==guard_node for g in graph["unresolved"]):
                probes.append({"probe_ref":guard_probe,"basis_ref":incident["evidence_ref"],
                    "node":guard_node,"evidence_class":"DIRECT","cost_rank":0,
                    "available":True,"material":True,"read_only":True})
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
            if (key==experiment_node and key not in evidence and probe["probe_ref"]==experiment_probe
                and incident["artifact_sha256"]==artifact):
                plan=experiment_plan()
                if plan is None:
                    raise RuntimeError("NATIVE_REPAIR_CAUSE_EVIDENCE_REQUIRED")
                evidence[key]=run_assignment_counterfactual(container,source,observed,plan,sql_runner,module["observed_process_failure"])
                rb=inspect(incident,key)
                return {"verified":True,"probe_ref":experiment_probe,"evidence_ref":rb["evidence_ref"],
                        "read_only":True,"production_write":False,"paid_model_api_calls":0}
            if (key==history_node and history_enabled and key not in evidence
                and incident["artifact_sha256"]==artifact and probe["probe_ref"]==history_probe):
                evidence[key]=source_history_readback(history_receiver,source_root,source_ref,source,terminal_stderr,
                                                     module["terminal_actions_job_log"])
                readback=inspect(incident,key)
                return {"verified":True,"probe_ref":history_probe,"evidence_ref":readback["evidence_ref"],
                        "read_only":True,"production_write":False,"paid_model_api_calls":0}
            if (key==guard_node and guard_plan and key not in evidence
                and incident["artifact_sha256"]==artifact and probe["probe_ref"]==guard_probe):
                evidence[key]=read_guard_operands(container,source,observed,guard_plan,sql_runner,module["observed_process_failure"])
                result=inspect(incident,key)
                return {"verified":True,"probe_ref":guard_probe,"evidence_ref":result["evidence_ref"],
                        "read_only":True,"production_write":False,"paid_model_api_calls":0}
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
            # Verify the actual failed D04 release transaction did not leak an
            # activated effect contract or a published successor. Do not convert
            # rollback evidence into a successful replay.
            if path.name.endswith("_lf_harness_d04_sandbox_effect_authority_v1.sql"):
                rollback = sql_runner(container, """
                    SELECT jsonb_build_object(
                      'active_effect_contracts',(SELECT count(*) FROM public.lf_operation_contracts
                        WHERE operation_code='HARNESS_SANDBOX_AUDIT_LF' AND status='ACTIVE_ENFORCEMENT'
                          AND allowed->>'effect_class'='SANDBOX_SCOPED_WRITE'),
                      'current_bound_successor',(SELECT count(*) FROM plataforma.nucleo_regla_versiones
                        WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND version=4 AND estado='PUBLICADA'
                          AND vigente_hasta IS NULL));
                """,check=False)
                if rollback.returncode:
                    raise RuntimeError("D04_RELEASE_ROLLBACK_READBACK_FAILED")
                observed = json.loads(rollback.stdout)
                if observed != {"active_effect_contracts": 0, "current_bound_successor": 0}:
                    raise RuntimeError("D04_RELEASE_ROLLBACK_EFFECT_DRIFT")
                print("D04_RELEASE_ROLLBACK_READBACK active_contracts=0 published_successor=0 effect_authority=false",flush=True)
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
            paths[path.name] = path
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

def hydrate_normative_producer_replay_dependencies(container, sandbox_effect=False, *, materializer_predecessor=None):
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
    if sandbox_effect:
        # Qualify the existing EKB judges in this disposable carrier. Their
        # fixture PASS is source qualification, never a receipt for an E9
        # occurrence or a substitute for a fresh, authenticated preflight.
        strict_judge = ROOT / "gobernanza/judges/validate_s26_governance_ekb_gate_strict.py"
        strict_trial = run_cmd(["python3", str(strict_judge), "--self-test"])
        strict_result = json.loads(strict_trial.stdout)["self_test"]
        if strict_result.get("status") != "PASS" or strict_result.get("cases_passed", 0) <= 0:
            raise RuntimeError("D04_EXISTING_EKB_JUDGE_QUALIFICATION_FAILED")
        preflight_matrix = ROOT / "skills/profile_creator/evals/s26_learning_preflight_matrix.py"
        matrix_trial = run_cmd(["python3", str(preflight_matrix)])
        matrix_result = json.loads(matrix_trial.stdout)
        if matrix_result.get("result") != "PASS" or not all(
                matrix_result.get("checks", {}).get(k) is True for k in (
                    "declarative_pass_without_execution_blocks",
                    "duplicate_prevention_receipt_blocks",
                    "cross_profile_replay_blocks",
                    "untrusted_binding_blocks")):
            raise RuntimeError("D04_EXISTING_EKB_RECEIPT_NEGATIVE_FAILED")
        # Reuse existing validators for unrelated consumers; do not qualify
        # fixture evidence as an actual EKB preflight or provider receipt.
        if matrix_result["count"] < 29:
            raise RuntimeError("D04_SHARED_EKB_MATRIX_COVERAGE_INCOMPLETE")
        native_matrix = ROOT / "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/test_native_evaluation_plan_check.py"
        native_trial = run_cmd(["python3", str(native_matrix)])
        print(native_trial.stdout + native_trial.stderr, flush=True)
        print("D04_SHARED_VALIDATOR_QUALIFICATION"
              + " ekb_cases=" + str(matrix_result["count"])
              + " native_binding_matrix=PASS fixture_only=true effect_authority=false", flush=True)
        # Existing host probe explicitly separates CI channel provenance
        # from native runtime attestation. Never promote it to model identity.
        native_probe = runpy.run_path(str(ROOT / "sandbox/creative_factory/f3_host/auth_exec01_probe_v1.py"))
        native_probe["self_test"]()
        native_readback = native_probe["probe"](dict(__import__("os").environ))
        if (native_readback.get("native_runtime_attested") is not False
                or native_readback.get("independence_proven") is not False):
            raise RuntimeError("D04_CI_NATIVE_AUTHORITY_CONFLATED")
        print("D04_EXISTING_EKB_NATIVE_QUALIFICATION"
              + " ekb_judge_cases=" + str(strict_result["cases_passed"])
              + " ekb_receipt_cases=" + str(matrix_result["count"])
              + " ci_channel_attested=" + str(native_readback["current_ci_channel_attested"]).lower()
              + " native_runtime_attested=false fixture_only=true effect_authority=false", flush=True)
        # Reconstruct the *published* v3 declaration from its original reviewed
        # source and historical judgment. Only in disposable PG17. The new v4
        # candidate has no judgment or effect authority seeded by this replay.
        predecessor_path = next(iter(MIG.glob("*_lf_harness_normative_producer_materialization_v1.sql")), None)
        if predecessor_path is None or len(list(MIG.glob("*_lf_harness_normative_producer_materialization_v1.sql"))) != 1:
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:predecessor")
        predecessor_source = predecessor_path.read_text(encoding="utf-8")
        def reviewed_json(tag):
            token = "$" + tag + "$"
            # The same dollar delimiter can name a PL/pgSQL body elsewhere.
            # Select the unique JSON object, not an unrelated function body.
            objects = []
            parts = predecessor_source.split(token)
            for body in parts[1::2]:
                try:
                    value = json.loads(body)
                except json.JSONDecodeError:
                    continue
                if isinstance(value, dict):
                    objects.append(value)
            if len(objects) != 1:
                raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:" + tag)
            return objects[0]
        reviewed = reviewed_json("reviewed")
        reviewed_event = reviewed_json("snapshot")
        reviewed_scores = reviewed_json("scores")
        event_rows = [r for r in view_rows if r.get("provenance_valid") is True
                      and r.get("contract_snapshot") == reviewed_event]
        if len(event_rows) != 1:
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:reviewed_event")
        event_digest = event_rows[0]["contract_sha256"]
        if not re.fullmatch(r"[0-9a-f]{64}", event_digest):
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:event_digest")
        package_json = json.dumps(reviewed, ensure_ascii=False).replace("@REVIEWED_EVENT_DIGEST@", event_digest)
        psql(container, """
DO $d04_predecessor$
DECLARE
 package0 jsonb := """ + sql_literal(package_json) + """::jsonb;
 scores0 jsonb := """ + sql_literal(json.dumps(reviewed_scores, ensure_ascii=False)) + """::jsonb;
 current0 record; proposed0 jsonb; result0 jsonb; readback0 jsonb; rubric0 jsonb;
 digest0 text;
BEGIN
 SELECT version,estado,ficha INTO STRICT current0 FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='PUBLICADA' AND vigente_hasta IS NULL;
 SELECT jsonb_agg(jsonb_build_object('codigo',r.codigo,'dimension',r.dimension,'criterio',r.criterio) ORDER BY r.codigo)
 INTO rubric0 FROM plataforma.nucleo_rubrica r WHERE r.estado='ACTIVO';
 IF rubric0 IS DISTINCT FROM package0->'rubric'
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED: published predecessor rubric drift'; END IF;
 IF current0.version=2 THEN
  proposed0:=(package0->'ficha')||jsonb_build_object('pruebas',package0->'tests');
  result0:=plataforma.nucleo_regla_proponer_v1(proposed0,true);
  IF result0->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR result0->>'version' IS DISTINCT FROM '3'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED: predecessor proposal %',result0; END IF;
 ELSIF current0.version<>3 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED: predecessor version %',current0.version;
 END IF;
 SELECT jsonb_build_object('ficha',v.ficha,'tests',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
 FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version),'rubric',rubric0)
 INTO STRICT readback0 FROM plataforma.nucleo_regla_versiones v WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY' AND v.version=3;
 IF readback0 IS DISTINCT FROM package0 THEN
  RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED: exact predecessor package drift'; END IF;
 IF current0.version=2 THEN
  digest0:=plataforma.nucleo_hash_paquete_v1('VERSIONED_CONTRACT_BOUNDARY',3);
  -- Re-execute only the exact already published historical contextual review,
  -- verified above against the original ficha, cases and rubric. No v4 review.
  PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla','VERSIONED_CONTRACT_BOUNDARY','hash_evaluado',digest0,
   'veredicto','PASS','juez','GPT-6.2','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,
   'evidencia_ref',""" + sql_literal(str(predecessor_path.relative_to(ROOT)) + "#contextual-judgment") + """,'puntajes',scores0));
  result0:=plataforma.nucleo_regla_promover_v1('VERSIONED_CONTRACT_BOUNDARY',NULL);
  IF result0->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO'
  THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED: predecessor promotion %',result0; END IF;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones WHERE regla='VERSIONED_CONTRACT_BOUNDARY'
   AND version=3 AND estado='PUBLICADA' AND vigente_hasta IS NULL AND ficha#>>'{aplicabilidad,binding_state}'='BOUND')
 THEN RAISE EXCEPTION 'NORMATIVE_SUCCESSOR_BINDING_REQUIRED: predecessor readback'; END IF;
END $d04_predecessor$;
""")
        # Exact existing sandbox policy reader, not a fake successful writer.
        governed_source = source("lf_harness_governed_db_materialization_v1")
        binding_start = "CREATE OR REPLACE FUNCTION private.lf_harness_sandbox_contract_binding_v1("
        binding_end = "-- Exact bridge material for the existing pre-reservation seam"
        if function_missing("private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)"):
            psql(container, segment(governed_source, binding_start, binding_end))
        # D04 uses the published D03 producer definitions in the exact catalog
        # before constructing event declarations; absence is a replay dependency,
        # not an absent live producer. Preserve the original definitions and ACLs.
        for signature, first, end in (
            ("private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)", "lf_harness_contract_input_shape_v1", "$shape$;"),
            ("private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)", "lf_harness_no_effect_mode_contract_v1", "$mode$;"),
            ("private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb)", "lf_harness_contract_version_transition_v1", "$version$;"),
            ("private.lf_harness_required_output_v1(jsonb,jsonb)", "lf_harness_required_output_v1", "$output$;"),
            ("private.lf_harness_contract_boundary_readback_v1(text,text,text,text)", "lf_harness_contract_boundary_readback_v1", "$boundary$;"),
        ):
            anchor = "CREATE OR REPLACE FUNCTION private." + first + "("
            revoke = "REVOKE ALL ON FUNCTION " + signature
            if predecessor_source.count(anchor) != 1 or predecessor_source.count(revoke) != 1:
                raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:" + signature)
            begin = predecessor_source.index(anchor)
            finish = predecessor_source.index(end, begin) + len(end)
            acl_begin = predecessor_source.index(revoke, finish)
            acl_end = predecessor_source.index(";", acl_begin) + 1
            if predecessor_source[finish:acl_begin].strip():
                raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:" + signature)
            if function_missing(signature):
                psql(container, predecessor_source[begin:finish] + "\n" + predecessor_source[acl_begin:acl_end])
            if function_missing(signature):
                raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:" + signature)
        print("D04_PUBLISHED_RESOLVER_HYDRATION_PASS count=5 fixture_only=true effect_authority=false", flush=True)
        # Reuse the published existing material producer before replacing it;
        # the migration creates no new routine or grants.
        if function_missing("private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)"):
            psql(container, segment(predecessor_source,
                "CREATE OR REPLACE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(",
                "REVOKE ALL ON FUNCTION private.lf_harness_prepare_fact_material_candidate_v1("))
            psql(container, "REVOKE ALL ON FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;")
        print("D04_PREDECESSOR_DECLARATION_PARITY version=3 fixture_only=true effect_authority=false", flush=True)
        # Reconstruct the typed effect frontier from schema-only catalog readback.
        # The snapshot must never seed a dispatch, reserve an effect, or assert authority.
        effect_projection = json.loads((HERE / "sandbox_effect_schema_readback.json").read_text(encoding="utf-8"))
        # Human-decision classification is an existing live dependency of
        # the scoped technical-decision boundary. Hydrate the published
        # classification registry (including its actual nonempty data), never
        # an empty stand-in or a synthetic authorization/decision receipt.
        decision_source = source("human_decision_policy_registry_v1")
        decision_projection = effect_projection["human_decision_classification_readback"]
        classes_relation = "private.lf_human_decision_classes_v1"
        rules_relation = "private.lf_human_decision_classification_rules_v1"
        if relation_missing(classes_relation) != relation_missing(rules_relation):
            raise RuntimeError("NORMATIVE_REPLAY_HUMAN_DECISION_PARTIAL_SCHEMA")
        if relation_missing(classes_relation):
            psql(container, segment(decision_source,
                "create table if not exists private.lf_human_decision_classes_v1 (",
                "create table if not exists private.lf_human_decision_route_policies_v1 ("))
            psql(container, segment(decision_source,
                "create or replace function private.fn_lf_human_decision_rule_sha_v1(",
                "create or replace function private.fn_lf_human_decision_route_policy_sha_v1("))
            psql(container, segment(decision_source,
                "create or replace function private.fn_lf_human_decision_rule_guard_v1()",
                "create or replace function private.fn_lf_human_decision_route_policy_guard_v1()"))
            for relation in (classes_relation, rules_relation):
                psql(container, "ALTER TABLE " + relation + " ENABLE ROW LEVEL SECURITY; "
                     "REVOKE ALL ON " + relation + " FROM PUBLIC,anon,authenticated;")
            psql(container, segment(decision_source,
                "insert into private.lf_human_decision_classes_v1(", "do $seed$"))
            # Reuse the complete published classification loop, stopping
            # before human authority route policies. No human receipt is seeded.
            seed = segment(decision_source, "do $seed$", "  for v_policy in")
            psql(container, seed + "end\n$seed$;")
        for relation, key in ((classes_relation, "classes"), (rules_relation, "rules")):
            rows = decision_projection[key]
            if not rows or any(set(row) != set(rows[0]) for row in rows):
                raise RuntimeError("NORMATIVE_REPLAY_HUMAN_DECISION_READBACK_UNRESOLVED:" + relation)
            exact_rows(relation, rows, list(rows[0]))
        if psql(container, "SELECT NOT EXISTS(SELECT 1 FROM " + rules_relation
                + " r WHERE r.rule_sha256 IS DISTINCT FROM private.fn_lf_human_decision_rule_sha_v1("
                "r.rule_code,r.producer_code,r.subject_type,r.attribute_name,r.attribute_value,"
                "r.decision_class,r.priority,r.status));").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_HUMAN_DECISION_DIGEST_DRIFT")
        print("D04_HUMAN_DECISION_CLASSIFICATION_PARITY classes=" + str(len(decision_projection["classes"]))
              + " rules=" + str(len(decision_projection["rules"])) + " fixture_only=true effect_authority=false", flush=True)
        # D03's older bootstrap projection is deliberately retained for D03
        # replay. D04 starts at the subsequently published D03 contract, not
        # at the one-event bootstrap. Use the existing isolated readback only.
        published = effect_projection["published_predecessor_readback"]
        if (ROOT / published["source_path"] != predecessor_path
                or git("hash-object", str(predecessor_path)).strip() != published["source_blob_sha"]):
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:published_predecessor")
        history = published["rows"]
        if (len(history) != 2 or history[0]["status"] != "SUPERSEDED"
                or history[1]["status"] != "ACTIVE"
                or any(row["allowed"].get("runtime_effect_enabled") is not False
                       or row["allowed"].get("production_allowed") is not False
                       or row["allowed"].get("sandbox_only") is not True for row in history)
                or history[1]["allowed"]["lifecycle"]["predecessor"]["contract_sha256"] != history[0]["contract_sha"]
                or history[1]["contract_path"] != published["source_path"]
                or {ev["harness_action"] for ev in history[1]["allowed"]["lifecycle"]["events"]} != {"PRODUCE", "COMPLETE"}):
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:published_predecessor_shape")
        for row in history:
            decl = {key: row[key] for key in ("operation_code", "contract_code", "contract_path", "allowed",
                                               "blocked", "required_before_write", "required_after_write")}
            if psql(container, "SELECT private.lf_sha256_jsonb_v1(" + sql_literal(json.dumps(decl))
                    + "::jsonb)=" + sql_literal(row["contract_sha"]) + ";").stdout.strip() != "t":
                raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:published_predecessor_digest")
        # Replace only the exact bootstrap preimage in the disposable DB.
        historical = history[0]
        if psql(container, "SELECT count(*)=1 FROM public.lf_operation_contracts WHERE operation_code="
                + sql_literal(historical["operation_code"]) + " AND contract_code="
                + sql_literal(historical["contract_code"]) + " AND contract_sha="
                + sql_literal(historical["contract_sha"]) + " AND status='ACTIVE';").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:bootstrap_preimage")
        psql(container, "UPDATE public.lf_operation_contracts SET status='SUPERSEDED', updated_at="
             + sql_literal(historical["updated_at"]) + "::timestamptz, updated_by_execution_id="
             + sql_literal(historical["updated_by_execution_id"]) + " WHERE operation_code="
             + sql_literal(historical["operation_code"]) + " AND contract_code="
             + sql_literal(historical["contract_code"]) + " AND contract_sha=" + sql_literal(historical["contract_sha"]) + ";")
        psql(container, "INSERT INTO public.lf_operation_contracts SELECT * FROM "
             "jsonb_populate_record(NULL::public.lf_operation_contracts,"
             + sql_literal(json.dumps(history[1])) + "::jsonb);")
        exact_rows("public.lf_operation_contracts", history, list(history[0]))
        print("D04_PUBLISHED_PREDECESSOR_EVENT_PARITY actions=2 fixture_only=true effect_authority=false", flush=True)
        # Project the actual inactive contract only, with exact source parity.
        # The historical D03 reader remains the only active lifecycle contract.
        inactive = effect_projection["inactive_contract_readback"]["row"]
        inactive_path = ROOT / inactive["contract_path"]
        expected_path = HERE.parent / "adaptive_harness/harness_sandbox_audit_contract_candidate.json"
        if inactive_path != expected_path or not inactive_path.is_file():
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:inactive_contract")
        source_contract = json.loads(inactive_path.read_text(encoding="utf-8"))
        if (inactive["status"] != "CANDIDATO_READ_ONLY"
                or any(inactive["allowed"].get(k) is not v for k, v in
                       {"sandbox_only": True, "production_allowed": False, "runtime_effect_enabled": False}.items())
                or set(source_contract) != {"operation_code", "contract_code", "contract_path", "allowed",
                                            "blocked", "required_before_write", "required_after_write"}
                or any(inactive[k] != v for k, v in source_contract.items())):
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:inactive_contract")
        inactive_json = sql_literal(json.dumps(inactive))
        contract_json = sql_literal(json.dumps(source_contract))
        if psql(container, "SELECT private.lf_sha256_jsonb_v1(" + contract_json + "::jsonb)="
                + sql_literal(inactive["contract_sha"]) + ";").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:inactive_contract_digest")
        psql(container, "INSERT INTO public.lf_operation_contracts SELECT * FROM "
             "jsonb_populate_record(NULL::public.lf_operation_contracts," + inactive_json + "::jsonb) "
             "ON CONFLICT(operation_code,contract_code) DO NOTHING;")
        if psql(container, "SELECT count(*)=1 FROM public.lf_operation_contracts c "
                "WHERE to_jsonb(c)=to_jsonb(jsonb_populate_record(NULL::public.lf_operation_contracts,"
                + inactive_json + "::jsonb));").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:inactive_contract_readback")
        print("D04_INACTIVE_CONTRACT_SOURCE_PARITY fixture_only=true effect_authority=false", flush=True)
        # The inactive contract alone cannot resolve the canonical operation
        # revision. Hydrate its actual registry and revision dependencies;
        # do not invent an operation or bypass the production revision function.
        catalog = effect_projection["operation_revision_catalog_readback"]
        registry = catalog["registry"]
        operation = inactive["operation_code"]
        if (registry["operation_code"] != operation
                or registry["status"] != "CANDIDATO_READ_ONLY"
                or registry["source_paths"] != [inactive["contract_path"]]):
            raise RuntimeError("NORMATIVE_REPLAY_OPERATION_REGISTRY_DRIFT")
        schema = (HERE.parent / "adaptive_harness/native_operational_pg17/schema.sql").read_text(encoding="utf-8")
        for relation, rows0 in (("lf_operation_registry", [registry]),
                ("lf_operation_judges", catalog["active_judges"]),
                ("lf_router_action_registry", catalog["active_router"])):
            qualified = "public." + relation
            if relation_missing(qualified):
                definitions = re.findall(r'CREATE TABLE "public"\."' + re.escape(relation) + r'" \([\s\S]*?\n\);', schema)
                if len(definitions) != 1:
                    raise RuntimeError("NORMATIVE_REPLAY_OPERATION_REVISION_SCHEMA:" + relation)
                psql(container, definitions[0])
            where = "operation_code=" + sql_literal(operation)
            if relation != "lf_operation_registry":
                where += (" AND status='ACTIVE'" if relation == "lf_router_action_registry"
                          else " AND status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')")
            actual = json.loads(psql(container, "SELECT coalesce(jsonb_agg(to_jsonb(r)),'[]'::jsonb) FROM "
                + qualified + " r WHERE " + where + ";").stdout)
            if not actual and rows0:
                psql(container, "INSERT INTO " + qualified + " SELECT * FROM jsonb_populate_recordset(NULL::"
                     + qualified + "," + sql_literal(json.dumps(rows0)) + "::jsonb);")
            # Compare typed DB values (including timestamp normalization).
            expected = "SELECT * FROM jsonb_populate_recordset(NULL::" + qualified + "," + sql_literal(json.dumps(rows0)) + "::jsonb)"
            actual_sql = "SELECT * FROM " + qualified + " WHERE " + where
            if psql(container, "SELECT NOT EXISTS((" + actual_sql + " EXCEPT ALL " + expected
                    + ") UNION ALL (" + expected + " EXCEPT ALL " + actual_sql + "));").stdout.strip() != "t":
                raise RuntimeError("NORMATIVE_REPLAY_OPERATION_REVISION_READBACK:" + relation)
        # Step rows were already hydrated from their actual catalog projection.
        step_expected = "SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_step_contracts," + sql_literal(json.dumps(catalog["active_steps"])) + "::jsonb)"
        step_actual = ("SELECT * FROM public.lf_operation_step_contracts WHERE operation_code="
                       + sql_literal(operation) + " AND status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')")
        if psql(container, "SELECT NOT EXISTS((" + step_actual + " EXCEPT ALL " + step_expected
                + ") UNION ALL (" + step_expected + " EXCEPT ALL " + step_actual + "));").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_OPERATION_REVISION_READBACK:steps")
        revision = psql(container, "SELECT public.lf_operation_revision_sha256_v1("
                        + sql_literal(operation) + ");").stdout.strip()
        if not re.fullmatch(r"[0-9a-f]{64}", revision):
            raise RuntimeError("NORMATIVE_REPLAY_OPERATION_REVISION_UNRESOLVED")
        print("D04_OPERATION_REVISION_CATALOG_PARITY registry=1 effect_authority=false fixture_only=true", flush=True)
        # Replay only actual catalog policy rows. These are declarations, not
        # occurrence receipts or executed prevention checks.
        ekb_policy_rows = effect_projection["pre_ekb_policy_readback"]["rows"]
        ekb_code = "CONTRACT-PRE-EKB-GATE-LF-v0.1"
        if (not ekb_policy_rows
                or len({row["operation_code"] for row in ekb_policy_rows}) != len(ekb_policy_rows)
                or any(row["contract_code"] != ekb_code or row["status"] != "ACTIVE_ENFORCEMENT"
                       or row["contract_path"] != "supabase://public.lf_operation_step_contracts/PRE_EKB_GATE"
                       or set(row) != set(inactive) for row in ekb_policy_rows)):
            raise RuntimeError("NORMATIVE_REPLAY_EKB_POLICY_SOURCE_UNRESOLVED")
        ekb_json = sql_literal(json.dumps(ekb_policy_rows))
        psql(container, "INSERT INTO public.lf_operation_contracts SELECT * FROM "
             "jsonb_populate_recordset(NULL::public.lf_operation_contracts," + ekb_json + "::jsonb) "
             "ON CONFLICT(operation_code,contract_code) DO NOTHING;")
        ekb_projected = ("SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_contracts,"
                         + ekb_json + "::jsonb)")
        ekb_live = ("SELECT * FROM public.lf_operation_contracts WHERE contract_code="
                    + sql_literal(ekb_code) + " AND status='ACTIVE_ENFORCEMENT'")
        if psql(container, "SELECT NOT EXISTS((" + ekb_live + " EXCEPT ALL " + ekb_projected
                + ") UNION ALL (" + ekb_projected + " EXCEPT ALL " + ekb_live
                + "));").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_EKB_POLICY_SOURCE_DRIFT")
        print("D04_EKB_POLICY_SOURCE_PARITY rows=" + str(len(ekb_policy_rows))
              + " fixture_only=true occurrence_receipt=false effect_authority=false", flush=True)
        effect_tables = effect_projection["tables"]
        allowed_effect_types = allowed_types | {"uuid"}
        created = set()
        if not effect_tables or len({t["relation"] for t in effect_tables}) != len(effect_tables):
            raise RuntimeError("NORMATIVE_REPLAY_CATALOG_SHAPE_INVALID:sandbox_effect")
        for table in effect_tables:
            relation = table["relation"]
            parts = relation.split(".")
            columns = table["columns"]
            names = [c["name"] for c in columns]
            if (len(parts) != 2 or parts[0] not in {"public", "private"}
                    or not all(identifier.fullmatch(x) for x in parts + names)
                    or len(set(names)) != len(names)
                    or any(c["type"] not in allowed_effect_types
                           or "column_default" not in c
                           or (c["column_default"] is not None and
                               (not isinstance(c["column_default"], str) or not c["column_default"].strip()))
                           or not isinstance(c["not_null"], bool) for c in columns)
                    or not isinstance(table["relrowsecurity"], bool)
                    or not isinstance(table["relforcerowsecurity"], bool)):
                raise RuntimeError("NORMATIVE_REPLAY_CATALOG_SHAPE_INVALID:" + relation)
            if relation_missing(relation):
                definitions = [
                    c["name"] + " " + c["type"]
                    + (" DEFAULT (" + c["column_default"] + ")" if c["column_default"] is not None else "")
                    + (" NOT NULL" if c["not_null"] else "")
                    for c in columns
                ]
                psql(container, "CREATE TABLE " + relation + "(" + ",".join(definitions) + ");")
                created.add(relation)
        # Add actual constraints after every relation exists. Existing objects
        # are compared, not silently rewritten or weakened to make replay pass.
        for table in effect_tables:
            relation = table["relation"]
            constraints = table["constraints"]
            if (len({c["name"] for c in constraints}) != len(constraints)
                    or any(not identifier.fullmatch(c["name"]) or c["type"] not in {"p", "u", "c", "f"}
                           or not isinstance(c["definition"], str) or not c["definition"].strip()
                           for c in constraints)):
                raise RuntimeError("NORMATIVE_REPLAY_CATALOG_SHAPE_INVALID:" + relation)
            if relation in created:
                for c in sorted(constraints, key=lambda c: c["type"] == "f"):
                    psql(container, "ALTER TABLE " + relation + " ADD CONSTRAINT " + c["name"] + " " + c["definition"] + ";")
                if table["relrowsecurity"]:
                    psql(container, "ALTER TABLE " + relation + " ENABLE ROW LEVEL SECURITY;")
                if table["relforcerowsecurity"]:
                    psql(container, "ALTER TABLE " + relation + " FORCE ROW LEVEL SECURITY;")
            rel = sql_literal(relation) + "::regclass"
            actual_columns = json.loads(psql(container,
                "SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),"
                "'not_null',a.attnotnull,'column_default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) "
                "FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum "
                "WHERE a.attrelid=" + rel + " AND a.attnum>0 AND NOT a.attisdropped;").stdout)
            actual_constraints = json.loads(psql(container,
                "SELECT coalesce(jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid,true),"
                "'type',contype) ORDER BY conname),'[]'::jsonb) FROM pg_constraint WHERE conrelid=" + rel + ";").stdout)
            security = json.loads(psql(container, "SELECT jsonb_build_array(relrowsecurity,relforcerowsecurity) "
                                        "FROM pg_class WHERE oid=" + rel + ";").stdout)
            if actual_columns != table["columns"]:
                raise RuntimeError("NORMATIVE_REPLAY_CATALOG_DEFAULT_DRIFT:" + relation)
            if actual_constraints != constraints or security != [table["relrowsecurity"], table["relforcerowsecurity"]]:
                raise RuntimeError("NORMATIVE_REPLAY_CATALOG_DRIFT:" + relation)
            if relation in created and psql(container, "SELECT count(*) FROM " + relation + ";").stdout.strip() != "0":
                raise RuntimeError("NORMATIVE_REPLAY_CATALOG_DRIFT:" + relation)
            print("NORMATIVE_REPLAY_SANDBOX_SCHEMA_PARITY relation=" + relation
                  + " columns=" + str(len(actual_columns)) + " constraints=" + str(len(actual_constraints))
                  + " fixture_only=true effect_authority=false", flush=True)
        # The catalog-only replay must also install the actual existing
        # typed writer whose digest is pinned by the inactive contract.
        # No dispatch, lease, effect or business record is created.
        policy = inactive["allowed"]["sandbox_construction"]
        target = policy["targets"][0]
        writer_signature = target["invoker_ref"]
        if (len(policy["targets"]) != 1
                or writer_signature != "private.lf_sandbox_run_record_v2(text,jsonb,jsonb)"
                or set(target["actions"]) != {"REGISTER_RUN"}):
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:sandbox_writer_scope")
        writer_source = source("lf_sandbox_construction_install_safe_v2")
        if function_missing(writer_signature):
            psql(container, segment(writer_source,
                "CREATE FUNCTION private.lf_sandbox_run_record_v2(",
                "CREATE FUNCTION private.lf_sandbox_effect_identity_v2("))
            acl = "REVOKE ALL ON FUNCTION " + writer_signature + " FROM PUBLIC,anon,authenticated,service_role;"
            if writer_source.count(acl) != 1:
                raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:sandbox_writer_acl")
            psql(container, acl)
            if psql(container, "SELECT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='supabase_read_only_user');").stdout.strip() == "t":
                psql(container, "REVOKE ALL ON FUNCTION " + writer_signature + " FROM supabase_read_only_user;")
        expected_writer = target["actions"]["REGISTER_RUN"]["invoker_definition_sha256"]
        actual_writer = psql(container, "SELECT encode(sha256(convert_to(pg_get_functiondef(to_regprocedure("
                             + sql_literal(writer_signature) + ")),'UTF8')),'hex');").stdout.strip()
        if actual_writer != expected_writer:
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:sandbox_writer_digest")
        if psql(container, "SELECT NOT has_function_privilege('service_role'," + sql_literal(writer_signature)
                + ",'EXECUTE') AND NOT has_function_privilege('anon'," + sql_literal(writer_signature)
                + ",'EXECUTE') AND NOT has_function_privilege('authenticated'," + sql_literal(writer_signature)
                + ",'EXECUTE');").stdout.strip() != "t":
            raise RuntimeError("NORMATIVE_REPLAY_DECLARATION_SOURCE_DRIFT:sandbox_writer_acl")
        print("D04_EXISTING_WRITER_SOURCE_PARITY fixture_only=true effect_authority=false", flush=True)
        # Reuse the actual published context reader and its dependencies.
        # Catalog/fixture hydration is limited to the disposable PG17 DB.
        context_src = source("lf_harness_adaptive_context_v1")
        shadow_src = source("lf_operation_step_attempts_shadow_v1")
        artifact_src = source("lf_harness_self_reference_normalization_v1")
        native_schema = (HERE.parent / "adaptive_harness/native_operational_pg17/schema.sql").read_text(encoding="utf-8")
        for relation in ("lf_operation_steps", "lf_operation_execution_steps", "lf_operation_step_judge_bindings"):
            if relation_missing("public." + relation):
                pattern = r'CREATE TABLE "public"\."' + relation + r'" \([\s\S]*?\n\);'
                definitions = re.findall(pattern, native_schema)
                if len(definitions) != 1:
                    raise RuntimeError("HARNESS_CONTEXT_SCHEMA_SOURCE_UNRESOLVED:" + relation)
                psql(container, definitions[0])
        context_relations = ("private.lf_harness_step_edges_v1",
                             "private.lf_harness_normalization_keys_v1",
                             "private.lf_harness_shadow_scope_v1")
        if all(relation_missing(x) for x in context_relations):
            psql(container, segment(shadow_src, "CREATE TABLE private.lf_harness_step_edges_v1 (",
                                    "CREATE TABLE private.lf_harness_evidence_integrity_patterns_v1 ("))
            # Apply the published scope schema evolution without seeding a consumer.
            pilot_src = source("lf_harness_reuse_pilot_v1")
            pilot_changes = re.findall(r"ALTER TABLE private\.lf_harness_shadow_scope_v1[\s\S]*?;", pilot_src)
            if len(pilot_changes) != 4:
                raise RuntimeError("HARNESS_CONTEXT_SCOPE_SCHEMA_SOURCE_DRIFT")
            psql(container, "\n".join(pilot_changes))
            scope_src = source("lf_harness_governed_reuse_scope_v1")
            psql(container, segment(scope_src, "ALTER TABLE private.lf_harness_shadow_scope_v1",
                                    "CREATE FUNCTION private.lf_harness_reuse_scope_allowed_v1("))
        elif any(relation_missing(x) for x in context_relations):
            raise RuntimeError("HARNESS_CONTEXT_PARTIAL_SCHEMA")
        if function_missing("private.lf_canonical_sha256_v1(jsonb)"):
            psql(container, segment(shadow_src, "CREATE FUNCTION private.lf_jcs_number_v1(",
                                    "-- 2. Append-only guard"))
        if function_missing("private.lf_harness_artifact_v1(jsonb,text,integer)"):
            psql(container, segment(artifact_src, "CREATE FUNCTION private.lf_harness_artifact_v1(",
                                    "CREATE FUNCTION private.lf_harness_artifact_bind_v1("))
        if relation_missing("private.lf_harness_context_reads_v1"):
            psql(container, segment(context_src, "CREATE TABLE private.lf_harness_context_reads_v1 (",
                                    "-- Shared resolution:"))
        context_signatures = ("private.lf_harness_context_target_v1(text,text)",
                              "private.lf_harness_context_sources_v1(text,integer,integer)",
                              "public.lf_harness_context_index_v1(text,text)",
                              "public.lf_harness_context_read_v1(text,text,text[],text[])")
        if all(function_missing(x) for x in context_signatures):
            psql(container, segment(context_src, "CREATE FUNCTION private.lf_harness_context_target_v1(",
                                    "COMMENT ON FUNCTION public.lf_harness_context_index_v1("))
        elif any(function_missing(x) for x in context_signatures):
            raise RuntimeError("HARNESS_CONTEXT_PARTIAL_ROUTINES")
        print("HARNESS_GENERIC_CONTEXT_BOOTSTRAP_PARITY routines=4 fixture_only=true effect_authority=false", flush=True)
        # The real gate execution table must be discovered from the published
        # source, not populated with successful synthetic preflight receipts.
        gate_source = source("lf_gate_check_observability_v1")
        gate_def = re.findall(r"(?is)create table if not exists public\.lf_operation_gate_check_results\s*\([\s\S]*?\n\);", gate_source)
        if len(gate_def) != 1:
            raise RuntimeError("HARNESS_EKB_GATE_SCHEMA_SOURCE_UNRESOLVED")
        if relation_missing("public.lf_operation_gate_check_results"):
            # The replay may not carry the unrelated operational error catalog.
            # Preserve all check columns, identity, uniqueness and check
            # constraints; omit only the two absent foreign error relations
            # in this disposable source projection.
            ddl = gate_def[0]
            for target in ("lf_ops.errores_catalogo(error_id)", "lf_ops.errores_ocurrencias(occurrence_id)"):
                relation, column = target[:-1].split("(")
                # A same-named legacy projection can lack the exact referenced
                # key. Only the disposable source projection may omit that FK.
                target_key = psql(container, """
                    SELECT EXISTS(
                      SELECT 1 FROM pg_constraint c JOIN pg_attribute a
                        ON a.attrelid=c.conrelid AND c.conkey=ARRAY[a.attnum]
                      WHERE c.conrelid=to_regclass(""" + sql_literal(relation) + """)
                        AND a.attname=""" + sql_literal(column) + """
                        AND NOT a.attisdropped AND c.contype IN ('p','u'));
                """).stdout.strip()
                if target_key != "t":
                    fragment = " references " + target
                    if ddl.count(fragment) != 1:
                        raise RuntimeError("HARNESS_EKB_GATE_FK_SOURCE_DRIFT")
                    ddl = ddl.replace(fragment, "")
            psql(container, ddl)
        print("HARNESS_SHARED_EVIDENCE_BOOTSTRAP operation_scope=* gate_schema=present receipt_seeded=false native_runtime_attested=false", flush=True)
        # Only published trusted resolver rows were hydrated above. No fixture
        # can register a native provider or manufacture its receipt.
        native_issuers = psql(container, """
            SELECT count(*) FROM private.lf_evidence_resolver_registry_v1
             WHERE active AND provider='GOVERNED_EXTERNAL'
               AND verification_method='NATIVE_PROVIDER_SESSION_ATTESTATION_V1'
               AND trust_level='TRUSTED_PROVIDER_BOUND';
        """).stdout.strip()
        if not native_issuers.isdigit():
            raise RuntimeError("HARNESS_NATIVE_ISSUER_READBACK_UNRESOLVED")
        print("HARNESS_NATIVE_ISSUER_BOOTSTRAP operation_scope=* registered_resolvers="
              + native_issuers + " receipt_seeded=false effect_authority=false", flush=True)
    print("NORMATIVE_PRODUCER_REPLAY_DEPENDENCIES_PRESENT declarative_registry_verified=true catalog_tables="
          + str(len(projection["tables"])) + " fixture_only=true effect_authority=false", flush=True)


def main(*,admitted_recovery=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--head", required=True)
    ap.add_argument("--force-fail", action="store_true")
    args = ap.parse_args()
    if git("rev-parse", "HEAD").strip() != args.head:
        raise RuntimeError("NUCLEO_CI_HEAD_MISMATCH")
    relevant = changed_core(args.base, args.head)
    if not relevant and not args.force_fail:
        print("NUCLEO_CI_NOT_APPLICABLE")
        return
    print("NUCLEO_CI_APPLICABLE " + ",".join(relevant), flush=True)
    name = "lf-nucleo-ci-" + uuid.uuid4().hex
    try:
        # No host port, no external network, no production URL or credentials.
        run_cmd(["docker", "run", "-d", "--network", "none", "--name", name,
                 "-e", "POSTGRES_HOST_AUTH_METHOD=trust", "postgres:17"])
        # The official image initializes on a temporary socket-only server.
        # Wait for a successful SQL read on the final loopback listener instead
        # of accepting pg_isready on the temporary socket before its shutdown.
        # Docker remains network-isolated; no host port is published.
        for _ in range(60):
            ready = run_cmd(["docker", "exec", name, "psql", "-h", "127.0.0.1",
                             "-X", "-U", "postgres", "-d", "postgres",
                             "-v", "ON_ERROR_STOP=1", "-Atqc", "SHOW server_version_num;"],
                            check=False)
            if ready.returncode == 0:
                break
            time.sleep(1)
        else:
            raise RuntimeError("NUCLEO_CI_PG17_NOT_READY")
        version = ready.stdout.strip()
        if not version.isdigit() or not 170000 <= int(version) < 180000:
            raise RuntimeError("NUCLEO_CI_NOT_PG17 " + version)
        print("NUCLEO_CI_PG17 " + version, flush=True)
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
            if re.fullmatch(r"\d{14}_lf_component_fact_producer_d03_consume_v1\.sql", path.name):
                replay_fact_producer_d03_registry(path)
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
            sandbox_effect_replay = ("CREATE OR REPLACE FUNCTION private.lf_sandbox_construction_apply_v2(" in migration_text
                                     and "plataforma.nucleo_regla_versiones" in migration_text)
            if not (normative_replay or sandbox_effect_replay) and not CORE_NAME.fullmatch(path.name) and "lf_router_downstream_authority_validate_v1" in migration_text:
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
            sandbox_effect_replay = ("CREATE OR REPLACE FUNCTION private.lf_sandbox_construction_apply_v2(" in migration_sql
                                     and "plataforma.nucleo_regla_versiones" in migration_sql)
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
            elif (sandbox_effect_replay or ("CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(" in migration_sql
                    and "private.lf_evidence_resolver_registry_v1" in migration_sql
                    and "plataforma.nucleo_regla_versiones" in migration_sql)):
                hydrate_normative_producer_replay_dependencies(name, sandbox_effect=sandbox_effect_replay)
                if sandbox_effect_replay:
                    psql(name, (HERE / "sandbox_effect_schema_pg17.sql").read_text(encoding="utf-8"))
                    # The canonical EKB base tables already exist in Supabase.
                    # Hydrate only their observed schema in disposable PG17.
                    if psql(name, "SELECT to_regclass('transversal.error_knowledge') IS NULL;").stdout.strip() == "t":
                        ekb_ddl = (HERE / "saly_ekb_hallazgos_fixture_pg17.sql").read_text(encoding="utf-8")
                        psql(name, ekb_ddl.replace("CREATE SCHEMA transversal;", "CREATE SCHEMA IF NOT EXISTS transversal;", 1))
                    if psql(name, "SELECT to_regclass('transversal.prevention_rules') IS NULL;").stdout.strip() == "t":
                        psql(name, """CREATE TABLE transversal.prevention_rules (
                          id uuid PRIMARY KEY DEFAULT gen_random_uuid(), regla_codigo text UNIQUE,
                          error_codigo text, regla text NOT NULL, justificacion text,
                          prioridad integer DEFAULT 100, activa boolean DEFAULT true,
                          created_at timestamptz DEFAULT now(), categoria text,
                          lifecycle_phase text, consumer_role text[]);""")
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
                    if sandbox_effect_replay:
                        values.append(hashlib.sha256(json.dumps(manifest,sort_keys=True).encode()).hexdigest())
                        # Use the exact published guard and reservation implementation;
                        # the isolated ledger is still a fixture, never live authority.
                        guard_source=(MIG/"20260920093000_lf_profile_execution_context_admission_wiring_v1.sql").read_text()
                        reserve_source=(MIG/"20260911025454_s30_c05_generic_execution_reliability_v1.sql").read_text()
                        def exact_definition(body,signature):
                            match=list(re.finditer(r"(?im)^create or replace function "+re.escape(signature)+r"\(",body))
                            if len(match)!=1:
                                raise RuntimeError("D04_PROVENANCE_SOURCE_AMBIGUOUS:"+signature)
                            start=match[0].start()
                            end=body.find("$function$;",start)
                            if end<0:
                                raise RuntimeError("D04_PROVENANCE_SOURCE_UNRESOLVED:"+signature)
                            return body[start:end+len("$function$;")]
                        schema=(HERE.parent/"adaptive_harness/native_operational_pg17/schema.sql").read_text()
                        indexes=[line for line in schema.splitlines() if line.startswith("CREATE UNIQUE INDEX lf_operation_execution_idempotency_uq ")]
                        if len(indexes)!=1:
                            raise RuntimeError("D04_PROVENANCE_IDEMPOTENCY_INDEX_UNRESOLVED")
                        if psql(name,"SELECT to_regclass('public.lf_operation_execution_idempotency_uq') IS NULL;").stdout.strip()=="t":
                            psql(name,indexes[0])
                        psql(name,exact_definition(reserve_source,"public.fn_lf_operation_reserve_execution_v1"))
                        psql(name,exact_definition(guard_source,"public.fn_lf_operation_provenance_guard_v1"))
                        psql(name,"CREATE TRIGGER trg_lf_operation_step_contracts_provenance_guard_v1 "
                             "BEFORE INSERT OR UPDATE OF operation_code, created_by_execution_id, updated_by_execution_id "
                             "ON public.lf_operation_step_contracts FOR EACH ROW EXECUTE FUNCTION public.fn_lf_operation_provenance_guard_v1();")
                        psql(name, "INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,"
                             "target_repo,target_path,status,manifest,created_by_execution_id,request_sha256,idempotency_key) VALUES ("
                             + ",".join(sql_literal(x) for x in values+[fixture_id]) + ");")
                        # The previous D04 source must fail the exact real guard.
                        negative=psql(name,"BEGIN; INSERT INTO public.lf_operation_step_contracts("
                            "operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,status,created_by_execution_id)"
                            " VALUES('HARNESS_SANDBOX_AUDIT_LF','PROVENANCE_NEGATIVE',99,99,'PROVENANCE_NEGATIVE','negative','NEGATIVE','NEGATIVE','ACTIVE',"
                            +sql_literal(fixture_id)+"); ROLLBACK;",check=False)
                        if not negative.returncode or "LF_OPERATION_PROVENANCE_CREATED_SCOPE_MISMATCH:" not in negative.stderr:
                            raise RuntimeError("D04_PROVENANCE_NEGATIVE_NOT_REPRODUCED")
                        print("D04_PROVENANCE_GUARD_NEGATIVE_PASS direct_train_rejected=true source_fixture=true",flush=True)
                    else:
                        psql(name, "INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,"
                             "target_repo,target_path,status,manifest,created_by_execution_id) VALUES ("
                             + ",".join(sql_literal(x) for x in values) + ");")
            if sandbox_effect_replay and "-- BEGIN D04 DECLARATIVE PROPOSAL" in migration_sql:
                # Qualify the source-only producer and selector prefix in a
                # separate transaction. Never bypass the full terminal gate.
                prefix = migration_sql.split("-- BEGIN D04 DECLARATIVE PROPOSAL", 1)[0]
                moment_tests = (HERE / "sandbox_effect_moment_pg17.sql").read_text(encoding="utf-8")
                if prefix.count("BEGIN;") != 1 or moment_tests.count("BEGIN;") != 1 or not moment_tests.rstrip().endswith("ROLLBACK;"):
                    raise RuntimeError("D04_SOURCE_ONLY_TRIAL_BOUNDARY")
                probe = psql(name, prefix + moment_tests.replace("BEGIN;", "", 1), check=False)
                if "HARNESS_GENERIC_CONTEXT_PASS consumers=2" not in probe.stderr:
                    print(probe.stdout + probe.stderr, flush=True)
                    raise RuntimeError("HARNESS_GENERIC_CONTEXT_TRIAL_FAILED")
                print(probe.stdout + probe.stderr, flush=True)
                if probe.returncode or "D04_EFFECT_PRODUCER_NEGATIVE_PASS" not in probe.stderr or "D04_MOMENT_RESOLVER_PARITY cases=6" not in probe.stderr or "D04_OPERATION_SCOPED_MOMENT_PARITY" not in probe.stderr or "D04_ALL_EXCLUDED_SELECTOR_PARITY" not in probe.stderr or "D04_NATIVE_DECLARED_PROVIDER_SOURCE_BOUND" not in probe.stderr:
                    raise RuntimeError("D04_SOURCE_ONLY_PRODUCER_TRIAL_FAILED")
            if sandbox_effect_replay and "-- END D04 DECLARATIVE PROPOSAL" in migration_sql:
                # Test the exact proposed rule and exact evaluator/publication
                # implementation before the separate full migration replay.
                # No synthetic positive qualification or effect is introduced.
                prefix = migration_sql.split("-- END D04 DECLARATIVE PROPOSAL", 1)[0]
                tests = (HERE / "producer_accreditation_pg17.sql").read_text(encoding="utf-8")
                if prefix.count("BEGIN;") != 1 or not tests.rstrip().endswith("ROLLBACK;"):
                    raise RuntimeError("PRODUCER_ACCREDITATION_TRIAL_BOUNDARY")
                probe = psql(name, prefix + tests, check=False)
                print(probe.stdout + probe.stderr, flush=True)
                if probe.returncode or "PRODUCER_ACCREDITATION_CONDITIONAL_PASS undeclared=NOT_REQUIRED fixed_scope=BLOCKED declaration_only=BLOCKED direct_publish=BLOCKED" not in probe.stderr:
                    raise RuntimeError("PRODUCER_ACCREDITATION_TRIAL_FAILED")
            review_destination = os.environ.get("LF_NORMATIVE_CANDIDATE_REVIEW_READBACK")
            if review_destination and "-- BEGIN NORMATIVE RELEASE GATE" in migration_sql:
                # Export is diagnostic only; preserve the ordinary terminal
                # replay and D07's causal observation even if export fails.
                try:
                    export_normative_candidate_readback(name, migration_sql, path, review_destination)
                except (RuntimeError, ValueError, OSError, subprocess.SubprocessError) as error:
                    print("LF_NORMATIVE_CANDIDATE_REVIEW_EXPORT_UNAVAILABLE " + str(error), flush=True)
            replay,recovery = replay_governed_migration(
                name,path,migration_sql,admitted=admitted_recovery)
            if replay.returncode:
                # A repaired sandbox artifact is not an exact-HEAD PASE PASS.
                # The admitted port owns continuation and independent revalidation.
                replay.check_returncode()
            if sandbox_effect_replay and "-- BEGIN D04 DECLARATIVE PROPOSAL" in migration_sql:
                print(replay.stdout + replay.stderr, flush=True)
            if sandbox_effect_replay:
                effect_moments = psql(name, (HERE / "sandbox_effect_moment_pg17.sql").read_text(encoding="utf-8"))
                print(effect_moments.stdout + effect_moments.stderr, flush=True)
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

if __name__ == "__main__":
    from pase_recovery import runtime
    with runtime() as admitted_recovery:
        main(admitted_recovery=admitted_recovery)
