"""Successor of PROGRAMMING_ANALYSIS_LF, source-only. No checkout, effects or judge.
The existing step 70 remains the only authority; legacy entregar.py stays pinned.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import completar
import controles
import entregar
from readiness import ficha_readiness as fr, ficha_request_readiness as rr

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report"))
from validation_report import ValidationReport

DOMAINS = ("pins", "readiness", "lf_controls", "deferred", "traceability")
REQUIRED = {"screen_contract.json", "direct_rules.json", "effective_rules.json", "policies.json"}

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def material_digest(sources):
    return hashlib.sha256(json.dumps(sources,sort_keys=True,ensure_ascii=False).encode()).hexdigest()


def origin_binding(fact):
    """Exact typed binding, not a claim that the referenced object exists."""
    choices=[]
    if fact.get("tabla_ref") is not None or fact.get("columna_ref") is not None:
        if not all(isinstance(fact.get(k),str) and fact[k].strip() for k in ("tabla_ref","columna_ref")):
            return None
        choices.append({"kind":"PHYSICAL_COLUMN","table_ref":fact["tabla_ref"],"column_ref":fact["columna_ref"]})
    if fact.get("campo_id") is not None:
        if type(fact["campo_id"]) is not int or fact["campo_id"]<=0:
            return None
        choices.append({"kind":"FIELD","field_id":fact["campo_id"]})
    origin=fact.get("origin")
    if origin is not None:
        if not isinstance(origin,dict) or origin.get("kind") not in ("LOGICAL_FIELD","DERIVED","CALCULATED","SERVICE","EVENT","PARAMETER"):
            return None
        if not isinstance(origin.get("ref"),str) or not origin["ref"].strip():
            return None
        keys=("kind","ref","entity_ref","attribute_ref") if origin["kind"]=="LOGICAL_FIELD" else ("kind","ref")
        if not all(isinstance(origin.get(k),str) and origin[k].strip() for k in keys):
            return None
        choices.append({k:origin[k] for k in keys})
    # Conflicting representations must be reconciled by the source owner.
    return choices[0] if len(choices)==1 else None


def evaluate(folder, traces, nucleus, sources=None, *, expected_source_sha256=None):
    """Returns all deterministic failures and warnings. Does not assert G05 or PASS of step 70."""
    folder = Path(folder)
    out = ValidationReport(DOMAINS, name="programming-analysis-successor")
    gaps, defects, metrics = [], [], {}
    def pins(r):
        pin = json.loads((folder / "SOURCE_PIN.json").read_text())
        rows = pin.get("files", [])
        names = [x["file"] for x in rows]
        r.check("pins", len(names) == len(set(names)), "PIN_DUPLICATE")
        r.check("pins", REQUIRED <= set(names), "PIN_REQUIRED_MISSING", sorted(REQUIRED-set(names)))
        actual = {p.name for p in folder.glob("*.json")} - {"SOURCE_PIN.json"}
        r.check("pins", set(names)==actual, "PIN_FILE_SET_MISMATCH")
        for row in rows:
            name = row["file"]
            p = folder / name
            ok = Path(name).name == name and not p.is_symlink() and p.is_file()
            r.check("pins", ok and digest(p)==row["sha256"], "PIN_BYTES_MISMATCH", name)
    def readiness(r):
        contract, rules, general = fr.from_fixture(folder)
        gaps.extend(fr.gaps(contract, rules, error_rule_codes=general,
                    service_rules=rr.fixture_rules_from_folder(folder),
                    checklist_spec=fr.checklist(), pending=fr.fixture_pending(folder)))
        for row in gaps:
            if row["severity"]=="BLOQUEA":
                r.check("readiness", False, row["code"], row["path"])
    def lf_controls(r):
        f = controles.leer_ficha(folder)
        for problem in entregar.entrada_invalida(f,traces,nucleus):
            r.check("lf_controls",False,"LF_INPUT_INVALID",problem)
        defects.extend(controles.revisar(f,traces,nucleus))
        defects.extend(controles.vacios_declarados(controles.buscar_vacios(
            f,[{"codigo":g["code"],"severidad":g["severity"]} for g in gaps],
            {p["ruta"] for p in traces.get("paginas",[]) if p.get("fuente")}),traces))
        for d in defects:
            r.check("lf_controls",False,d["codigo"],d)
        for d in completar.desactualizados(folder,traces,nucleus):
            r.check("lf_controls",False,"LF_AGGREGATE_STALE",d)
    def deferred(r):
        # Never grant a waiver from the public sandbox's L1 rules or a self-declared pending.
        p=folder/"decision_asof.json"
        data=json.loads(p.read_text()) if p.is_file() else {}
        r.check("deferred",not data.get("deferred"),"DEFERRED_COMPETENT_AUTHORITY_REQUIRED",
                "Resolve via existing LF decision/contract; original legacy defer remains available for its pin.")
    def traceability(r):
        # Optional input is the explicit complete-module source snapshot, not a fabricated screen.
        if sources is None:
            r.check("traceability",False,"MODULE_SOURCE_SNAPSHOT_REQUIRED")
            return
        by_rule={(x["regla"],x["version"]):x for x in nucleus["vigentes"]}
        facts=sources["facts"]; tests=sources["tests"]
        metrics.update(rules=len(by_rule),facts=len(facts),tests=len(tests))
        r.check("traceability", bool(facts), "FACT_CATALOG_EMPTY")
        coverage={(x["regla"],x["version"]) for x in tests}
        for k in sorted(by_rule.keys()-coverage):
            r.check("traceability",False,"RULE_TEST_MISSING",list(k))
        for x in facts+tests:
            k=(x["regla"],x["version"])
            r.check("traceability",k in by_rule,"ORPHAN_RULE_VERSION",list(k))
        # The expected digest is an independent parameter from the governed
        # source readback, never a string accepted from the snapshot itself.
        # This source-only consumer cannot attest the caller's authority.
        pinned=r.check("traceability",isinstance(expected_source_sha256,str) and
                       material_digest(sources)==expected_source_sha256,
                       "ORIGIN_SOURCE_PIN_REQUIRED")
        origin_records=sources.get("origin_records",[])
        by_fact={}
        for row in origin_records:
            if not isinstance(row,dict):
                r.check("traceability",False,"ORIGIN_RECORD_INVALID")
                continue
            k=(row.get("hecho"),row.get("regla"),row.get("version"))
            by_fact.setdefault(k,[]).append(row)
        verified=[]
        for f in facts:
            k=(f["hecho"],f["regla"],f["version"])
            requested=origin_binding(f)
            rows=by_fact.get(k,[])
            record=rows[0] if len(rows)==1 else {}
            valid=(pinned and requested is not None and len(rows)==1
                   and record.get("binding")==requested
                   and record.get("negocio")==nucleus["negocio"]
                   and record.get("modulo")==nucleus["modulo"]
                   and isinstance(record.get("source_ref"),str) and bool(record["source_ref"].strip())
                   and isinstance(record.get("source_sha256"),str)
                   and re.fullmatch(r"[0-9a-f]{64}",record["source_sha256"]))
            if not r.check("traceability",valid,"FACT_ORIGIN_UNVERIFIED",f["hecho"]):
                continue
            verified.append(requested["kind"])
        metrics["facts_with_verified_origin"]=len(verified)
        metrics["facts_with_physical_origin"]=verified.count("PHYSICAL_COLUMN")
        metrics["facts_with_logical_origin"]=verified.count("LOGICAL_FIELD")
        metrics["facts_declared_calculated"]=sum(not f.get("campo_id") and not f.get("tabla_ref") and bool(f.get("tipo_dato")) and bool(f.get("unidad")) and len(str(f.get("descripcion") or "").strip())>=10 for f in facts)
        metrics["rules_with_tests"]=len(by_rule.keys() & coverage)
    for domain, fn in zip(DOMAINS,(pins,readiness,lf_controls,deferred,traceability)):
        out.run_domain(domain,fn)
    try:
        candidate_hash=entregar.huella(controles.leer_ficha(folder),traces,nucleus)
    except Exception:
        out.check("pins",False,"CANDIDATE_DIGEST_UNAVAILABLE")
        candidate_hash=None
    report=out.result()
    return {"state":"FALTA_REVISION" if out.passed else "CON_CORRECCIONES",
            "scope":"CANDIDATE_SOURCE_ONLY","effect_authority":False,
            "g05_official":False,"judge_step_70":"NOT_INVOKED",
            "validation_report":report,"gaps":gaps,"metrics":metrics,
            "candidate_sha256":candidate_hash,
            "source_material_sha256":material_digest(sources)}
