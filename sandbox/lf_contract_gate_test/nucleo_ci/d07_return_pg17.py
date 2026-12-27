"""Disposable PG17 integration of the published P3b recorder and native D07 test.

Use a clone of the already replayed Núcleo, never a linked database. The
native projection has its own catalog snapshot. Isolate it from the real
plataforma rules. Replace the narrow Train substrate with the full native
schema and preserve the transition FK against the actual admitted execution.
No synthetic parent, public grant or long-lived state.
"""
import json
import subprocess
import uuid


def qualify(container, root, psql, live_validation=None, wait_age=None, agent_migration=None, recorder_shadow=None, *, additional_learning=(), exact_claim=None, recorded_step=None, occurrence=None, terminal_claim=None, receiver_migration=None, creator_admission=None, creator_read=None, required_skill=None, child_operation=None):
    database="d07_"+uuid.uuid4().hex
    psql(container,"CREATE DATABASE "+database+" TEMPLATE postgres;",database="template1")
    cmd=["docker","exec","-i",container,"psql","-XAtq","-U","postgres","-d",database,"-v","ON_ERROR_STOP=1"]
    run_local_bridge(root,cmd,live_validation,wait_age,agent_migration,recorder_shadow,additional_learning=additional_learning,exact_claim=exact_claim,recorded_step=recorded_step,occurrence=occurrence,terminal_claim=terminal_claim,receiver_migration=receiver_migration,creator_admission=creator_admission,creator_read=creator_read,required_skill=required_skill,child_operation=child_operation)


