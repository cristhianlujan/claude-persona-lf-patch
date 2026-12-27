"""PG17 only: real A1 recorder, exact A2 claim, historical no-effect handoff."""
import json

def qualify(root, query, migration):
    here=root/"sandbox/lf_contract_gate_test/nucleo_ci"
    a1=(here/"d06_recorder_shadow_pg17.sql").read_text()
    def legacy():
        return json.loads(query("BEGIN;\n"+a1+"\nROLLBACK;").splitlines()[-1])
    before=legacy()
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
     VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
      'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
      '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",code=migration.stem)
    query(migration.read_text())
    after=legacy()
    assert before["outputs"]==after["outputs"] and before["steps"]==after["steps"],(before,after)
    print("D07_A3_LEGACY_RECORDER_PARITY_PASS",flush=True)
    # The projected native schema lacks only this existing public handoff
    # ledger. The rollback fixture projects its actual column names, not a
    # replacement for the recorder, queue, carrier or D06 evaluator.
    setup=a1[:a1.index("CREATE FUNCTION pg_temp.a1_record")]+"""
    CREATE TABLE IF NOT EXISTS public.lf_skill_invocation_v1(skill_run_id text PRIMARY KEY,parent_execution_id text,
      child_execution_id text,status text,output jsonb);
    INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,target_repo,status,manifest,created_by_execution_id,idempotency_key,request_sha256)
     VALUES('ZZT-A3-PARENT','P4_FIXTURE','CAPABILITY','A3-PARENT','fixture/a3/parent','fixture/repo','IN_PROGRESS',
      '{"executor_mode":"GPT_NATIVE","governed_caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","caller_repository":"fixture/repo","caller_workflow_ref":"fixture/repo/.github/workflows/example.yml@refs/heads/main"}','ZZT-A3-PARENT','ZZT-A3-PARENT',repeat('f',64)),
     ('ZZT-A3','P4_FIXTURE','CAPABILITY','A3-CHILD','fixture/a3/child','fixture/repo','IN_PROGRESS',
      '{"profile_handoff":{"via":"SKILL_INVOKER","source_execution_id":"ZZT-A3-PARENT","skill_run_id":"A3-FIXTURE-RUN"},"runtime_enabled":false,"production_authorized":false,"production_impact":false,"caller_repository":"fixture/repo","caller_workflow_ref":"fixture/repo/.github/workflows/example.yml@refs/heads/main"}','ZZT-A3-PARENT','ZZT-A3',repeat('f',64));
    INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,child_execution_id,status,output)
     VALUES('A3-FIXTURE-RUN','ZZT-A3-PARENT','ZZT-A3','COMPLETED','{"escribe":false,"target_code":"A3-CHILD","target_path":"fixture/a3/child","operacion_requerida":"P4_FIXTURE"}');
    CREATE FUNCTION pg_temp.a3_record(s text,p jsonb,trusted boolean,eid text DEFAULT 'ZZT-A3') RETURNS jsonb LANGUAGE sql AS $$
     SELECT public.lf_record_operation_step_core_v1(eid,s,'fixture/a3/'||s,p,'ZZT-A3-PARENT',
      'P4_FIXTURE','CAPABILITY','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
      jsonb_build_object('valid',trusted,'server_assertions','[]'::jsonb,'server_hard_fails','[]'::jsonb),false,'A3_PG17')
    $$;

    -- Sandbox-only candidate: append supplemental evidence to the failed consumer.
    -- Historical producer evidence remains immutable. No judgment/effect authority.
    CREATE FUNCTION pg_temp.a3_successor_overlay(eid text, consumer text, receipt text,
        producer text, prior_sha text, material_key text, delta jsonb)
    RETURNS jsonb LANGUAGE plpgsql AS $overlay$
    DECLARE e public.lf_operation_execution%ROWTYPE;
      a public.lf_operation_execution_steps%ROWTYPE;
      b public.lf_operation_execution_steps%ROWTYPE;
      d private.lf_execution_transition_receipts_v1%ROWTYPE;
      o jsonb; old jsonb; failures jsonb:='[]'::jsonb;
    BEGIN
      SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=eid FOR UPDATE;
      SELECT * INTO a FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id=producer;
      SELECT * INTO b FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id=consumer;
      SELECT * INTO d FROM private.lf_execution_transition_receipts_v1
        WHERE execution_id=eid AND step_id=consumer AND receipt_sha256=receipt
          AND NOT (decision_material ? 'd07_step_recovery') ORDER BY seq DESC LIMIT 1;
      o:=private.lf_d07_recorded_step_latest_v1(eid,consumer)->'order';
      old:=a.evidence_payload->material_key;
      IF e.status IS DISTINCT FROM 'IN_PROGRESS' OR
          private.lf_execution_cursor_v1(eid)->>'next_step' IS DISTINCT FROM consumer THEN
        failures:=failures||jsonb_build_array('D07_CURSOR_OR_EXECUTION_MISMATCH');
      END IF;
      IF d.receipt_sha256 IS NULL OR d.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(d.decision_material)
          OR d.decision NOT IN ('BLOCK','REPAIR') OR d.decision_material->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR o->>'state' IS DISTINCT FROM 'DISPATCHED'
          OR o->>'source_d06_receipt_sha256' IS DISTINCT FROM receipt
          OR o->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR o->'carrier' IS DISTINCT FROM private.lf_d07_recorded_step_scope_v1(eid)
          OR (o->>'deadline')::timestamptz<=clock_timestamp()
          OR NOT EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q
            WHERE q.execution_id=eid AND q.cursor_step=consumer AND q.dispatch_id=(o->>'dispatch_id')::bigint
              AND q.status='CLAIMED' AND q.claimed_by=o#>>'{carrier,owner}') THEN
        failures:=failures||jsonb_build_array('D07_EXACT_CLAIM_REQUIRED');
      END IF;
      IF a.step_id IS NULL OR b.step_id IS NULL OR a.step_order>=b.step_order
          OR a.evidence_payload#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb
          OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings j
            WHERE j.operation_code=e.operation_code AND j.step_id=a.step_id AND j.step_order=a.step_order
              AND j.status='ACTIVE_ENFORCEMENT' AND j.clean_result_value=a.status
              AND j.judge_code=a.evidence_payload->>'derived_by_judge')
          OR prior_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(a.evidence_payload) THEN
        failures:=failures||jsonb_build_array('D07_PRODUCER_PIN_MISMATCH');
      END IF;
      IF jsonb_typeof(old) IS DISTINCT FROM 'object' OR jsonb_typeof(delta) IS DISTINCT FROM 'object'
          OR delta='{}'::jsonb THEN failures:=failures||jsonb_build_array('D07_MATERIAL_NOT_SUPPLEMENTABLE');
      ELSIF EXISTS(SELECT 1 FROM jsonb_object_keys(delta) k WHERE old ? k) THEN
        failures:=failures||jsonb_build_array('D07_EXISTING_FIELD_REPLACEMENT_FORBIDDEN');
      END IF;
      IF failures<>'[]'::jsonb THEN RETURN jsonb_build_object('status','BLOCKED','failures',failures,'effect_authority',false); END IF;
      RETURN jsonb_build_object('status','CANDIDATE_ONLY','execution_id',eid,'consumer_step',consumer,
        'source_step',producer,'source_evidence_ref',a.evidence_ref,'source_evidence_sha256',prior_sha,
        'source_d06_receipt_sha256',receipt,'dispatch_id',o->'dispatch_id',
        'candidate_sha256',private.lf_sha256_jsonb_v1(old||delta),'material',old||delta,
        'effect_authority',false,'normative_pass',false);
    END $overlay$;
    """
    tests="""
    DO $test$
    DECLARE first0 jsonb; blocked0 jsonb; ord jsonb; sha text; claim0 jsonb; repeat0 jsonb; clean0 jsonb; out0 jsonb;
      wf constant text:='fixture/repo/.github/workflows/example.yml@refs/heads/main';
      old_sha text; overlay0 jsonb; negative0 jsonb;
    BEGIN
      first0:=pg_temp.a3_record('stage','{"value":"initial","candidate":{"existing":"preserved"}}',true);
      SELECT private.lf_sha256_jsonb_v1(evidence_payload) INTO old_sha
      FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-A3' AND step_id='stage';
      IF first0->>'outcome'<>'STEP_RECORDED' OR first0 ? 'd07_step_recovery' THEN RAISE EXCEPTION 'A3_CLEAN_SHADOW_TRIGGERED:%',first0; END IF;
      blocked0:=pg_temp.a3_record('local','{"value":"bad"}',false);
      ord:=blocked0#>'{d07_step_recovery,order}'; sha:=ord->>'source_d06_receipt_sha256';
      IF blocked0->>'outcome'<>'BLOCKED' OR ord->>'state' IS DISTINCT FROM 'OFFERED'
        OR ord#>>'{budget,attempts_used}' IS DISTINCT FROM '0' OR ord->'effect_authority' IS DISTINCT FROM 'false'::jsonb
      THEN RAISE EXCEPTION 'A3_D07_OFFER_MISSING:%',blocked0; END IF;
      IF EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id='ZZT-A3') THEN RAISE EXCEPTION 'A3_PREMATURE_QUEUE'; END IF;
      negative0:=pg_temp.a3_successor_overlay('ZZT-A3','local',sha,'stage',old_sha,'candidate','{"missing":"fixed"}');
      IF negative0->>'status' IS DISTINCT FROM 'BLOCKED' OR NOT (negative0->'failures' ? 'D07_EXACT_CLAIM_REQUIRED')
      THEN RAISE EXCEPTION 'A3_SUCCESSOR_NO_CLAIM:%',negative0; END IF;
      out0:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3','local',sha,'foreign/repo',wf);
      IF out0->>'outcome' IS DISTINCT FROM 'BLOCKED' THEN RAISE EXCEPTION 'A3_FOREIGN_CARRIER:%',out0; END IF;
      out0:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3','local',sha,'fixture/repo','wrong-workflow');
      IF out0->>'outcome' IS DISTINCT FROM 'BLOCKED' THEN RAISE EXCEPTION 'A3_FOREIGN_WORKFLOW:%',out0; END IF;
      UPDATE public.lf_operation_execution SET lease_owner='fixture-other',lease_expires_at=clock_timestamp()+interval '1 minute' WHERE execution_id='ZZT-A3';
      out0:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3','local',sha,'fixture/repo',wf);
      IF out0->>'code' IS DISTINCT FROM 'IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE' THEN RAISE EXCEPTION 'A3_LIVE_LEASE:%',out0; END IF;
      UPDATE public.lf_operation_execution SET lease_owner=NULL,lease_expires_at=NULL WHERE execution_id='ZZT-A3';
      claim0:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3','local',sha,'fixture/repo',wf);
      IF claim0->>'outcome' IS DISTINCT FROM 'CLAIMED' OR claim0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
        OR claim0->'allowed_paths' IS DISTINCT FROM '[]'::jsonb OR claim0#>>'{repair_order,budget,attempts_used}' IS DISTINCT FROM '1'
      THEN RAISE EXCEPTION 'A3_EXACT_CLAIM:%',claim0; END IF;
      repeat0:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3','local',sha,'fixture/repo',wf);
      IF repeat0 IS DISTINCT FROM claim0 THEN RAISE EXCEPTION 'A3_REPLAY_DRIFT:%',repeat0; END IF;
      
      negative0:=pg_temp.a3_successor_overlay('ZZT-A3','local',sha,'stage',repeat('0',64),'candidate','{"missing":"fixed"}');
      IF negative0->>'status' IS DISTINCT FROM 'BLOCKED' OR NOT (negative0->'failures' ? 'D07_PRODUCER_PIN_MISMATCH')
      THEN RAISE EXCEPTION 'A3_SUCCESSOR_STALE_PIN:%',negative0; END IF;
      negative0:=pg_temp.a3_successor_overlay('ZZT-A3','local',sha,'stage',old_sha,'candidate','{"existing":"wrong"}');
      IF negative0->>'status' IS DISTINCT FROM 'BLOCKED' OR NOT (negative0->'failures' ? 'D07_EXISTING_FIELD_REPLACEMENT_FORBIDDEN')
      THEN RAISE EXCEPTION 'A3_SUCCESSOR_REPLACEMENT:%',negative0; END IF;
      negative0:=pg_temp.a3_successor_overlay('ZZT-A3-PARENT','local',sha,'stage',old_sha,'candidate','{"missing":"fixed"}');
      IF negative0->>'status' IS DISTINCT FROM 'BLOCKED' OR NOT (negative0->'failures' ? 'D07_EXACT_CLAIM_REQUIRED')
      THEN RAISE EXCEPTION 'A3_SUCCESSOR_CROSSED:%',negative0; END IF;
      overlay0:=pg_temp.a3_successor_overlay('ZZT-A3','local',sha,'stage',old_sha,'candidate','{"missing":"fixed"}');
      IF overlay0->>'status' IS DISTINCT FROM 'CANDIDATE_ONLY'
          OR overlay0->'material' IS DISTINCT FROM '{"existing":"preserved","missing":"fixed"}'::jsonb
          OR overlay0->'normative_pass' IS DISTINCT FROM 'false'::jsonb
      THEN RAISE EXCEPTION 'A3_SUCCESSOR_OVERLAY:%',overlay0; END IF;
      -- Fixture's existing local mini-judge/recorder; not a production step-70 appraisal.
      clean0:=pg_temp.a3_record('local',jsonb_build_object('value','corrected','successor_candidate',overlay0),
        overlay0->>'candidate_sha256'=private.lf_sha256_jsonb_v1(overlay0->'material'));
      IF old_sha IS DISTINCT FROM (SELECT private.lf_sha256_jsonb_v1(evidence_payload)
          FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-A3' AND step_id='stage')
      THEN RAISE EXCEPTION 'A3_SUCCESSOR_ORIGINAL_MUTATED'; END IF;
      
      IF clean0->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR clean0#>>'{d07_step_recovery,order,state}' IS DISTINCT FROM 'STEP_REVALIDATED'
       OR clean0#>'{d07_step_recovery,order,budget}' IS DISTINCT FROM claim0#>'{repair_order,budget}'
       OR clean0#>'{d07_step_recovery,order,normative_pass}' IS DISTINCT FROM 'false'::jsonb
       OR NOT EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 q WHERE q.dispatch_id=(claim0->>'dispatch_id')::bigint AND q.status='DONE')
       OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id='ZZT-A3')
      THEN RAISE EXCEPTION 'A3_RETURN_NOT_ATTESTED:%',clean0; END IF;
      IF EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id='ZZT-A3'
        AND r.receipt_sha256<>private.lf_sha256_jsonb_v1(r.decision_material)) THEN RAISE EXCEPTION 'A3_RECEIPT_INTEGRITY'; END IF;
    END $test$;
    -- Exercise terminal failure and expiry through the same existing queue.
    INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,target_repo,status,manifest,created_by_execution_id,idempotency_key,request_sha256)
    SELECT id,e.operation_code,e.target_type,id,'fixture/a3/'||id,e.target_repo,'IN_PROGRESS',
      jsonb_set(e.manifest,'{profile_handoff,skill_run_id}',to_jsonb(id)),e.created_by_execution_id,id,e.request_sha256
    FROM public.lf_operation_execution e CROSS JOIN unnest(ARRAY['ZZT-A3-BUDGET','ZZT-A3-EXPIRE']) x(id) WHERE e.execution_id='ZZT-A3';
    INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,child_execution_id,status,output)
    SELECT e.execution_id,e.created_by_execution_id,e.execution_id,'COMPLETED',
     jsonb_build_object('escribe',false,'target_code',e.target_code,'target_path',e.target_path,'operacion_requerida',e.operation_code)
    FROM public.lf_operation_execution e WHERE e.execution_id IN ('ZZT-A3-BUDGET','ZZT-A3-EXPIRE');
    UPDATE plataforma.config_global SET config_value='1' WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS' AND value_status='REAL' AND value_type='INTEGER';
    DO $terminal$
    DECLARE r jsonb; c jsonb; t jsonb; sha text; deadline text;
      wf constant text:='fixture/repo/.github/workflows/example.yml@refs/heads/main';
    BEGIN
      PERFORM pg_temp.a3_record('stage','{"value":"initial"}',true,'ZZT-A3-BUDGET');
      r:=pg_temp.a3_record('local','{"value":"bad"}',false,'ZZT-A3-BUDGET');
      sha:=r#>>'{d07_step_recovery,order,source_d06_receipt_sha256}';
      c:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3-BUDGET','local',sha,'fixture/repo',wf);
      IF c->>'outcome' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'A3_BUDGET_FIRST_CLAIM:%',c; END IF;
      t:=pg_temp.a3_record('local','{"value":"bad again"}',false,'ZZT-A3-BUDGET');
      IF t#>>'{d07_step_recovery,order,state}' IS DISTINCT FROM 'BLOCKED'
       OR t#>>'{d07_step_recovery,order,code}' IS DISTINCT FROM 'TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED'
       OR t#>'{d07_step_recovery,order,budget}' IS DISTINCT FROM c#>'{repair_order,budget}'
       OR t#>>'{d07_step_recovery,order,deadline}' IS DISTINCT FROM c#>>'{repair_order,deadline}'
       OR (SELECT count(*) FROM private.lf_harness_dispatch_v1 WHERE execution_id='ZZT-A3-BUDGET')<>1
      THEN RAISE EXCEPTION 'A3_BUDGET_RESET:%',t; END IF;
      UPDATE private.lf_harness_deadline_policy_v1 SET max_idle=interval '1 millisecond' WHERE policy_code='HARNESS_DEFAULT';
      PERFORM pg_temp.a3_record('stage','{"value":"initial"}',true,'ZZT-A3-EXPIRE');
      r:=pg_temp.a3_record('local','{"value":"bad"}',false,'ZZT-A3-EXPIRE');
      IF r#>>'{d07_step_recovery,order,state}' IS DISTINCT FROM 'OFFERED' THEN RAISE EXCEPTION 'A3_EXPIRY_OFFER:%',r; END IF;
      deadline:=r#>>'{d07_step_recovery,order,deadline}';
      PERFORM pg_sleep(0.02);
      PERFORM public.lf_harness_dispatch_enqueue_v1(50);
      t:=private.lf_d07_recorded_step_latest_v1('ZZT-A3-EXPIRE','local');
      IF t#>>'{order,state}' IS DISTINCT FROM 'BLOCKED' OR t#>>'{order,code}' IS DISTINCT FROM 'TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED'
       OR t#>>'{order,deadline}' IS DISTINCT FROM deadline OR t#>>'{order,budget,attempts_used}' IS DISTINCT FROM '0'
       OR nullif(t#>>'{order,action}','') IS NULL
      THEN RAISE EXCEPTION 'A3_EXPIRY_NOT_DURABLE:%',t; END IF;
    END $terminal$;
    SELECT 'D07_A3_RECORDED_STEP_PG17_PASS 10/10 evidence_only=true normative_pass_not_fabricated=true budget_and_expiry=true successor_overlay_tested=true historical_producer_unchanged=true';
    """
    output=query("BEGIN;\n"+setup+tests+"\nROLLBACK;")
    assert "D07_A3_RECORDED_STEP_PG17_PASS" in output,output
    print(output.strip().splitlines()[-1],flush=True)
