"""Successor of PROGRAMMING_ANALYSIS_LF, source-only. No checkout, effects or judge.
The existing step 70 remains the only authority; legacy entregar.py stays pinned.
"""
import hashlib
import json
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

def evaluate(folder, traces, nucleus, sources=None):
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
        for f in facts:
            # table+column OR explicit governed origin (service/derived/etc.); no forced physical column.
            physical=bool(f.get("tabla_ref") and f.get("columna_ref"))
            origin=f.get("origin")
            alternative=isinstance(origin,dict) and origin.get("kind") in ("DERIVED","CALCULATED","SERVICE","EVENT","PARAMETER") and bool(origin.get("ref")) and origin.get("ref") in sources.get("resolved_origin_refs", [])
            field=type(f.get("campo_id")) is int and f["campo_id"]>0
            if not (physical or field or alternative):
                r.check("traceability",False,"FACT_ORIGIN_UNVERIFIED",f["hecho"])
        metrics["facts_with_physical_origin"]=sum(bool(f.get("tabla_ref") and f.get("columna_ref")) for f in facts)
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
            "source_material_sha256":hashlib.sha256(json.dumps(sources,sort_keys=True,ensure_ascii=False).encode()).hexdigest()}
