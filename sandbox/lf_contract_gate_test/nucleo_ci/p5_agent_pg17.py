"""P5a on the exact isolated P4/D07 PostgreSQL 17 bridge."""
import json
import runpy


def qualify(root, query, migration, p4_before):
    here=root/"sandbox/lf_contract_gate_test"
    # Exact source identity for all legacy dispatch, claim, lane, and transition functions.
    snapshot="""SELECT jsonb_object_agg(p.oid::regprocedure::text,encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex'))
      FROM pg_proc p WHERE p.pronamespace IN ('private'::regnamespace,'public'::regnamespace)
      AND (p.proname LIKE 'lf_harness_dispatch_%' OR p.proname IN ('lf_execution_lane_v1','lf_execution_owner_declare_v1',
      'lf_execution_transition_decide_v1','lf_d06_validator_resolve_v1'));"""
    initial=json.loads(query(snapshot))
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
      VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",code=migration.stem)
    query(migration.read_text())
    common=runpy.run_path(str(here/"transversal_assets/validation_report/validation_report.py"))
    report=common["ValidationReport"](name="p5a-agent-pg17")
    later=json.loads(query(snapshot))
    report.check("legacy_sources",initial==later and any("dispatch_claim" in key for key in initial),
                 "P5A_LEGACY_SOURCE_DRIFT",{"action":"Restore exact #6058/#6066 legacy functions."})
    responses=json.loads(query("BEGIN;\n"+(here/"nucleo_ci/p5_agent_pg17.sql").read_text()+"\nROLLBACK;"))
    for name,res in responses.items():
        observed=res if name=="bad_descriptor" else res["validation_report"]
        calls=[]
        def deterministic():
            check=common["ValidationReport"](observed["domains"])
            for domain,status in observed["domains"].items():
                if status=="PASS":
                    check.check(domain,True,"")
            for failure in observed["failures"]:
                check.check(failure["domain"],False,failure["code"],failure["detail"])
            return check
        layered=common["run_layers"](deterministic,lambda _:calls.append(name))
        expected=int(name in ("variant_a","variant_b"))
        report.check(name,len(calls)==expected and layered["deterministic"]["verdict"]==observed["verdict"],
                     "P5A_LAYER_ORDER",{"action":"Run G05 before the cognitive callback."})
    # Run the unmodified P4 validation scenarios again; both positives and negatives must match.
    p4_sql=(here/"adaptive_harness/native_operational_pg17/d06_live_validation_pg17.sql").read_text().split("-- APPLY P4 HERE")[1]
    request=(here/"nucleo_ci/r_p2b/ci_rejected.json").read_text()
    p4_after=json.loads(query("BEGIN;\n"+p4_sql+"\nROLLBACK;",request=request))
    cases=[k for k,v in p4_after.items() if isinstance(v,bool)]
    report.check("p4_replay",bool(cases) and all(p4_after[k] is True and p4_before[k] is True for k in cases),
                 "P5A_P4_DRIFT",{"action":"Reconcile deterministic validation against the published P4."})
    print("P5A_PG17_RESPONSES "+json.dumps(responses,ensure_ascii=False),flush=True)
    print("P5A_PG17_P4_PARITY "+json.dumps({"cases":cases,"legacy_functions":len(initial)}),flush=True)
    report.raise_if_failed()
    print("P5A_AGENT_PG17_PASS",flush=True)