def run_local_bridge(root,cmd,live_validation=None,wait_age=None,agent_migration=None, recorder_shadow=None, *, additional_learning=(), exact_claim=None, recorded_step=None, occurrence=None, terminal_claim=None, receiver_migration=None, creator_admission=None, creator_read=None, required_skill=None, child_operation=None):
    native=root/"sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17"
    def query(q,**kwargs):
        args=cmd.copy()
        for key,value in kwargs.items():
            args.extend(["-v",key+"="+str(value)])
        return subprocess.run(args,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
    query(ddl(native))
    query("ALTER TABLE private.lf_execution_transition_receipts_v1 DROP CONSTRAINT lf_execution_transition_receipts_v1_execution_id_fkey, ADD CONSTRAINT lf_execution_transition_receipts_v1_execution_id_fkey FOREIGN KEY (execution_id) REFERENCES public.lf_operation_execution(execution_id);")
    replay_inputs=run_bridge(native,root,cmd,query)
    qualify_learning(root,cmd,query)
    for migration in additional_learning:
        if migration.name.endswith("_lf_d07_required_skill_ekb_v1.sql"):
            # Reuse the hydrated writer and Train fixture, but isolate the committed
            # two-session campaign from the other D07 regression cases.
            db_index=cmd.index("-d")+1
            race_cmd=cmd.copy()
            race_cmd[db_index]="r09_ekb_"+uuid.uuid4().hex
            admin=cmd.copy()
            admin[db_index]="template1"
            subprocess.run(admin,input="CREATE DATABASE "+race_cmd[db_index]+" TEMPLATE "+cmd[db_index]+";",text=True,check=True,timeout=60)
            try:
                def race_query(q,**kwargs):
                    args=race_cmd.copy()
                    for k,v in kwargs.items():
                        args.extend(["-v",k+"="+str(v)])
                    return subprocess.run(args,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
                qualify_additional_learning(race_cmd,race_query,migration,concurrent=True)
            finally:
                subprocess.run(admin,input="DROP DATABASE "+race_cmd[db_index]+";",text=True,check=True,timeout=60)
            print("R09_EKB_CONCURRENT_ROLLBACK_BOUNDARY_PASS disposable_clone_dropped=true",flush=True)
        elif not migration.name.endswith("_lf_profile_same_context_judge_v1.sql"):
            qualify_additional_learning(cmd,query,migration)
    if live_validation is not None:
        import runpy
        module = runpy.run_path(str(native.parents[1] / "nucleo_ci/d06_live_pg17.py"))
        p4_before=module["qualify"](root, query, live_validation, replay_inputs)
        if recorder_shadow is not None:
            runpy.run_path(str(native.parents[1] / "nucleo_ci/d06_recorder_shadow_pg17.py"))["qualify"](root,query,recorder_shadow,occurrence)
        # Restore the original provider context used to publish the CI rules.
        # Keep the P4 transition installed for all D07 owner regressions.
        p3b = (native.parents[1] / "nucleo_ci/d06_p3b_transition_pg17.sql").read_text()
        if agent_migration is not None:
            # Real before/after replay on two disposable clones of the same P4 baseline.
            db_index=cmd.index("-d")+1
            baseline_cmd=cmd.copy()
            baseline_cmd[db_index]="p5_before_"+uuid.uuid4().hex
            admin=cmd.copy()
            admin[db_index]="template1"
            subprocess.run(admin,input="CREATE DATABASE "+baseline_cmd[db_index]+" TEMPLATE "+cmd[db_index]+";",text=True,check=True,timeout=60)
            def baseline_query(q,**kwargs):
                argv=baseline_cmd.copy()
                for k,v in kwargs.items():
                    argv.extend(["-v",k+"="+str(v)])
                return subprocess.run(argv,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
            baseline_query(p3b[:p3b.index("CREATE TEMP TABLE")])
            before=qualify_owner_dispatch(root,baseline_query)
            p5=runpy.run_path(str(native.parents[1] / "nucleo_ci/p5_agent_pg17.py"))
            p5["qualify"](root,query,agent_migration,p4_before)
            if receiver_migration is not None:
                c2a,=receiver_migration.parent.glob("*_lf_harness_dispatch_terminal_reconciliation_v1.sql")
                source=c2a.read_text()
                query(source[source.index("CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_v1"):source.index("INSERT INTO plataforma.nucleo_errores")])
                # Same P5a state plus exact P5b migration. Fixture-only
                # recorder adapter and race run in a separate clone.
                schedule,=receiver_migration.parent.glob("*_lf_harness_lifecycle_dispatch_schedule_v1.sql")
                material=schedule.read_text()
                if query("SELECT to_regclass('private.lf_harness_dispatch_config_v1') IS NULL;").strip()=="t":
                    query(material[material.index("CREATE TABLE private.lf_harness_dispatch_config_v1"):material.index("CREATE FUNCTION private.lf_harness_dispatch_tick_v1")])
                query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
                  VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
                  'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
                  '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",code=receiver_migration.stem)
                r2=(native.parents[1] / "nucleo_ci/p5_predecessor_pg17.sql").read_text()
                predecessor_fixture, legacy_sql=r2.split("-- LEGACY REPLAY",1)
                query(predecessor_fixture)
                qualify_r2_drift(query,receiver_migration.read_text())
                r2_before=qualify_r2_legacy(query,legacy_sql)
                query(receiver_migration.read_text())
                r2_after=qualify_r2_legacy(query,legacy_sql)
                if r2_before!=r2_after:
                    raise RuntimeError("P5B_CORE_LEGACY_DRIFT "+json.dumps({"before":r2_before,"after":r2_after}))
                print("P5B_CORE_LEGACY_PARITY "+json.dumps({"before":r2_before,"after":r2_after}),flush=True)
                receiver_cmd=cmd.copy()
                receiver_cmd[db_index]="p5b_"+uuid.uuid4().hex
                subprocess.run(admin,input="CREATE DATABASE "+receiver_cmd[db_index]+" TEMPLATE "+cmd[db_index]+";",text=True,check=True,timeout=60)
                def receiver_query(q,**kwargs):
                    argv=receiver_cmd.copy()
                    for k,v in kwargs.items():
                        argv.extend(["-v",k+"="+str(v)])
                    return subprocess.run(argv,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
                if creator_admission is not None:
                    # The standalone receiver clone does not replay component readback.
                    # Install the exact qualification dependency, without replacing the readback RPC.
                    helper, = receiver_migration.parent.glob("*_lf_harness_lifecycle_generic_readback_v1.sql")
                    source = helper.read_text()
                    start = source.index("CREATE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(")
                    end = source.index("END $fn$;", start) + len("END $fn$;")
                    if receiver_query("SELECT to_regprocedure('private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb)') IS NULL;").strip() == "t":
                        receiver_query(source[start:end])
                    receiver_query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
                      VALUES('EXEC-DB-TRAIN-PR2-'||left(:'code',14)||'-R2','ACTUALIZACION_DB_LF','MIGRATION',:'code',
                      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
                      '{"producer":"lf-migration-merge-train","pr":"2","train_run_id":"2","fixture_only":true}');""",code=creator_admission.stem)
                    receiver_query(creator_admission.read_text())
                # Different rule moments need independent catalogs. Neither
                # execution can inherit the other's fixture-only global rule.
                if creator_read is not None:
                    read_cmd = receiver_cmd.copy()
                    read_cmd[db_index] = "p5c_" + uuid.uuid4().hex
                    subprocess.run(admin, input="CREATE DATABASE "+read_cmd[db_index]+" TEMPLATE "+receiver_cmd[db_index]+";",text=True,check=True,timeout=60)
                    def read_query(q,**kwargs):
                        argv = read_cmd.copy()
                        for key,value in kwargs.items():
                            argv.extend(["-v",key+"="+str(value)])
                        return subprocess.run(argv,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
                receiver=runpy.run_path(str(native.parents[1] / "nucleo_ci/p5_receiver_pg17.py"))
                receiver["qualify"](root,receiver_query,creator_admission=creator_admission is not None)
                if creator_read is not None:
                    read_pair = runpy.run_path(str(native.parents[1] / "nucleo_ci/p5_creator_read_pg17.py"))
                    read_pair["verify"](root, read_query, creator_read, read_cmd)

        query(p3b[:p3b.index("CREATE TEMP TABLE")])
    if recorder_shadow is not None and live_validation is None:
        raise RuntimeError("D06_A1_P4_PREDECESSOR_REQUIRED")
    if wait_age is not None:
        if live_validation is None:
            raise RuntimeError('P2C_P4_PREDECESSOR_REQUIRED')
        runpy.run_path(str(native.parents[1] / 'nucleo_ci/d06_ci_wait_age_pg17.py'))['qualify'](root, query, wait_age, replay_inputs)
    terminal_before=None
    if terminal_claim is not None:
        import runpy
        terminal_before=runpy.run_path(str(native.parents[1] / "nucleo_ci/c2a_claim_pg17.py"))["qualify"](
            root,cmd,query,terminal_claim,lambda r,q: qualify_owner_dispatch(r,q,exact_claim))
    if recorded_step is not None:
        # R50439933305: the A2 campaign mutates Núcleo budget and deadline.
        # Compare on sibling clones (existing P5a oracle), never restore a
        # textual multi-row configuration snapshot over the authoritative row.
        db_index=cmd.index("-d")+1
        baseline_cmd=cmd.copy()
        baseline_cmd[db_index]="a3_before_"+uuid.uuid4().hex
        admin=cmd.copy()
        admin[db_index]="template1"
        subprocess.run(admin,input="CREATE DATABASE "+baseline_cmd[db_index]+" TEMPLATE "+cmd[db_index]+";",text=True,check=True,timeout=60)
        def baseline_query(q,**kwargs):
            argv=baseline_cmd.copy()
            for k,v in kwargs.items():
                argv.extend(["-v",k+"="+str(v)])
            return subprocess.run(argv,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
        after=qualify_owner_dispatch(root,baseline_query,exact_claim)
        query(exact_claim.read_text())
        import runpy
        runpy.run_path(str(root/"sandbox/lf_contract_gate_test/nucleo_ci/d07_recorded_step_pg17.py"))["qualify"](root,query,recorded_step)
        after_a3=qualify_owner_dispatch(root,query,True)
        if after != after_a3:
            raise RuntimeError("D07_A3_CI_PARITY_DRIFT "+json.dumps({"before":after,"after":after_a3}))
        print("D07_A3_CI_PARITY_PASS exact_owner_before_equals_after=true",flush=True)
        if required_skill is not None:
            runpy.run_path(str(root/"sandbox/lf_contract_gate_test/nucleo_ci/d06_required_skill_pg17.py"))["qualify"](root,query,required_skill)
        if child_operation is not None:
            runpy.run_path(str(root/"sandbox/lf_contract_gate_test/nucleo_ci/d06_child_operation_pg17.py"))["qualify"](root,query,child_operation)
    else:
        after=qualify_owner_dispatch(root,query,exact_claim)
    if terminal_before is not None:
        if terminal_before!=after:
            raise RuntimeError("C2A_D07_GENERAL_CLAIM_DRIFT "+json.dumps({"before":terminal_before,"after":after}))
        print("C2A_D07_GENERAL_CLAIM_PARITY "+json.dumps({"before":terminal_before,"after":after}),flush=True)
    if agent_migration is not None:
        if before != after:
            raise RuntimeError("P5A_DISPATCH_CLAIM_DRIFT "+json.dumps({"before":before,"after":after}))
        print("P5A_DISPATCH_CLAIM_PARITY "+json.dumps({"before":before,"after":after}),flush=True)

    # Run after the native fixture has installed its own relation types.
    for migration in additional_learning:
        if migration.name.endswith("_lf_profile_same_context_judge_v1.sql"):
            qualify_profile_judge(root,cmd,query,migration)


def qualify_r2_legacy(query, sql):
    result=json.loads(query(sql))
    expected={
        "initial_lane":"NATIVE_OWNER_UNDECLARED","declared_lane":"GPT_NATIVE",
        "owner":{"outcome":"DECLARED","idempotent":False,"lane":"GPT_NATIVE"},
        "owner_replay":{"outcome":"DECLARED","idempotent":True,"lane":"GPT_NATIVE"},
        "owner_other":{"outcome":"BLOCKED","code":"OWNER_ALREADY_DECLARED","lane":"GPT_NATIVE"},
        "owner_pin":{"owner":"fixture-owner"},"owner_is_legacy":True,
        "typed_readback":True,"legacy_pin_count":8,
        "noncreator_guard":"legacy-update","creator_bad_fence":"55P03",
        "creator_bad_fence_code":"LF_HARNESS_LEASE_HELD","creator_bad_update":"55P03","creator_good_fence":"creator-update"
    }
    for key in ("artifact","legacy_prefix","candidate","receipt_ok","typed_ok"):
        assert result[key]["outcome"]=="PINNED" and result[key]["idempotent"] is False,(key,result)
    for key in ("artifact_replay","typed_replay"):
        assert result[key]["outcome"]=="PINNED" and result[key]["idempotent"] is True,(key,result)
    assert result["receipt_wrong"]["code"]=="RECEIPT_CANDIDATE_MISMATCH",result
    assert result["typed_bad_lease"]["code"]=="TYPED_ARTIFACT_LEASE_REQUIRED",result
    errors={key:{"expected":value,"observed":result.get(key)} for key,value in expected.items() if result.get(key)!=value}
    if errors:
        raise RuntimeError("P5B_CORE_LEGACY_ORACLE "+json.dumps(errors))
    return result


def qualify_r2_drift(query, migration):
    # Use the exact preflight block, not a separate implementation. A comment
    # leaves behavior unchanged while changing prosrc for every predecessor.
    guard=migration[migration.index("DO $preflight$"):migration.index("END $preflight$;")+len("END $preflight$;")]
    query(guard)  # positive against the actual replay and production snapshot
    signatures=[
        "private.fn_lf_harness_lease_guard_v1()","private.lf_execution_lane_v1(text)",
        "public.lf_execution_owner_declare_v1(text,text,text)",
        "public.lf_execution_pin_produce_v1(text,text,text,text,text,jsonb)",
        "public.lf_harness_dispatch_claim_v1(text,text)"
    ]
    sql="""BEGIN;
CREATE TEMP TABLE p5b_drift_report(material jsonb);
DO $mutate$ DECLARE sig text; BEGIN
 FOREACH sig IN ARRAY ARRAY["""+",".join("'"+sig+"'" for sig in signatures)+"""] LOOP
  EXECUTE replace(pg_get_functiondef(to_regprocedure(sig)),'AS $function$','AS $function$'||chr(10)||'-- R2 drift probe');
 END LOOP;
END $mutate$;
DO $probe$ DECLARE msg text; detail0 text; hint0 text; BEGIN
 BEGIN
  EXECUTE $guard$"""+guard+"""$guard$;
  RAISE EXCEPTION 'DRIFT_UNDETECTED';
 EXCEPTION WHEN raise_exception THEN
  GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT,detail0=PG_EXCEPTION_DETAIL,hint0=PG_EXCEPTION_HINT;
  INSERT INTO p5b_drift_report VALUES(jsonb_build_object('code',msg,'detail',detail0,'action',hint0));
 END;
END $probe$;
SELECT material FROM p5b_drift_report;
ROLLBACK;"""
    observed=json.loads(query(sql))
    assert observed["code"]=="P5B_PREDECESSOR_DRIFT" and observed["action"],observed
    failures=json.loads(observed["detail"])
    assert sorted(x["signature"] for x in failures)==sorted(signatures) and all(
        x["observed_sha256"]!=x["expected_sha256"] for x in failures),observed
    query(guard)  # mutations rolled back; exact source is still present
    print("P5B_PREDECESSOR_DRIFT_PG17 "+json.dumps({"code":observed["code"],"action":observed["action"],"failures":failures}),flush=True)


def ddl(native):
    schema=(native/'schema.sql').read_text()
    before="""CREATE SCHEMA displaced; CREATE SCHEMA native_catalog; CREATE SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
ALTER FUNCTION public.lf_operation_revision_sha256_v1(text) SET SCHEMA displaced;
ALTER TABLE private.lf_lifecycle_stages_v1 SET SCHEMA displaced;
ALTER TABLE public.lf_operation_execution SET SCHEMA displaced;
ALTER TABLE public.lf_operation_execution_steps SET SCHEMA displaced;
ALTER TABLE public.lf_operation_steps SET SCHEMA displaced;
ALTER TABLE public.lf_operation_step_contracts SET SCHEMA displaced;
ALTER TABLE public.lf_operation_step_judge_bindings SET SCHEMA displaced;
"""
    parts=[schema[schema.index('SET search_path='):]]+[(native/(p+'.sql')).read_text() for p in ('lifecycle','recorder','catalog','operational')]
    # Docker receives stdin only. Resolve the native catalog's local includes
    # against this checkout, with the same order and no container filesystem dependency.
    def include(line):
        if not line.startswith("\\i "):
            return line
        target=(native.parents[3]/line[3:].strip()).resolve()
        if target.parent!=native.parent.resolve() or target.suffix!=".sql":
            raise ValueError("D07_INVALID_NATIVE_FIXTURE_INCLUDE")
        return target.read_text()
    parts[3]="\n".join(include(line) for line in parts[3].splitlines())
    return before+'\n'.join(parts).replace('"plataforma".','"native_catalog".').replace('plataforma.','native_catalog.')


def run_bridge(native,root,cmd,query):
    import runpy,sys
    from types import SimpleNamespace
    mig=root/'supabase/migrations'
    here=native.parents[1]/'nucleo_ci'
    stage=(native/'d03_stage_context_readback_fixture.sql').read_text()
    p3b=(here/'d06_p3b_transition_pg17.sql').read_text()
    direct,=mig.glob('*_lf_normative_direct_consumption_v1.sql')
    query('SET check_function_bodies=off;\n'+'\n'.join(line for line in stage.splitlines()
        if line.startswith(('CREATE TABLE private.lf_component_revisions_v1','CREATE TABLE private.lf_event_type_contracts_v2')))+
        stage[stage.index('CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_ref_v1'):stage.index('CREATE OR REPLACE FUNCTION plataforma.nucleo_contexto_consumo_v1')]+
        direct.read_text()+p3b[:p3b.index('CREATE TEMP TABLE')])
    assets=native.parents[1]/'transversal_assets'
    # run_path of a file does not add its sibling-module directory.
    # Preserve the same native test when invoked from Núcleo CI.
    sys.path[:0]=[str(native),str(assets/'sandbox_construction'),str(assets/'capability_selector')]
    try:
        make=runpy.run_path(str(assets/'sandbox_construction/native_evaluation_consumer.py'))['_continuation']
        test=runpy.run_path(str(native/'test_terminal_readback.py'))['ExitGate']()
    finally:
        del sys.path[:3]
    head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
    def sql(q,eid="",cursor="",**params):
        return json.loads(query(q,eid=eid,cursor=cursor,head=head,event_sha=head,**params))
    carrier=SimpleNamespace(sql=sql,head=head,repo='fixture/repo',event_sha=head,run='9001')
    replay_inputs={}
    def transition(request,subject,observation):
        eid=request["execution_id"]
        if "event_id" not in request:
            requests=[json.loads((here/'r_p2b'/('ci_'+kind+'.json')).read_text()) for kind in ('pending','stalled','rejected')]
            context=p3b[p3b.index("context0 jsonb:="):p3b.index(" subject0 jsonb:=")]
            query("SET lf.eid=:'eid'; SET lf.requests=:'requests';"+p3b[p3b.index("CREATE FUNCTION pg_temp.p3b_fixture_publish"):p3b.index("DO $baseline$")]+
                "DO $setup$ DECLARE "+context+
                """req jsonb; BEGIN
                context0:=context0||jsonb_build_object('operation_code',(SELECT operation_code FROM public.lf_operation_execution WHERE execution_id=current_setting('lf.eid')));
                FOR req IN SELECT value FROM jsonb_array_elements(current_setting('lf.requests')::jsonb) LOOP
                  PERFORM pg_temp.p3b_fixture_publish(req->'payload',context0,0);
                END LOOP; END $setup$;""",eid=eid,requests=json.dumps(requests))
        inputs,result=sql("""WITH stamp AS (SELECT to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"') t)
          , inputs AS MATERIALIZED (SELECT
            jsonb_strip_nulls(jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/9001',
                'request_sha256',private.lf_sha256_jsonb_v1(:'request'::jsonb),'event_id',(:'request'::jsonb)->>'event_id')) AS binding,
            jsonb_build_object('d06_ci_server',jsonb_build_object('state','VERIFIED','verified',true,'source','SERVER_GITHUB_PUBLIC',
             'run_id','9001','observation',(:'obs'::jsonb)||jsonb_build_object('created_at',t,'observed_at',t),
             'expected_subject',:'subject'::jsonb,'report_source','GITHUB_ACTIONS_JOBS_AND_STEPS')) AS facts FROM stamp)
          SELECT jsonb_build_array(to_jsonb(i),public.lf_execution_transition_decide_v1(
            :'eid',:'cursor','ENTER',i.binding,i.facts)) FROM inputs i;""",
             eid,request['step_id'],request=json.dumps(request),obs=json.dumps(observation),subject=json.dumps(subject))
        persisted=sql("""SELECT jsonb_build_object('decision',decision,'sha',receipt_sha256)
          FROM private.lf_execution_transition_receipts_v1
          WHERE execution_id=:'eid' AND step_id=:'cursor'
          AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material)
          ORDER BY seq DESC LIMIT 1;""",eid,request["step_id"])
        test.assertEqual(persisted,{"decision":result["decision"],"sha":result["receipt_sha256"]})
        replay_inputs[result['receipt_sha256']]=inputs
        return result
    def template(payload):
        return make("CONTINUE_CANONICAL_NEXT_CONTRACT","instruction","acceptance",policy=payload,authorized_events=())
    # Isolated PG17 projection of the second documented occurrence (#6128).
    query("""INSERT INTO public.lf_error_knowledge(codigo,patron,estado,source_ref,evidencia,prevencion,validacion,root_cause_family)
       VALUES('NATIVE-REVIEWED-TRANSPORT-SUCCESSOR-PIN-MISMATCH-001',
       'PASE_RECOVERY_TRACKING_SUBPROCESS_PRE_ADMISSION_SOURCE_PIN_MISMATCH','activo',
       'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50436965442',
       'Fuente 7ff5b29c y líneas verificadas 2174/2219 tras aplicar el parche sin fuzz.',
       'Al integrar una sucesión verificada, añadir exclusivamente su hash de fuente y números de línea obtenidos de la fuente materializada; conservar la versión anterior, pins workflow/parche y rechazar mutaciones de fuente/frame.',
       'Conservar los pares históricos y rechazar cruces.','R5_EROSION_PROCESO');""")
    test.verify_external_recovery_pg17(carrier,cmd,template,root,ci_transition=transition)
    return replay_inputs


def qualify_learning(root,cmd,query):
    """Replay exact Train data twice and read back using the D07 consumer."""
    import runpy
    mig=root/'supabase/migrations'
    migration,=mig.glob('*_lf_d07_ci_learning_v1.sql')
    source,=mig.glob('*_lf_pipeline_ekb_writer_event_origin_governance_v1.sql')
    writer=source.read_text()
    start=writer.index('create or replace function public.lf_write_pipeline_ekb_v1(')
    end=writer.index('revoke all on function public.lf_write_pipeline_ekb_v1',start)
    # Existing disposable substrate and Train authority check from run_pg17.
    query("""
        CREATE SCHEMA IF NOT EXISTS transversal;
        CREATE TABLE transversal.error_knowledge (LIKE public.lf_error_knowledge INCLUDING DEFAULTS);
        ALTER TABLE transversal.error_knowledge ALTER COLUMN id SET DEFAULT gen_random_uuid();
        ALTER TABLE transversal.error_knowledge ADD UNIQUE(codigo);
        ALTER TABLE public.lf_error_knowledge SET SCHEMA displaced;
        CREATE VIEW public.lf_error_knowledge AS SELECT * FROM transversal.error_knowledge;
        ALTER TABLE private.lf_event_type_contracts_v2 ADD COLUMN contract_mode text,
          ADD COLUMN allowed_evidence_schemas text[];
        INSERT INTO private.lf_event_type_contracts_v2(event_type,active,contract_mode,allowed_evidence_schemas)
          VALUES('REMEDIACION_GOBERNANZA',true,'OPERATIONAL',ARRAY['operational-event/v2']);
        INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
          SELECT op,'v1','ACTIVE','cristhianlujan/claude-persona-lf-patch',jsonb_build_array('supabase/migrations/'||:'code'||'.sql'),'OTHER','OP_ACTIVE'
          FROM unnest(ARRAY['ACTUALIZACION_DB_LF','ESCRITURA_BASE_CONOCIMIENTO_LF']) op;
        INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
          VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
            'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
            '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');
        """+writer[start:end],code=migration.stem)
    # Existing schema clone already has the production queue and pin shapes.
    deadline,=mig.glob('*_lf_harness_deadline_cause_control_v1.sql')
    policy=deadline.read_text()
    query(policy[policy.index('CREATE TABLE private.lf_harness_deadline_policy_v1'):policy.index('CREATE TABLE private.lf_harness_execution_escalation_v1')])
    body=migration.read_text()
    denied=subprocess.run(cmd,input=body,capture_output=True,text=True,timeout=30)
    if not denied.returncode or 'not governed by active PRE_EKB_GATE' not in denied.stderr:
        raise RuntimeError("D07_EKB_NEGATIVE_FAILED "+denied.stderr[:400])
    query("""INSERT INTO public.lf_operation_contracts
        (operation_code,contract_code,contract_path,status,required_before_write)
        VALUES('ESCRITURA_BASE_CONOCIMIENTO_LF','CONTRACT-PRE-EKB-GATE-LF-v0.1',
         'fixture://pre-ekb','ACTIVE_ENFORCEMENT','{"pre_ekb_gate_required":true}');""")
    query(body)
    query(body)
    if query("""SELECT count(*) FROM plataforma.nucleo_errores
      WHERE puerta='MODULO.D07' AND codigo IN
      ('API_DATA_CONTRACT_D07_CI_ORDER_IDENTITY_MISMATCH','FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED',
       'DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE','TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED','GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED')
       AND length(btrim(accion))>=10;""").strip()!='5':
        raise RuntimeError("D07_ERROR_CATALOG_READBACK_FAILED")
    class Reader:
        def sql(self,statement,eid,step,**params):
            return json.loads(query(statement,**params))
    helper=root/'sandbox/lf_contract_gate_test/transversal_assets/d07_ci_repair_order.py'
    lookup=runpy.run_path(str(helper))['lookup_ci_knowledge']
    codes=['ARTIFACT_CARRIER_SCOPE_UNATTESTED','NATIVE_SOURCE_WORKTREE_MISMATCH']
    for code in codes:
        hits=lookup(Reader(),migration.stem,'readback',[code],'R5_EROSION_PROCESO')['results']
        if sorted(x['basis'] for x in hits)!=['CODE','FAMILY'] or not any(
            x['basis']=='CODE' and x['code']==code.replace('_','-') for x in hits):
            raise RuntimeError('D07_EKB_RECURRENCE_NOT_FOUND '+code)
    if query("""SELECT count(*) FROM public.lf_error_knowledge k JOIN public.lf_eventos e
        ON e.entidad_codigo=k.codigo AND e.entidad_tipo='LF_PIPELINE_EKB'
        WHERE k.frecuencia=1 AND e.payload->>'classification'='NEW_ERROR';""").strip()!='2':
        raise RuntimeError('D07_EKB_DUPLICATE_DELIVERY')
    print('D07_EKB_PG17 seeds=2 events=2 replay=deduplicated recurrence=2/2 missing_gate=rejected',flush=True)


def qualify_additional_learning(cmd,query,migration,*,concurrent=False):
    """Qualify the exact additional migration with the already installed writer."""
    body=migration.read_text()
    group07=migration.name.endswith("_lf_d07_ekb_order_v1.sql")
    if group07:
        # Owner order exercised before bootstrap. Exercise its exact learning
        # block here on the existing clone with the governed EKB writer.
        body="BEGIN;\n"+body[body.index("DO $learning$"):]
    denied=subprocess.run(cmd,input=body,capture_output=True,text=True,timeout=30)
    if not denied.returncode:
        raise RuntimeError("EKB_ADDITIONAL_UNAUTHORIZED_ACCEPTED")
    query("""INSERT INTO public.lf_operation_execution
        (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
        VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF',
          'MIGRATION',:'code','cristhianlujan/claude-persona-lf-patch',
          'supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
          '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",code=migration.stem)
    query("DELETE FROM public.lf_operation_contracts WHERE operation_code='ESCRITURA_BASE_CONOCIMIENTO_LF' AND contract_code='CONTRACT-PRE-EKB-GATE-LF-v0.1';")
    denied=subprocess.run(cmd,input=body,capture_output=True,text=True,timeout=30)
    if not denied.returncode or 'not governed by active PRE_EKB_GATE' not in denied.stderr:
        raise RuntimeError("EKB_ADDITIONAL_GATE_NEGATIVE_FAILED "+denied.stderr[:400])
    query("""INSERT INTO public.lf_operation_contracts
        (operation_code,contract_code,contract_path,status,required_before_write)
        VALUES('ESCRITURA_BASE_CONOCIMIENTO_LF','CONTRACT-PRE-EKB-GATE-LF-v0.1',
         'fixture://pre-ekb','ACTIVE_ENFORCEMENT','{"pre_ekb_gate_required":true}');""")
    if concurrent:
        qualify_ekb_concurrent(cmd,query,migration,body)
    query(body)
    query(body)
    # Each row and event is also checked by the exact source migration itself.
    count=query("""SELECT count(*) FROM public.lf_error_knowledge k
        JOIN public.lf_eventos e ON e.entidad_codigo=k.codigo AND e.entidad_tipo='LF_PIPELINE_EKB'
        WHERE k.frecuencia=1 AND e.payload->>'classification'='NEW_ERROR'
        AND k.codigo LIKE :'prefix';""",prefix='D07-%' if group07 else 'HARNESS-%').strip()
    if group07:
        if count!='3':
            raise RuntimeError("D07_EKB_REPLAY_READBACK_FAILED "+count)
        print("D07_EKB_LEARNING_PG17 records=3 replay=deduplicated missing_gate=rejected",flush=True)
        return
    # Existing A2 and subsequent data packets share the exact readback contract.
    # Count only this packet, not any other HARNESS or business-domain lesson.
    import re
    payload = re.search(r"records jsonb := (\$[A-Za-z_][A-Za-z_0-9]*\$)(.*?)\1::jsonb;", body, re.S)
    if not payload:
        raise RuntimeError("EKB_ADDITIONAL_PACKET_PAYLOAD_MISSING")
    records = json.loads(payload.group(2))
    codes = [r["codigo"] for r in records]
    if not codes or len(set(codes)) != len(codes):
        raise RuntimeError("EKB_ADDITIONAL_PACKET_CODES_INVALID")
    if migration.name.endswith("_lf_front_a2_ekb_verified_findings_v1.sql") and len(codes) != 5:
        raise RuntimeError("EKB_ADDITIONAL_A2_CENSUS_DRIFT")
    exact_count = query("""SELECT count(*) FROM public.lf_error_knowledge k
        JOIN public.lf_eventos e ON e.entidad_codigo=k.codigo AND e.entidad_tipo='LF_PIPELINE_EKB'
        WHERE k.frecuencia=1 AND e.payload->>'classification'='NEW_ERROR'
        AND k.codigo IN (SELECT jsonb_array_elements_text(:'codes'::jsonb));""",codes=json.dumps(codes)).strip()
    if exact_count != str(len(codes)):
        raise RuntimeError("EKB_ADDITIONAL_REPLAY_READBACK_FAILED "+exact_count)
    print(f"EKB_ADDITIONAL_PG17 records={exact_count} replay=deduplicated missing_train=rejected missing_gate=rejected",flush=True)



def qualify_ekb_concurrent(cmd,query,migration,body):
    """Real PG17 two-session replay of the existing caller, not a new writer."""
    import hashlib
    import pathlib
    import re
    import runpy
    import time
    from concurrent.futures import ThreadPoolExecutor
    common=runpy.run_path(str(pathlib.Path(__file__).resolve().parent.parent/"transversal_assets/validation_report/validation_report.py"))
    domains=("source","rollback","holder_observed","waiter_observed","both_committed","same_source","separate_source","old_source_replay")
    report=common["ValidationReport"](domains,name="r09-existing-ekb-caller-concurrency")
    match=re.search(r"records jsonb := (\$[A-Za-z_][A-Za-z_0-9]*\$)(.*?)\1::jsonb;",body,re.S)
    # The migration's one exact lesson supplies the same occurrence to both sessions.
    if not match or len(json.loads(match.group(2)))!=1 or not body.rstrip().endswith("COMMIT;"):
        report.check("source",False,"R09_EKB_SOURCE_BOUNDARY",{"action":"Recover the exact one-lesson migration and transaction boundary."})
        report.raise_if_failed()
    report.check("source",True,"R09_EKB_SOURCE_BOUNDARY",{"action":"Preserve the exact caller body."})
    lesson=json.loads(match.group(2))[0]
    code,ref=lesson["codigo"],lesson["source_ref"]
    precommit=body.rstrip()[:-len("COMMIT;")]
    def readback():
        return json.loads(query("""SELECT jsonb_build_object(
          'frequency',(SELECT coalesce(sum(frecuencia),0) FROM public.lf_error_knowledge WHERE codigo=:'code'),
          'rows',(SELECT count(*) FROM public.lf_error_knowledge WHERE codigo=:'code'),
          'events',(SELECT coalesce(jsonb_agg(jsonb_build_object('source',payload->>'source_ref','classification',payload->>'classification','id',id) ORDER BY id),'[]'::jsonb) FROM public.lf_eventos WHERE entidad_tipo='LF_PIPELINE_EKB' AND entidad_codigo=:'code' AND payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'))""",code=code))
    # A rollback must not leave the learning or its append-only event.
    before=readback()
    query(precommit+"ROLLBACK;")
    rolled=readback()
    report.check("rollback",before==rolled and rolled=={"frequency":0,"rows":0,"events":[]},
                 "R09_EKB_ABORT_RESIDUE",{"action":"Rollback both the writer row and event atomically.","observed":rolled})
    names=("r09_ekb_holder","r09_ekb_waiter")
    def run_session(name,sql):
        return subprocess.run(cmd,input="SET application_name='"+name+"';\n"+sql,text=True,capture_output=True,timeout=40)
    def observe(name,event_type,event):
        deadline=time.monotonic()+7
        while time.monotonic()<deadline:
            got=query("""SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE datname=current_database()
               AND application_name=:'name' AND wait_event_type=:'kind' AND wait_event=:'event');""",
               name=name,kind=event_type,event=event).strip()
            if got=="t":
                return True
            time.sleep(.1)
        return False
    with ThreadPoolExecutor(max_workers=2) as pool:
        first=pool.submit(run_session,names[0],precommit+"SELECT pg_sleep(10); COMMIT;")
        holder=observe(names[0],"Timeout","PgSleep")
        second=pool.submit(run_session,names[1],body)
        waiter=observe(names[1],"Lock","advisory")
        a,b=first.result(),second.result()
    report.check("holder_observed",holder,"R09_EKB_HOLDER_NOT_OBSERVED",{"action":"Observe first committed candidate while its transaction remains open."})
    report.check("waiter_observed",waiter,"R09_EKB_LOCK_CONTENTION_NOT_OBSERVED",{"action":"Prove second backend actually waits for the original advisory lock."})
    report.check("both_committed",a.returncode==b.returncode==0,"R09_EKB_PARALLEL_REPLAY_FAILED",{"action":"Inspect both exact caller transactions and correct the failing source.","first":a.stderr[-1000:],"second":b.stderr[-1000:]})
    same=readback()
    same_ok=same["frequency"]==same["rows"]==len(same["events"])==1 and same["events"][0]["source"]==ref and same["events"][0]["classification"]=="NEW_ERROR"
    report.check("same_source",same_ok,"R09_EKB_DUPLICATE_OCCURRENCE",{"action":"Reconcile under the original lock before reissuing the writer.","observed":same})
    # Separate, explicitly synthetic occurrence exercises the actual writer's
    # recurrence behavior. Roll back this probe so the existing reader suite
    # still sees the original historical migration and frequency.
    alternate="fixture://r09-distinct-verified-occurrence"
    probe=dict(lesson,source_ref=alternate,evidencia="Synthetic distinct occurrence for PG17 regression only")
    observed=query("""BEGIN;
      SELECT public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',:'item'::jsonb,
       (SELECT execution_id FROM public.lf_operation_execution WHERE target_code=:'target' AND status='IN_PROGRESS'))->>'classification';
      SELECT jsonb_build_object('frequency',(SELECT frecuencia FROM public.lf_error_knowledge WHERE codigo=:'code'),
       'sources',(SELECT count(DISTINCT payload->>'source_ref') FROM public.lf_eventos WHERE entidad_tipo='LF_PIPELINE_EKB' AND entidad_codigo=:'code'));
      ROLLBACK;""",item=json.dumps(probe),target=migration.stem,code=code).splitlines()
    recurrence=len(observed)==2 and observed[0]=="RECURRENCE" and json.loads(observed[1])=={"frequency":2,"sources":2} and readback()==same
    report.check("separate_source",recurrence,"R09_EKB_DISTINCT_OCCURRENCE_LOST",{"action":"Preserve genuine separate-source recurrence and rollback the synthetic probe.","observed":observed})
    query(body)
    report.check("old_source_replay",readback()==same,"R09_EKB_REPLAY_HISTORY_CHANGED",{"action":"Reuse immutable source event without changing frequency or identity."})
    report.raise_if_failed()
    print("R09_EKB_CONCURRENT_PASS "+json.dumps({"source_sha256":hashlib.sha256(migration.read_bytes()).hexdigest(),"holder_observed":holder,"waiter_observed":waiter,"same_source_frequency":same["frequency"],"same_source_events":len(same["events"]),"source_ref":ref,"distinct_source_probe_rolled_back":recurrence,"rollback_preserved":before==rolled,"fixture_authority":True,"production_write":False,"qualification_receipt":False}),flush=True)

def qualify_owner_dispatch(root,query,exact_claim=None):
    """Replay the real recorder and queue in the isolated clone."""
    old=json.loads(query("""SELECT jsonb_build_object('execution_id',r.execution_id,'subject',r.decision_material#>'{d06_ci,expected_subject}','stage',r.stage)
      FROM private.lf_execution_transition_receipts_v1 r WHERE r.step_id='repair_external' AND r.decision='REPAIR'
      AND r.decision_material ? 'd06_ci' ORDER BY r.seq LIMIT 1;"""))
    def new_fixture():
        eid="fixture-owner-"+uuid.uuid4().hex
        query("""UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp() WHERE status IN ('QUEUED','CLAIMED');
          INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,idempotency_key,request_sha256,created_by_execution_id)
          SELECT :'eid',operation_code,target_type,target_code,target_repo,target_path,'IN_PROGRESS',manifest,:'eid',request_sha256,:'eid'
          FROM public.lf_operation_execution WHERE execution_id=:'old';
          SELECT public.lf_execution_admit_v1(:'eid',(SELECT manifest->'observed_facts' FROM public.lf_operation_execution WHERE execution_id=:'eid'));
          INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
          VALUES(:'eid','OWNER_LANE','GPT_NATIVE',private.lf_sha256_jsonb_v1('{"lane":"GPT_NATIVE","owner":"fixture-owner"}'::jsonb),'{"owner":"fixture-owner"}',:'stage');""",eid=eid,old=old["execution_id"],stage=old["stage"])
        return eid
    if exact_claim is not None and exact_claim is not True:
        old_def=query("SELECT prosrc FROM pg_proc WHERE oid='public.lf_harness_dispatch_claim_v1(text,text)'::regprocedure;")
        query(exact_claim.read_text())
        assert query("SELECT prosrc FROM pg_proc WHERE oid='public.lf_harness_dispatch_claim_v1(text,text)'::regprocedure;")==old_def
        assert query("SELECT has_function_privilege('anon','public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text)','EXECUTE');").strip()=="f"
        assert query("SELECT count(*) FROM plataforma.nucleo_errores WHERE puerta='MODULO.D07' AND codigo LIKE '%_D07_DISPATCH_EXACT_%';").strip()=="21"
        assert query("SELECT has_function_privilege('service_role','public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text)','EXECUTE');").strip()=="t"
    eid=new_fixture()
    subject=old["subject"]
    def transition(event=None,subject0=None,proof=None,success=False):
        subject0=subject0 or subject
        obs={**subject0,"evidence_schema_version":"ci-run-observation/v1","status":"completed","conclusion":"success" if success else "failure","validation_report":None if success else {
          "verdict":"FAIL","failure_count":1,"domains_not_run":[],"failures":[{"domain":"github_actions","code":"TESTING_OBLIGATIONS_CI_JOB_FAILED","action":"Correct the failed declaration","job_name":"declaration","job_id":42,"conclusion":"failure"}]}}
        return json.loads(query("""WITH stamp AS (SELECT to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"') t)
          SELECT public.lf_execution_transition_decide_v1(:'eid','repair_external','ENTER',
            jsonb_strip_nulls(jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/9001','request_sha256',repeat('a',64),'event_id',nullif(:'event',''))),
            jsonb_build_object('d06_ci_server',jsonb_build_object('state','VERIFIED','verified',true,'source','SERVER_GITHUB_PUBLIC',
              'run_id',(:'subject'::jsonb)->>'run_id','observation',(:'obs'::jsonb)||jsonb_build_object('created_at',t,'observed_at',t),'expected_subject',:'subject'::jsonb,'report_source','GITHUB_ACTIONS_JOBS_AND_STEPS')
              ||CASE WHEN :'proof'='null' THEN '{}'::jsonb ELSE jsonb_build_object('successor_proof',:'proof'::jsonb) END)) FROM stamp;""",
              eid=eid,event=event or "",obs=json.dumps(obs),subject=json.dumps(subject0),proof=json.dumps(proof)))
    before=transition(); order=before.get("d07_recovery") or {}
    if before["decision"]!="REPAIR" or order.get("state")!="DISPATCHED" or order["budget"]["attempts_used"]!=1:
        raise RuntimeError("D07_OWNER_ORDER_NOT_DISPATCHED "+json.dumps(before)[:1500])
    event=before["occurrence"]["event_id"]
    other=json.loads(query("SELECT public.lf_harness_dispatch_claim_v1('GPT_NATIVE','foreign-owner');"))
    assert other["outcome"]=="EMPTY",other
    def exact(result, **overrides):
        c=result["d07_recovery"]["carrier"]
        params={"eid":c["execution_id"],"dispatch":c["dispatch_id"],"lane":c["lane"],
                "owner":c["owner"],"sha":result["receipt_sha256"],"repo":result["d07_recovery"]["source"]["expected_subject"]["repository"],**overrides}
        return json.loads(query("SELECT public.lf_harness_dispatch_claim_exact_v1(:'eid',:'dispatch'::bigint,:'lane', :'owner',:'sha',:'repo');",**params))
    if exact_claim is None:
        claim=json.loads(query("SELECT public.lf_harness_dispatch_claim_v1('GPT_NATIVE','fixture-owner');"))
    else:
        did=order["carrier"]["dispatch_id"]
        def reject(expected,**kwargs):
            r=exact(before,**kwargs)
            assert r["outcome"]=="BLOCKED" and r["code"]==expected and r["action"] and r["effect_authority"] is False,r
            assert query("SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=:'id'::bigint;",id=did).strip()=="QUEUED"
        reject("DEPENDENCIES_D07_DISPATCH_EXACT_EXECUTION_NOT_FOUND",eid="nonexistent-execution")
        reject("DEPENDENCIES_D07_DISPATCH_EXACT_NOT_FOUND",dispatch=did+1000000)
        reject("GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_OWNER_MISMATCH",lane="CLAUDE_NATIVE")
        reject("GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_OWNER_MISMATCH",owner="foreign-owner")
        reject("SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH",sha="0"*64)
        reject("SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH",repo="foreign/repo")
        bad=exact(before,eid="!",dispatch=-1,lane="TRAIN",owner="!",sha="bad")
        assert bad["code"]=="API_DATA_CONTRACT_D07_DISPATCH_EXACT_INPUT_INVALID" and len(bad["failures"])==5,bad
        query("UPDATE public.lf_operation_execution SET lease_owner='other',lease_expires_at=clock_timestamp()+interval '1 minute' WHERE execution_id=:'eid';",eid=eid)
        reject("IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE")
        query("UPDATE public.lf_operation_execution SET lease_owner=NULL,lease_expires_at=NULL WHERE execution_id=:'eid';",eid=eid)
        unrelated=query("""INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
           SELECT execution_id,operation_code,'repair_external','GPT_NATIVE','RESUME_SAME_EXECUTION'
           FROM public.lf_operation_execution WHERE execution_id=:'old' RETURNING dispatch_id;""",old=old["execution_id"]).strip()
        claim=exact(before)
        assert claim==exact(before) and claim["allowed_paths"],claim
        assert query("SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=:'id'::bigint;",id=unrelated).strip()=="QUEUED"
        print("D07_EXACT_CLAIM_PG17 legacy_unchanged=1 grants=2 negatives=8 exact=1 idempotent=1 unrelated_preserved=1",flush=True)
    assert claim["outcome"]=="CLAIMED" and claim["repair_order"]==order and claim["repair_order_receipt_sha256"]==before["receipt_sha256"],claim
    repeated=transition(event); assert repeated["d07_recovery"]["budget"]==order["budget"],repeated
    assert repeated["d07_recovery"]["carrier"]==order["carrier"],repeated
    print("D07_OWNER_LANE_PG17 order=1 claim=1 foreign=REJECTED retry=DEDUPLICATED",flush=True)

    def successor(last,new_run,new_head,success=False):
        spec=json.loads(query("SELECT public.lf_d06_ci_context_v1(:'eid','repair_external',:'run',NULL);",eid=eid,run=new_run))
        assert spec["state"]=="SUCCESSOR_PENDING",spec
        old_subject=spec["prior_subject"]
        subject0={**old_subject,"head_sha":new_head,"run_id":new_run,"run_attempt":1}
        proof={"order_receipt_sha256":spec["order_receipt_sha256"],"from":old_subject,"base_sha":old_subject["head_sha"],
          "merge_base_sha":old_subject["head_sha"],"head_sha":new_head,"run_id":new_run,"status":"ahead","paths":spec["allowed_paths"]}
        return transition(event,subject0,proof,success)
    new_head="a"*40 if subject["head_sha"]!="a"*40 else "b"*40
    after=successor(repeated,"9002",new_head,True)
    assert after["decision"] in ("ALLOW","ALLOW_WITH_UNDETERMINED") and after["d07_recovery"]["state"]=="CI_REVALIDATED",after
    assert after["d07_recovery"]["budget"]==order["budget"],after
    assert after["d06_ci"]["expected_subject"]["head_sha"]==new_head and after["d06_ci"]["source_verified"],after
    assert query("SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=:'id'::bigint;",id=order["carrier"]["dispatch_id"]).strip()=="DONE"
    print("D07_OWNER_SUCCESSOR_PG17 simulated_push=1 verified_green=1 same_occurrence=1 budget_preserved=1",flush=True)

    # An independently verified failed successor consumes the previous attempt;
    # a limit of one, tightened only in this disposable clone, forbids a second.
    query("UPDATE plataforma.config_global SET config_value='1' WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS';")
    eid=new_fixture(); first=transition(); event=first["occurrence"]["event_id"]
    assert first["d07_recovery"]["budget"]=={"max_attempts":1,"attempts_used":1,"remaining":0},first
    claimed=exact(first) if exact_claim is not None else json.loads(query("SELECT public.lf_harness_dispatch_claim_v1('GPT_NATIVE','fixture-owner');"))
    assert claimed["execution_id"]==eid,claimed
    exhausted=successor(first,"9003",new_head,False)
    assert exhausted["decision"]=="BLOCK" and exhausted["d06_ci"]["decision"]=="BLOQUEAR",exhausted
    assert exhausted["d07_recovery"]["code"]=="TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED",exhausted
    assert exhausted["d07_recovery"]["budget"]["attempts_used"]==1,exhausted
    def check_canonical(result):
        persisted=json.loads(query("""SELECT jsonb_build_object('decision',decision,'valid',receipt_sha256=private.lf_sha256_jsonb_v1(decision_material),
          'package',decision_material#>>'{d06_ci,package_digest}') FROM private.lf_execution_transition_receipts_v1
          WHERE execution_id=:'eid' AND receipt_sha256=:'sha';""",eid=eid,sha=result["receipt_sha256"]))
        assert persisted=={"decision":"BLOCK","valid":True,"package":result["d06_ci"]["package_digest"]},persisted
    check_canonical(exhausted)
    print("D07_OWNER_BUDGET_PG17 BLOCK=canonical attempts=1 no_reset=1",flush=True)
    query("UPDATE private.lf_harness_deadline_policy_v1 SET max_idle=interval '1 millisecond' WHERE policy_code='HARNESS_DEFAULT';")
    eid=new_fixture(); first=transition(); assert first["d07_recovery"]["state"]=="DISPATCHED",first
    query("SELECT pg_sleep(0.02);")
    if exact_claim is not None:
        expired=exact(first)
        assert expired["code"]=="TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED",expired
    query("SELECT public.lf_harness_dispatch_enqueue_v1(50);")
    elapsed=json.loads(query("""SELECT decision_material||jsonb_build_object('receipt_sha256',receipt_sha256)
       FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=:'eid' ORDER BY seq DESC LIMIT 1;""",eid=eid))
    assert elapsed["decision"]=="BLOCK" and elapsed["d07_recovery"]["code"]=="TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED",elapsed
    check_canonical(elapsed)
    print("D07_OWNER_DEADLINE_PG17 BLOCK=canonical scheduled_sweep=1",flush=True)
    return {"decision":before["decision"],"order_state":order["state"],"budget":order["budget"],
            "foreign_claim":other["outcome"],"owner_claim":claim["outcome"],"claim_keys":sorted(claim),
            "successor_decision":after["decision"],"successor_state":after["d07_recovery"]["state"],
            "budget_terminal":exhausted["decision"],"budget_code":exhausted["d07_recovery"]["code"],
            "deadline_terminal":elapsed["decision"],"deadline_code":elapsed["d07_recovery"]["code"]}

def qualify_profile_judge(root,cmd,query,migration):
    """Rebuild the live predecessors in this disposable clone and execute the entire Train SQL."""
    import tempfile
    body=migration.read_text()
    candidate=body[body.index("CREATE OR REPLACE FUNCTION"):body.rindex("COMMIT;")]
    patch=root/"sandbox/lf_contract_gate_test/nucleo_ci/profile_judge_predecessors.diff"
    with tempfile.TemporaryDirectory() as tmp:
        previous=type(root)(tmp)/"procedures.sql"
        previous.write_text(candidate)
        subprocess.run(["git","apply","--whitespace=nowarn",str(patch)],cwd=tmp,check=True)
        # Only relation types absent from the reduced native schema are needed at compile time.
        query("CREATE TABLE IF NOT EXISTS public.lf_ig_native_chat_receipt_v1(id text);"
              "CREATE TABLE IF NOT EXISTS public.lf_profile_semantic_independence_finding_v1(id text);"
              "CREATE TABLE IF NOT EXISTS public.lf_qualification_receipts(id text);"
              "CREATE TABLE IF NOT EXISTS public.lf_operation_step_judge_bindings(id text);"
              "CREATE TABLE IF NOT EXISTS public.lf_activos(id text);"
              "CREATE TABLE IF NOT EXISTS private.lf_typed_evidence_schema_registry_v3(id text);"
              +previous.read_text())
    denied=subprocess.run(cmd,input=body,capture_output=True,text=True,timeout=30)
    if not denied.returncode or "PROFILE_JUDGE_PREDECESSOR_DRIFT" in denied.stderr:
        raise RuntimeError("Expected missing Train before profile learning: "+denied.stderr[:600])
    query("""INSERT INTO public.lf_operation_execution
      (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
      VALUES('EXEC-DB-TRAIN-PR6337-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF',
        'MIGRATION',:'code','cristhianlujan/claude-persona-lf-patch',
        'supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
        '{"producer":"lf-migration-merge-train","pr":"6337","train_run_id":"1","fixture_only":true}');""",code=migration.stem)
    query(body.replace("COMMIT;", "ROLLBACK;"))
    query(body)
    drift=subprocess.run(cmd,input=body,capture_output=True,text=True,timeout=30)
    if not drift.returncode or "PROFILE_JUDGE_PREDECESSOR_DRIFT" not in drift.stderr:
        raise RuntimeError("Expected changed predecessors after profile migration")
    print("PROFILE_JUDGE_TRAIN_PG17 rollback=1 applied=1 drift_rejected=1 ekb=2",flush=True)
