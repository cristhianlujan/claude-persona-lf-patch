"""P5 Creator read pair with the native ACT-0045 checkpoint in the disposable clone."""
import json
import runpy
import subprocess


def verify(root, query, migration, cmd):
    here = root / "sandbox/lf_contract_gate_test/nucleo_ci"
    report = runpy.run_path(str(here.parent/"transversal_assets/validation_report/validation_report.py"))["ValidationReport"](name="p5c-creator-read")
    sql = (here / "p5_creator_read_pg17.sql").read_text()
    before, after = sql.split("-- APPLY CREATOR READ MIGRATION", 1)
    # Replay the pinned source, not a second implementation of the preflight.
    original_core = query("SELECT pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);")
    receiver = (here / "p5_receiver_pg17.sql").read_text()
    fixture, publish = receiver.split("CREATE FUNCTION pg_temp.publish_p4", 1)
    request = (here/"r_p2b/ci_rejected.json").read_text()
    # The generic receiver activates all validators. This clone must reproduce
    # the production inventory where live_evidence_valid has no activation.
    fixture = fixture.replace("WHERE subject_type='VALIDATOR';",
                              "WHERE subject_type='VALIDATOR' AND subject_code<>'live_evidence_valid';")
    query(fixture, request=request)
    query(before)
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
      VALUES('EXEC-DB-TRAIN-PR3-'||left(:'code',14)||'-R3','ACTUALIZACION_DB_LF','MIGRATION',:'code',
      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
      '{"producer":"lf-migration-merge-train","pr":"3","train_run_id":"3","head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","fixture_only":true}');""", code=migration.stem)
    revision = "SELECT public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');"
    previous = query(revision)
    denied = subprocess.run(cmd, input="SET lf_test.fail_qualification='yes';\n" + migration.read_text(),
                            text=True, capture_output=True, timeout=60)
    if not denied.returncode or "FIXTURE_BOOTSTRAP_REJECTED" not in denied.stderr:
        raise RuntimeError("P5C_READ_EXPECTED_FAILED_QUALIFICATION " + denied.stderr[:600])
    if query(revision) != previous:
        raise RuntimeError("P5C_READ_ROLLBACK_CHANGED_REVISION")
    guard = """SELECT jsonb_build_object('separated',private.fn_governance_role_separation_v7_valid(),
      'owner',pg_get_userbyid(p.proowner),'definition',pg_get_functiondef(p.oid),'acl',p.proacl,
      'registry_owner',(SELECT relowner FROM pg_class WHERE oid='private.lf_typed_evidence_schema_registry_v3'::regclass),
      'registry_acl',(SELECT relacl FROM pg_class WHERE oid='private.lf_typed_evidence_schema_registry_v3'::regclass))
      FROM pg_proc p WHERE p.oid='private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)'::regprocedure;"""
    before_guard = json.loads(query(guard))
    writer = json.loads(query("""SELECT jsonb_build_object('separated',private.fn_governance_role_separation_v7_valid(),
      'member',pg_has_role(current_user,'lf_governance_owner_v3','MEMBER'),
      'writer',has_table_privilege(current_user,'private.lf_typed_evidence_schema_registry_v3','INSERT'),
      'prior',(SELECT count(*) FROM private.lf_component_activations_v1 WHERE component_type='VALIDATOR' AND component_code='live_evidence_valid'));"""))
    if writer != {"separated":True,"member":True,"writer":True,"prior":0}:
        raise RuntimeError("P5C_READ_WRITER_FIXTURE " + json.dumps(writer))
    prior_activation = """INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
       VALUES('fixture-prior-g05','P4_FIXTURE','CAPABILITY','live_evidence_valid','IN_PROGRESS');
       INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
       SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-prior-g05'
       FROM public.lf_qualification_receipts WHERE subject_type='VALIDATOR' AND subject_code='live_evidence_valid';"""
    denied = subprocess.run(cmd, input=migration.read_text().replace("BEGIN;", "BEGIN;\n" + prior_activation, 1),
                            text=True, capture_output=True, timeout=60)
    if not denied.returncode or "P5C_G05_PRIOR_ACTIVATION_INVALID" not in denied.stderr:
        raise RuntimeError("P5C_READ_EXPECTED_PRIOR_ACTIVATION_BLOCK " + denied.stderr[:600])
    query(migration.read_text())
    if before_guard != json.loads(query(guard)) or not before_guard["separated"]:
        raise RuntimeError("P5C_READ_GOVERNANCE_DRIFT")
    legacy = query("""SELECT bool_and(private.lf_g05_evidence_valid_v4(schema_version,'{}') IS NOT DISTINCT FROM
      private.fn_lf_typed_evidence_payload_valid_v3(schema_version,'{}'))
      FROM private.lf_typed_evidence_schema_registry_v3 WHERE schema_version NOT LIKE 'LF_P5_CREATOR_%';""")
    if legacy.strip() not in ("t", ""):
        raise RuntimeError("P5C_READ_LEGACY_VALIDATOR_DRIFT")
    if query(revision) == previous:
        raise RuntimeError("P5C_READ_MISSING_SUCCESSOR")
    opener = query("""SELECT (c.allowed#>>'{lifecycle,events,0,producer_definition_sha256}'=
      encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')
      AND strpos(p.prosrc,c.contract_code)>0 AND strpos(p.prosrc,'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1')=0)
      FROM pg_proc p CROSS JOIN public.lf_operation_contracts c
      WHERE p.oid='public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure
      AND c.contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.3' AND c.status='ACTIVE_ENFORCEMENT';""")
    if opener.strip() != "t":
        raise RuntimeError("P5C_READ_CREATOR_BEGIN_UNBOUND")
    preserved = query("""SELECT count(*) FROM public.lf_operation_contracts
      WHERE operation_code='CREACION_PERFIL_LF' AND contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2'
      AND status='CANDIDATO_READ_ONLY' AND contract_sha='81f3e12a4367e6681dc060a1b836a5f1a29b09dc78f9b39278459885c3213ac2';""")
    if preserved.strip() != "1":
        raise RuntimeError("P5C_READ_PRIOR_CANDIDATE_CHANGED")
    if query("""SELECT count(*) FROM private.lf_typed_evidence_schema_registry_v3
       WHERE schema_version IN ('LF_P5_CREATOR_SOURCE_V1','LF_P5_CREATOR_MATRIX_V1')
       AND validator_version='v4.p5c.1' AND active;""").strip() != "2":
        raise RuntimeError("P5C_READ_MISSING_SCHEMA")
    # Restore the clone's common recorder and exercise the real leased producer.
    query(original_core)
    # The original P5b fixture binds the rule to P4/E1. Publish the
    # same G05 rule for the exact Creator/E2 moment in this clone.
    publish = "CREATE FUNCTION pg_temp.publish_p4" + publish
    publish = publish.replace("'operation_code','P4_FIXTURE'", "'operation_code','CREACION_PERFIL_LF'")
    publish = publish.replace("lf_operation_revision_sha256_v1('P4_FIXTURE')", "lf_operation_revision_sha256_v1('CREACION_PERFIL_LF')")
    publish = publish.replace("'lifecycle_stage','E1'", "'lifecycle_stage','E2'")
    publish = publish.replace("'fixture/p4'", "'supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE'")
    publish = publish.replace("repeat('c',64)", "'8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde'")
    publish = publish.replace("'P5B_SHAPE'", "'P5C_CREATOR_SHAPE'")
    publish = publish.replace("WHERE component_code=fact;", "WHERE component_code=fact AND implementation=private.lf_validator_descriptor_v1(fact);")
    marker = "-- Focused run in the receiver clone."
    activation, separator, scenario = after.partition(marker)
    if not separator:
        raise RuntimeError("P5C_READ_SCENARIO_MISSING")
    scenario = separator + scenario
    candidate = next((root / "supabase/migrations").glob("*_lf_harness_p5_creator_agent_v1.sql"), None)
    lane = "fixture:p5b"
    if candidate:
        lane = "P5C:CREATOR:READ"
        query("""UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR3-%';
          INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
          VALUES('EXEC-DB-TRAIN-PR4-'||left(:'code',14)||'-R4','ACTUALIZACION_DB_LF','MIGRATION',:'code',
          'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
          '{"producer":"lf-migration-merge-train","pr":"4","train_run_id":"4","fixture_only":true}');""", code=candidate.stem)
        query(candidate.read_text())
        scenario = scenario.replace("fixture:p5b", lane)
        # Only the isolated clone supplies a fixture qualification and activation.
        query("""INSERT INTO public.lf_qualification_receipts(qualification_id,subject_type,subject_code,qualification_authority,revision_sha256,classification_fingerprint,lifecycle_state_code,invalidated_at,qualified_at)
          SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,contract_sha256,'FIXTURE',NULL,now()
          FROM private.lf_component_revisions_v1 WHERE component_code='LF-P5C-CODEX-CREATOR-READ-V1';
          INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
          VALUES('fixture-p5c-agent','P4_FIXTURE','CAPABILITY','LF-P5C-CODEX-CREATOR-READ-V1','IN_PROGRESS');
          INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
          SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-p5c-agent'
          FROM public.lf_qualification_receipts WHERE subject_code='LF-P5C-CODEX-CREATOR-READ-V1';""")
    query(activation)
    query("SET lf.p4_request=:'request';\n" + publish + "\n" + scenario, request=request)
    eid = "ZZT-P5B-CREATOR-READ"
    assertions = ["pass_condition_met","step_contract_present","generic_payload_rejected","required_evidence_keys_present"]
    source = {"source_read":{"operation_code":"CREACION_PERFIL_LF","source_repo":"fixture/repo",
                             "status":"PRODUCCION_CONTROLADA_READ_ONLY","source_paths":["gobernanza/repositorios/matriz_repos_lf.yaml"]},
              "step_result":"STEP_CLEAN_PASS","blocking_codes":[],"assertions_checked":assertions}
    matrix = {"matriz_repos_lf_yaml_read":{"operation_code":"CREACION_PERFIL_LF","status":"ACTIVE","repo":"fixture/repo",
                                          "branch":"main","base_folder":"profiles","destination_code":"fixture",
                                          "github_blob_sha":"b"*40,"github_matrix_ref":"github://fixture/repo@"+"a"*40+"/gobernanza/repositorios/matriz_repos_lf.yaml"},
              "step_result":"STEP_CLEAN_PASS","blocking_codes":[],"assertions_checked":assertions}
    def check(name, ok, value):
        report.check(name, bool(ok), "P5C_READ_"+name.upper(), {"action":"Reconcile the specific step and replay the clone.", "detail":value})
        if not ok:
            print("P5C_READ_FAILURE "+json.dumps({"case":name,"value":value}),flush=True)
        report.raise_if_failed()
    def state():
        return json.loads(query("""SELECT coalesce(jsonb_agg(jsonb_build_object('id',dispatch_id,'step',cursor_step,'status',status)
                    ORDER BY dispatch_id),'[]'::jsonb) FROM private.lf_harness_dispatch_v1 WHERE execution_id=:'eid';""",eid=eid))
    def submit(claim, material, run):
        digest = query("SELECT private.lf_canonical_sha256_v1(:'body'::jsonb);",body=json.dumps(material)).strip()
        result = {"schema_version":"LF_HARNESS_AGENT_RESULT_V1","binding":claim["packet"]["binding"],
                  "packet_sha256":claim["packet_sha256"],"material":material,"material_sha256":digest}
        return json.loads(query("SELECT public.lf_harness_agent_result_v1(:'eid',:'lane','fixture:owner',private.p5b_caller(:'run'),:'body'::jsonb);",
                                eid=eid,lane=lane,run=run,body=json.dumps(result)))
    if candidate:
        for other_lane, owner in [("P5C:OTHER","fixture:owner"),(lane,"fixture:other")]:
            rejected = json.loads(query("SELECT public.lf_harness_agent_claim_v1(:'eid',:'lane',:'owner',private.p5b_caller('9400'));",
                                       eid=eid, lane=other_lane, owner=owner))
            check("reject_foreign",rejected.get("outcome")=="FAIL",rejected)
    receipts = []
    for i, (step,schema,material,wrong) in enumerate([
            ("operational_source","LF_P5_CREATOR_SOURCE_V1",source,matrix),
            ("repo_matrix_read","LF_P5_CREATOR_MATRIX_V1",matrix,source)]):
        # The host polls the production enqueue function. No test INSERT for
        # either dispatch. A repeated poll must leave only one eligible offer.
        for _ in range(2):
            query("SELECT public.lf_harness_dispatch_enqueue_v1(500);")
        queue = state()
        check("offer_"+step,len(queue)==i+1 and queue[-1]["step"]==step and queue[-1]["status"]=="QUEUED",queue)
        claim = json.loads(query("SELECT public.lf_harness_agent_claim_v1(:'eid',:'lane','fixture:owner',private.p5b_caller(:'run'));",
                                 eid=eid,lane=lane,run=str(9401+i*2)))
        if claim.get("outcome")!="CLAIMED":
            # The real plan fails closed. A temporary copy exposes only
            # the exception from the identical body for this failed test.
            plan_sql = query("SELECT pg_get_functiondef('private.lf_d06_validation_plan_v1(text,text,text)'::regprocedure);")
            diagnostic_plan = plan_sql.replace("private.lf_d06_validation_plan_v1(", "pg_temp.p5c_plan_debug(", 1)
            diagnostic_plan = diagnostic_plan.replace("EXCEPTION WHEN OTHERS THEN", "EXCEPTION WHEN OTHERS THEN RAISE WARNING 'P5C_PLAN_ERROR % %', SQLSTATE, SQLERRM;")
            diagnostic_plan = diagnostic_plan.replace("THEN RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED';", """THEN RAISE WARNING 'P5C_PLAN_REFS %',jsonb_build_object('verified',verified,'pin',pin0->>'state','reason',pin0->>'reason','scope',st.stage,'node',node0,'step_count',step_count,'package',pkg->>'status','schema',schema0,'rules',sets->'DUE'); RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED';""")
            diagnostic = query(diagnostic_plan + ";\n" + """SELECT jsonb_build_object('context',public.lf_execution_stage_context_v1(:'eid',:'step','PRODUCE'),
              'plan',pg_temp.p5c_plan_debug(:'eid',:'step','PRODUCE'),'pin',private.lf_harness_normative_reference_readback_v1(:'eid','E2')->>'state',
              'schema',private.lf_p5_creator_read_schema_v1(:'eid',:'step','operational-event/v2'),
              'projection',private.lf_p5_projection_v1(:'eid',:'step','{}'),
              'continuity',public.lf_execution_continuation_decide_v1(:'eid'));""",eid=eid,step=step)
            print("P5C_READ_DIAGNOSTIC "+diagnostic.strip(),flush=True)
        check("claim_"+step,claim.get("outcome")=="CLAIMED" and claim["packet"]["binding"]["dispatch_id"]==queue[-1]["id"]
              and claim["packet"]["contract"]["evidence_schema_version"]==schema,claim)
        incomplete = submit(claim,dict(material, assertions_checked=[]),str(9402+i*2))
        check("missing_assertions_"+step,incomplete.get("outcome")=="FAIL" and incomplete.get("validation_report",{}).get("domains",{}).get("g05")=="FAIL",incomplete)
        if i==1:
            missing_blob = dict(matrix["matriz_repos_lf_yaml_read"])
            del missing_blob["github_blob_sha"]
            blocked = submit(claim,dict(matrix, matriz_repos_lf_yaml_read=missing_blob),str(9402+i*2))
            check("missing_blob",blocked.get("outcome")=="FAIL" and blocked.get("validation_report",{}).get("domains",{}).get("g05")=="FAIL",blocked)
        if candidate:
            component = claim["packet"]["component"]
            check("exact_component",component["component_code"]=="LF-P5C-CODEX-CREATOR-READ-V1" and component["revision_sha256"]=="16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c" and component["contract_sha256"]=="0c152c828f9348b69454e429a17392adcc18a1770a84864f5ab5fb7ec0600cd5",component)
        rejected = submit(claim,wrong,str(9402+i*2))
        check("crossed_"+step,rejected.get("outcome")=="FAIL" and rejected.get("validation_report",{}).get("domains",{}).get("g05")=="FAIL",rejected)
        receipt = submit(claim,material,str(9402+i*2))
        check("consumed_"+step,receipt.get("outcome")=="CONSUMED" and receipt.get("step_id")==step
              and receipt.get("receipt_sha256") and receipt.get("effect_authority") is False,receipt)
        if i==0:
            check("cursor",receipt.get("next_cursor")=="creator_asset",receipt)
            # A new process may only reconcile the original consumption.
            replay = submit(claim,material,"9450")
            check("restart",replay.get("replay") is True and replay.get("receipt_sha256")==receipt["receipt_sha256"],replay)
            check("before_poll",len(state())==1 and state()[0]["status"]=="DONE",state())
            # Creator uses its native leased recorder for ACT-0045. It has no P5 schema.
            lease = json.loads(query("SELECT public.fn_lf_operation_acquire_lease_v1(:'eid','fixture:creator',60,:'eid');",eid=eid))
            check("asset_lease",lease.get("result")=="LEASE_ACQUIRED",lease)
            asset = {"act0045_checked":{"codigo_activo":"ACT-0045","estado_operativo":"APROBADO",
                     "runtime_estado":"APROBADO_PRODUCCION_CONTROLADA_READ_ONLY"},
                     "blocking_codes":[],"assertions_checked":assertions}
            # Edge supplies this placeholder only after the native request passes its input guard.
            asset["step_result"] = "PENDING_SERVER_JUDGE"
            row = json.loads(query("""SELECT public.lf_creator_record_step_leased_v1(:'eid','creator_asset',
                  'supabase://public/v_lf_fuente_operativa/ACT-0045',:'body'::jsonb,:'eid','fixture:creator',:'fence'::bigint);""",
                  eid=eid,body=json.dumps(asset),fence=str(lease["lease_fence"])))
            check("asset",row.get("outcome")=="STEP_RECORDED" and row.get("status")=="STEP_CLEAN_PASS",row)
            query("SELECT public.fn_lf_operation_release_lease_v1(:'eid','fixture:creator',:'fence'::bigint,:'eid');",
                  eid=eid,fence=str(lease["lease_fence"]))
            cursor = query("SELECT private.lf_execution_cursor_v1(:'eid')->>'next_step';",eid=eid).strip()
            check("asset_cursor",cursor=="repo_matrix_read",cursor)
        else:
            check("pilot_limit",receipt.get("next_cursor")=="contract_read",receipt)
            check("before_poll",len(state())==1 and state()[0]["status"]=="DONE",state())
        receipts.append(receipt)
    rows = state()
    check("terminal",len(rows)==2 and all(x["status"]=="DONE" for x in rows)
          and receipts[1]["lease_fence"]>receipts[0]["lease_fence"],rows)
    readback = json.loads(query("""SELECT jsonb_build_object('clean',count(*) FILTER(WHERE s.status='STEP_CLEAN_PASS' AND s.evidence_payload->>'recorded_by_rpc'='lf_record_creacion_perfil_step_v1'),
     'released',bool_and(e.lease_owner IS NULL),'records',count(*)) FROM public.lf_operation_execution_steps s
     JOIN public.lf_operation_execution e USING(execution_id) WHERE e.execution_id=:'eid';""",eid=eid))
    check("readback",readback=={"clean":3,"records":3,"released":True},readback)
    if candidate:
        print("P5C_AGENT_READ_CHAIN 16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c 2/2 foreign_lane_owner_rejected fixture_only=true",flush=True)
    print("P5C_CREATOR_READ_CHAIN "+json.dumps({"execution":eid,"dispatches":rows,"receipts":receipts,"readback":readback}),flush=True)
