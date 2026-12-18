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


def qualify(container, root, psql, live_validation=None, wait_age=None, agent_migration=None):
    database="d07_"+uuid.uuid4().hex
    psql(container,"CREATE DATABASE "+database+" TEMPLATE postgres;",database="template1")
    cmd=["docker","exec","-i",container,"psql","-XAtq","-U","postgres","-d",database,"-v","ON_ERROR_STOP=1"]
    # Keep the independent P4 replay population and seed cardinality unchanged.
    second="d07_numeric_"+uuid.uuid4().hex
    psql(container,"CREATE DATABASE "+second+" TEMPLATE postgres;",database="template1")
    alternate=cmd.copy()
    alternate[alternate.index("-d")+1]=second
    run_local_bridge(root,alternate,numeric=True)
    run_local_bridge(root,cmd,live_validation,wait_age,agent_migration)
    return database


def run_local_bridge(root,cmd,live_validation=None,wait_age=None,agent_migration=None,*,numeric=False):
    native=root/"sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17"
    def query(q,**kwargs):
        args=cmd.copy()
        for key,value in kwargs.items():
            args.extend(["-v",key+"="+str(value)])
        return subprocess.run(args,input=q,text=True,stdout=subprocess.PIPE,check=True,timeout=60).stdout
    query(ddl(native))
    query("ALTER TABLE private.lf_execution_transition_receipts_v1 DROP CONSTRAINT lf_execution_transition_receipts_v1_execution_id_fkey, ADD CONSTRAINT lf_execution_transition_receipts_v1_execution_id_fkey FOREIGN KEY (execution_id) REFERENCES public.lf_operation_execution(execution_id);")
    replay_inputs=run_bridge(native,root,cmd,query,numeric)
    if numeric:
        return
    qualify_learning(root,cmd,query)
    if live_validation is not None:
        import runpy
        module = runpy.run_path(str(native.parents[1] / "nucleo_ci/d06_live_pg17.py"))
        p4_before=module["qualify"](root, query, live_validation, replay_inputs)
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
        query(p3b[:p3b.index("CREATE TEMP TABLE")])
    if wait_age is not None:
        if live_validation is None:
            raise RuntimeError('P2C_P4_PREDECESSOR_REQUIRED')
        runpy.run_path(str(native.parents[1] / 'nucleo_ci/d06_ci_wait_age_pg17.py'))['qualify'](root, query, wait_age, replay_inputs)
    after=qualify_owner_dispatch(root,query)
    if agent_migration is not None:
        if before != after:
            raise RuntimeError("P5A_DISPATCH_CLAIM_DRIFT "+json.dumps({"before":before,"after":after}))
        print("P5A_DISPATCH_CLAIM_PARITY "+json.dumps({"before":before,"after":after}),flush=True)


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


def run_bridge(native,root,cmd,query,numeric):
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
    sys.path[:0]=[str(assets/'sandbox_construction'),str(assets/'capability_selector')]
    try:
        make=runpy.run_path(str(assets/'sandbox_construction/native_evaluation_consumer.py'))['_continuation']
        test=runpy.run_path(str(native/'test_terminal_readback.py'))['ExitGate']()
    finally:
        del sys.path[:2]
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
    prepare_writer(root,cmd,query)
    test.verify_external_recovery_pg17(carrier,cmd,template,root,ci_transition=transition,
                                       learning_pipeline=fixture_pipeline(root,query,carrier),numeric=numeric)
    return replay_inputs


