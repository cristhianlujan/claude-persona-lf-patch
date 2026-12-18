"""P2c exact P4 clone; only candidate/fixture, no production receipts."""
import json
import runpy


def qualify(root, query, migration, replay_inputs):
    here = root / "sandbox/lf_contract_gate_test"
    p4 = runpy.run_path(str(here / "nucleo_ci/d06_live_pg17.py"))
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    baseline = p4["replay"](query, replay_inputs)
    # P4's shared type dispatcher resolves regprocedure constants even in a
    # non-EVALUATOR branch. Hydrate the exact existing evaluator entrypoints
    # in the disposable clone; do not replace the dispatcher or stub PASS.
    evaluator, = migration.parent.glob("*_lf_evaluator_independent_revision_v1.sql")
    ev = evaluator.read_text()
    start = ev.index("CREATE FUNCTION private.lf_evaluator_contract_v1")
    end = ev.index("INSERT INTO private.lf_component_types_v1", start)
    query("SET check_function_bodies=off;\n"+ev[start:end].replace("CREATE FUNCTION","CREATE OR REPLACE FUNCTION"))
    # Hydrate the FACT_PRODUCER type from its exact existing base migration.
    # The P4 clone has only the VALIDATOR fixture; no additional live authority.
    source, = migration.parent.glob("*_lf_component_fact_producer_base_v1.sql")
    body = source.read_text()
    start = body.index("CREATE FUNCTION private.lf_fact_producer_contract_v1")
    end = body.index("-- Extend existing static dispatch")
    query(body[start:end].replace("CREATE FUNCTION", "CREATE OR REPLACE FUNCTION"))
    start = body.index("CREATE OR REPLACE FUNCTION private.lf_fact_producer_implementation_valid_v1")
    end = body.index("INSERT INTO private.lf_component_revisions_v1", start)
    query(body[start:end])
    start = body.index("INSERT INTO private.lf_component_types_v1")
    end = body.index("INSERT INTO private.lf_component_revisions_v1",start)
    query(body[start:end])
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
      VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
       'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
       '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",code=migration.stem)
    snapshot = "SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v"
    rules_before = query(snapshot)
    query(migration.read_text())
    candidate = p4["replay"](query, replay_inputs)
    no_activation = query("""SELECT count(*)=0 AND private.lf_d06_ci_wait_fact_v1('ZZT-P4','local','9001') IS NULL
      FROM private.lf_component_activations_v1 WHERE component_type='FACT_PRODUCER' AND component_code='ci_wait_age_seconds'""").strip() == "t"
    rev = json.loads(query("""SELECT to_jsonb(r) FROM private.lf_component_revisions_v1 r
       WHERE component_type='FACT_PRODUCER' AND component_code='ci_wait_age_seconds'"""))
    report = common["ValidationReport"](name="p2c-ci-wait-age-pg17")
    report.check("registration_without_activation", no_activation and baseline == candidate and len(baseline)>0
                 and query(snapshot)==rules_before, "P2C_REGISTRATION_DRIFT",
                 {"action":"Preserve all published transitions, rules and qualification boundaries."})
    test = (here / "nucleo_ci/d06_ci_wait_age_pg17.sql").read_text()
    req = json.loads((here / "nucleo_ci/r_p2c_wait_age.json").read_text())
    rows = json.loads(query("BEGIN;\nSET LOCAL lf.p2c_requests=:'request';\n"+test+"\nROLLBACK;",request=json.dumps(req)))
    for k in ("age_below","age_at","age_above","no_reset","foreign","forged","missing","nonterminal_below","nonterminal_at","nonterminal_above",
              "legacy_parity","terminal_pass","rejected","earlier_deadline","no_effect","no_overlap","anchor_verified"):
        report.check(k,rows.get(k) is True,"P2C_WAIT_AGE_CASE_FAILED",{"action":"Inspect the server anchor and exact package conditions.","case":k})
    report.check("rollback",query(snapshot)==rules_before and query("""SELECT count(*)=0 FROM private.lf_component_activations_v1
      WHERE component_type='FACT_PRODUCER' AND component_code='ci_wait_age_seconds'""").strip()=="t",
      "P2C_FIXTURE_RESIDUE",{"action":"Rollback all isolated rules and activation fixtures."})
    print("P2C_WAIT_AGE_REVISION "+json.dumps(rev,sort_keys=True),flush=True)
    print("P2C_WAIT_AGE_CASES "+json.dumps(rows,sort_keys=True),flush=True)
    print("P2C_LEGACY_REPLAY "+json.dumps({"cases":len(baseline),"equal":baseline==candidate}),flush=True)
    report.raise_if_failed()
    print("P2C_WAIT_AGE_PG17_PASS 19/19 fixture_only=true",flush=True)
