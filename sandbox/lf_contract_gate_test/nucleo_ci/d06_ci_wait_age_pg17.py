"""P2c exact P4 clone; only candidate/fixture, no production receipts."""
import json
import runpy


def binding_cases(source):
    # The existing P2c transaction has already populated all four synthetic
    # published rules and a current producer; this never observes production.
    prep = """DO $binding$
    DECLARE request jsonb; pins jsonb; ctx jsonb;
    BEGIN
      SELECT jsonb_object_agg(regla,jsonb_build_object('version',version,'hash',hash)) INTO pins
      FROM plataforma.nucleo_regla_versiones
      WHERE regla IN ('ENF_CI_PENDING','ENF_CI_REJECTED','ENF_CI_STALLED','ENF_CI_UNDETERMINED_EXPIRED')
        AND estado='PUBLICADA' AND vigente_hasta IS NULL;
      SELECT ficha#>'{aplicabilidad,groups,0,moments,0,context}' INTO STRICT ctx
      FROM plataforma.nucleo_regla_versiones WHERE regla='ENF_CI_PENDING' AND estado='PUBLICADA' AND vigente_hasta IS NULL;
      ctx:=ctx||jsonb_build_object('domain','PLATAFORMA','event_contract_sha256',
          private.lf_sha256_jsonb_v1(jsonb_build_object('fixture','p2c-binding-event')));
      request:=jsonb_build_object('pins',pins,'context',ctx,'origin',
        jsonb_build_object('tipo','CHAT','ref','PG17 fixture binding only','solicitante','PG17 fixture'),
        'execution_id','ZZT-P4','step_id','local',
        'run_id',(10000+plataforma.nucleo_param_valor_v1('NUCLEO.CI_STALL_AFTER_SECONDS')::integer)::text);
      PERFORM set_config('lf.d06_binding_request',request::text,true);
      PERFORM set_config('lf.d06_binding_original',request::text,true);
    END $binding$;
    """
    def evaluate(label):
        return "UPDATE p2c_results SET value=value||jsonb_build_object('" + label + "',(" + source + "));\n"
    def mutate(expression):
        return ("DO $change$ BEGIN PERFORM set_config('lf.d06_binding_request',("
                + expression + ")::text,true); END $change$;\n")
    original = "current_setting('lf.d06_binding_original')::jsonb"
    return (prep + evaluate("candidate")
            + mutate(original + "#-'{pins,ENF_CI_PENDING}'") + evaluate("stale_pin")
            + mutate(original + "#-'{context,event_contract_sha256}'") + evaluate("missing_moment")
            + mutate(original + "||'{\"run_id\":\"99999\"}'::jsonb") + evaluate("foreign_run")
            + """UPDATE p2c_results SET value=value||jsonb_build_object('binding_controls',(
              SELECT coalesce(jsonb_agg(jsonb_build_object(
               'code',v.regla,'preserved',
                 p->'request'->'condicion'=v.condicion AND p#>>'{request,efecto}'=v.efecto
                 AND p#>>'{request,autoridad}'=v.autoridad AND (p#>>'{request,plazo_dias}')::int=v.plazo_dias
                 AND p#>>'{request,modo}'=v.ficha->>'modo' AND p#>>'{request,alcance}'=v.ficha->>'alcance'
                 AND (p#>>'{request,codigo_resultado}') IS NOT DISTINCT FROM (v.ficha->>'codigo_resultado'),
               'proposal',plataforma.nucleo_regla_proponer_v1(p->'request',false),
               'exact',plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,p#>'{request,aplicabilidad}',
                 current_setting('lf.d06_binding_original')::jsonb->'context')->>'status',
               'foreign',plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,p#>'{request,aplicabilidad}',
                 (current_setting('lf.d06_binding_original')::jsonb->'context')||
                  jsonb_build_object('event_contract_sha256',repeat('0',64)))->>'status'
              ) ORDER BY v.regla),'[]'::jsonb)
              FROM jsonb_array_elements(value#>'{candidate,proposals}') p
              JOIN plataforma.nucleo_regla_versiones v ON v.regla=p#>>'{predecessor,code}'
               AND v.version=(p#>>'{predecessor,version}')::int AND v.hash=p#>>'{predecessor,hash}'
            ));\n""")
 
 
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
    # The terminal PASS must have all four selected NO_MATCH rules, not an empty package.
    terminal_check = "r->>'decision'='LEGACY' AND jsonb_array_length(r->'applied')=0"
    assert test.count(terminal_check) == 1
    test = test.replace(terminal_check, terminal_check + """ AND
      (SELECT count(*) FROM jsonb_array_elements(r#>'{package_evaluation,selected_rules}') x
       WHERE x->>'rule_code' IN ('ENF_CI_PENDING','ENF_CI_REJECTED','ENF_CI_STALLED','ENF_CI_UNDETERMINED_EXPIRED')
       AND x->>'result'='NO_MATCH' AND x->>'applicability'='DUE')=4""")
    source = (here / "nucleo_ci/d06_rule_binding_candidate.sql").read_text().strip()
    test = test.replace("SELECT value FROM p2c_results;", binding_cases(source) + "SELECT value FROM p2c_results;")
    req = json.loads((here / "nucleo_ci/r_p2c_wait_age.json").read_text())
    rows = json.loads(query("BEGIN;\nSET LOCAL lf.p2c_requests=:'request';\n"+test+"\nROLLBACK;",request=json.dumps(req)))
    for k in ("age_below","age_at","age_above","no_reset","foreign","forged","missing","nonterminal_below","nonterminal_at","nonterminal_above",
              "legacy_parity","terminal_pass","rejected","earlier_deadline","no_effect","no_overlap","anchor_verified"):
        report.check(k,rows.get(k) is True,"P2C_WAIT_AGE_CASE_FAILED",{"action":"Inspect the server anchor and exact package conditions.","case":k})
    controls = rows.get("binding_controls", [])
    report.check("all_four_binding_proposals", len(controls)==4 and rows.get("candidate",{}).get("status")=="PROPOSALS_ONLY",
                 "D06_BINDING_CANDIDATE_INCOMPLETE", {"action":"Revalidate all four source pins and producer."})
    for control in controls:
        report.check("binding_"+control["code"], control["preserved"] is True and control["exact"]=="SELECTED"
                     and control["foreign"]=="UNDETERMINED"
                     and control["proposal"]["resultado"]=="EVALUADA_SIN_ESCRIBIR",
                     "D06_BINDING_CONTROL_FAIL", {"action":"Correct source binding without changing the rule.", "control":control})
    for case in ("stale_pin","missing_moment","foreign_run"):
        report.check("binding_"+case, rows.get(case,{}).get("status")=="UNDETERMINED" and rows.get(case,{}).get("proposals")==[],
                     "D06_BINDING_NOT_FAIL_CLOSED", {"action":"Revalidate exact source context and run.", "case":case})
    print("D06_BINDING_PG17_CASES "+json.dumps(controls,sort_keys=True),flush=True)
    report.check("rollback",query(snapshot)==rules_before and query("""SELECT count(*)=0 FROM private.lf_component_activations_v1
      WHERE component_type='FACT_PRODUCER' AND component_code='ci_wait_age_seconds'""").strip()=="t",
      "P2C_FIXTURE_RESIDUE",{"action":"Rollback all isolated rules and activation fixtures."})
    print("P2C_WAIT_AGE_REVISION "+json.dumps(rev,sort_keys=True),flush=True)
    print("P2C_WAIT_AGE_CASES "+json.dumps(rows,sort_keys=True),flush=True)
    print("P2C_LEGACY_REPLAY "+json.dumps({"cases":len(baseline),"equal":baseline==candidate}),flush=True)
    report.raise_if_failed()
    print("D06_BINDING_PG17_PASS 8/8 fixture_only=true no_publication=true",flush=True)
    print("P2C_WAIT_AGE_PG17_PASS 19/19 fixture_only=true",flush=True)