def fixture_pipeline(root,query,carrier):
    """Exercise the real writer on this disposable clone only. No product approval."""
    import runpy
    lookup=runpy.run_path(str(root/"sandbox/lf_contract_gate_test/transversal_assets/d07_ci_repair_order.py"))["lookup_ci_knowledge"]
    def deliver(eid,step,digest):
        # Re-read the two immutable pins and the exact recorder occurrence.
        proof=carrier.sql("""SELECT coalesce((SELECT jsonb_build_object(
            'result',p.pin_payload->'record','incident',a.pin_payload->'incident')
          FROM private.lf_execution_pins_v1 p JOIN private.lf_execution_pins_v1 a
            ON a.execution_id=p.execution_id AND a.pin_key='native-external-repair:'||split_part(p.pin_key,':',2)
           AND a.pin_sha256=p.pin_payload->>'reservation_sha256'
           AND a.pin_sha256=private.lf_canonical_sha256_v1(a.pin_payload)
          JOIN private.lf_execution_transition_receipts_v1 r ON r.execution_id=p.execution_id
           AND r.step_id=:'cursor' AND r.decision='REPAIR'
           AND r.receipt_sha256=p.pin_payload#>>'{record,transition_receipt_sha256}'
           AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
          WHERE p.execution_id=:'eid' AND p.pin_key LIKE 'native-external-result:%'
           AND p.pin_sha256=:'digest' AND p.pin_sha256=private.lf_canonical_sha256_v1(p.pin_payload)
           AND p.pin_payload#>>'{record,error_sha256}'=a.pin_payload#>>'{incident,error_sha256}'
           AND p.pin_payload#>>'{record,artifact_sha256}'=a.pin_payload#>>'{incident,artifact_sha256}'
           AND p.pin_payload->'effect_authority'='false'::jsonb),'{}'::jsonb);""",eid,step,digest=digest)
        record=proof.get("result",{})
        observed=proof.get("incident",{}).get("observations",{})
        validation=record.get("revalidation",{})
        if (record.get("state")!="REVALIDATED" or not record.get("ekb_sha256")
                or record.get("learning",{}).get("phase")!="PROPOSE_GOVERNED_LEARNING"
                or validation.get("outcome")!="PASS" or validation.get("terminal") is not True
                or validation.get("verified") is not True or not validation.get("artifact_sha256")
                or validation.get("artifact_sha256")==record.get("artifact_sha256")
                or tuple(observed.get(k) for k in ("error_code","field","expected","actual","root_cause_family")) not in (
                    ("FIXTURE_DECLARATION_INCOMPLETE","required_component","ready",None,"R2_NO_VE"),
                    ("FIXTURE_INVALID_INTEGER","port","443","invalid","R5_EROSION_PROCESO"))):
            raise RuntimeError("GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED")
        pattern=observed["error_code"]
        code=pattern.replace("_","-")
        # This mapping is exclusively the PG17 fixture's independent acceptance.
        item=dict(codigo=code,patron=pattern,categoria="TESTING",titulo=pattern,
            descripcion="The isolated SQL gate rejected "+observed["field"],
            causa_raiz="Invalid integer syntax" if observed["actual"] else "Missing required field",
            prevencion="Supply a valid "+observed["field"]+" before validation.",
            validacion="Check "+observed["field"]+" against "+observed["expected"]+" in PostgreSQL.",
            severidad="Medium",lifecycle_phase="IMPLEMENTATION",consumer_role=["GPT_NATIVE"],
            root_cause_family=observed["root_cause_family"],detectability="LOUD_EARLY",
            source_context=json.dumps({"field":observed["field"],"value":observed["expected"]}),
            source_ref=validation["evidence_ref"],
            evidencia="[D07:"+digest+"]")
        # Serialize by the writer's own lock key. A replay must read the original event.
        raw=query("""BEGIN;
          SELECT pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||:'code',0));
          SELECT CASE WHEN EXISTS(SELECT 1 FROM public.lf_error_knowledge
              WHERE codigo=:'code' OR patron=:'pattern') THEN '{}'::jsonb
            ELSE public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',:'item'::jsonb,:'eid') END;
          COMMIT;""",eid=eid,code=code,pattern=pattern,item=json.dumps(item))
        written=json.loads(raw)
        event=carrier.sql("""SELECT coalesce((SELECT e.id FROM public.lf_error_knowledge k
          JOIN public.lf_eventos e ON e.entidad_codigo=k.codigo AND e.entidad_tipo='LF_PIPELINE_EKB'
          WHERE k.codigo=:'code' AND k.patron=:'pattern' AND k.frecuencia=1
            AND k.causa_raiz=:'cause' AND k.evidencia=:'marker' AND k.source_ref=:'ref'
            AND e.created_by_execution_id=:'eid' AND e.payload->>'classification'='NEW_ERROR'),0);""",
            eid,step,code=code,pattern=pattern,cause=item["causa_raiz"],marker=item["evidencia"],ref=item["source_ref"])
        if not event or (written and (written.get("event_id")!=event
                or written.get("writer")!="public.lf_write_pipeline_ekb_v1"
                or written.get("classification")!="NEW_ERROR")):
            raise RuntimeError("API_DATA_CONTRACT_D07_EKB_READBACK_FAILED")
        hits=lookup(carrier,eid,step,[pattern],item["root_cause_family"])["results"]
        if not any(h["code"]==code and h["basis"]=="CODE" and h["source_ref"]==item["source_ref"] for h in hits):
            raise RuntimeError("D07_EKB_RECURRENCE_NOT_FOUND")
        return {"status":"RECORDED" if written else "ALREADY_RECORDED","receipt":digest,
                "event_id":event,"execution_id":eid,"query_sha256":record["query_sha256"],"effect_authority":False}
    return deliver


def prepare_writer(root,cmd,query):
    """Install the original writer in the disposable clone and verify its negative gate."""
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


def qualify_learning(root,cmd,query):
    import runpy
    migration,=(root/"supabase/migrations").glob("*_lf_d07_ci_learning_v1.sql")
    body=migration.read_text()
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
        WHERE k.frecuencia=1 AND e.payload->>'classification'='NEW_ERROR';""").strip()!='3':
        raise RuntimeError('D07_EKB_DUPLICATE_DELIVERY')
    print('D07_EKB_PG17 seeds=2 events=2 replay=deduplicated recurrence=2/2 missing_gate=rejected',flush=True)


def qualify_owner_dispatch(root,query):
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
    claim=json.loads(query("SELECT public.lf_harness_dispatch_claim_v1('GPT_NATIVE','fixture-owner');"))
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
    claimed=json.loads(query("SELECT public.lf_harness_dispatch_claim_v1('GPT_NATIVE','fixture-owner');"))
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
    query("SELECT pg_sleep(0.02); SELECT public.lf_harness_dispatch_enqueue_v1(50);")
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
