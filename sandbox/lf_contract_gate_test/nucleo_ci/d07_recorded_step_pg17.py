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

    -- Reconciliation is deliberately limited to an alert whose exact cursor
    -- has actually progressed by the existing recorder, not a retry request.
    -- Fixture role only: production authorization remains the existing carrier.
    CREATE FUNCTION pg_temp.a3_reconcile_progress(eid text, aid bigint, did bigint, actor text)
    RETURNS jsonb LANGUAGE plpgsql AS $reconcile$
    DECLARE e public.lf_operation_execution%ROWTYPE;
      a private.lf_harness_execution_escalation_v1%ROWTYPE;
      d private.lf_harness_dispatch_v1%ROWTYPE;
      p public.lf_operation_execution_steps%ROWTYPE;
      r private.lf_execution_transition_receipts_v1%ROWTYPE;
      failures jsonb:='[]'::jsonb; proof jsonb; cur text;
    BEGIN
      SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=eid FOR UPDATE;
      SELECT * INTO a FROM private.lf_harness_execution_escalation_v1 WHERE escalation_id=aid AND execution_id=eid FOR UPDATE;
      SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=did AND execution_id=eid FOR UPDATE;
      SELECT * INTO p FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id=a.cursor_step;
      SELECT * INTO r FROM private.lf_execution_transition_receipts_v1
       WHERE execution_id=eid AND step_id=a.cursor_step AND recorded_at>=a.escalated_at
         AND decision_material ? 'recorder_observation'
         AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material)
       ORDER BY seq DESC LIMIT 1;
      cur:=private.lf_execution_cursor_v1(eid)->>'next_step';
      IF e.execution_id IS NULL OR e.status IS DISTINCT FROM 'IN_PROGRESS'
       OR e.created_by_execution_id IS DISTINCT FROM actor OR actor IS NULL
       OR e.lease_owner IS NOT NULL OR e.lease_expires_at IS NOT NULL
       OR EXISTS(SELECT 1 FROM private.lf_harness_execution_deprecation_v1 WHERE execution_id=eid)
      THEN failures:=failures||jsonb_build_array('RECONCILE_ACTIVE_OWNER_REQUIRED'); END IF;
      IF a.escalation_id IS NULL OR a.cause_code IS DISTINCT FROM 'DISPATCH_UNCLAIMED'
       OR a.operation_code IS DISTINCT FROM e.operation_code
       OR d.dispatch_id IS NULL OR d.operation_code IS DISTINCT FROM a.operation_code
       OR d.cursor_step IS DISTINCT FROM a.cursor_step OR d.lane IS DISTINCT FROM a.lane
       OR d.status IS DISTINCT FROM 'SUPERSEDED' OR d.closed_at IS NULL
       OR d.created_at IS DISTINCT FROM (a.condition->>'queued_since')::timestamptz
       OR EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 x
         WHERE x.execution_id=eid AND x.status IN ('QUEUED','CLAIMED'))
      THEN failures:=failures||jsonb_build_array('RECONCILE_EXACT_EXPIRED_DISPATCH_REQUIRED'); END IF;
      IF p.step_id IS NULL OR p.observed_at<a.escalated_at OR coalesce(cur,'')=a.cursor_step
       OR r.seq IS NULL OR NOT coalesce((
           (r.decision_material#>>'{recorder_observation,mode}'='SHADOW'
             AND r.decision_material#>'{recorder_observation,applied}'='false'::jsonb)
           OR (r.decision_material#>>'{recorder_observation,mode}'='ENFORCED'
             AND r.decision_material#>'{recorder_observation,applied}'='true'::jsonb
             AND r.decision NOT IN ('BLOCK','REPAIR'))),false)
       OR p.evidence_payload#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb
       OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings j
          WHERE j.operation_code=e.operation_code AND j.step_id=p.step_id
            AND j.step_order=p.step_order AND j.clean_result_value=p.status
            AND j.judge_code=p.evidence_payload->>'derived_by_judge' AND j.status='ACTIVE_ENFORCEMENT')
      THEN failures:=failures||jsonb_build_array('RECONCILE_ACCEPTED_PROGRESS_REQUIRED'); END IF;
      IF failures<>'[]'::jsonb THEN RETURN jsonb_build_object('status','BLOCKED','failures',failures,'effect_authority',false); END IF;
      proof:=jsonb_build_object('execution_id',eid,'escalation_id',aid,'dispatch_id',did,'cursor_before',a.cursor_step,
        'cursor_after',cur,'step_receipt_sha256',r.receipt_sha256,'step_evidence_sha256',private.lf_sha256_jsonb_v1(p.evidence_payload),
        'actor_execution_id',actor,'recorder_mode',r.decision_material#>>'{recorder_observation,mode}',
        'observed_decision',r.decision,'normative_pass',false,'effect_authority',false);
      IF a.resolved_at IS NOT NULL THEN
        IF a.resolution_evidence=proof AND a.resolved_by=actor THEN
          RETURN jsonb_build_object('status','RECONCILED','proof',proof,'idempotent',true,'effect_authority',false);
        END IF;
        RETURN jsonb_build_object('status','BLOCKED','failures',jsonb_build_array('RECONCILE_EXISTING_DISPOSITION_MISMATCH'),'effect_authority',false);
      END IF;
      UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=clock_timestamp(),resolved_by=actor,resolution_evidence=proof
       WHERE escalation_id=aid AND execution_id=eid AND resolved_at IS NULL;
      RETURN jsonb_build_object('status','RECONCILED','proof',proof,'idempotent',false,'effect_authority',false);
    END $reconcile$;
    INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,target_repo,status,manifest,created_by_execution_id,idempotency_key,request_sha256)
    SELECT 'ZZT-A3-RECONCILE',operation_code,target_type,'ZZT-A3-RECONCILE','fixture/a3/reconcile',target_repo,'IN_PROGRESS',
      jsonb_set(manifest,'{profile_handoff,skill_run_id}','"ZZT-A3-RECONCILE"'),created_by_execution_id,'ZZT-A3-RECONCILE',request_sha256
    FROM public.lf_operation_execution WHERE execution_id='ZZT-A3';
    INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,child_execution_id,status,output)
    VALUES('ZZT-A3-RECONCILE','ZZT-A3-PARENT','ZZT-A3-RECONCILE','COMPLETED',
       '{"escribe":false,"target_code":"ZZT-A3-RECONCILE","target_path":"fixture/a3/reconcile","operacion_requerida":"P4_FIXTURE"}');
    DO $reconcile_cases$
    DECLARE aid bigint; did bigint; qtime timestamptz:=transaction_timestamp()-interval '3 hours';
      r jsonb; oldd jsonb; oldp jsonb; olde jsonb; eid constant text:='ZZT-A3-RECONCILE';
    BEGIN
      INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification,status,created_at,closed_at)
      VALUES(eid,'P4_FIXTURE','stage','GPT_NATIVE','RESUME_SAME_EXECUTION','SUPERSEDED',qtime,transaction_timestamp()-interval '1 minute')
      RETURNING dispatch_id INTO did;
      INSERT INTO private.lf_harness_execution_escalation_v1(execution_id,cause_code,policy_code,operation_code,sweep_class,lane,cursor_step,observed,limit_value,condition,escalated_at)
      VALUES(eid,'DISPATCH_UNCLAIMED','HARNESS_DEFAULT','P4_FIXTURE','RESUME_SAME_EXECUTION','GPT_NATIVE','stage',
          interval '3 hours',interval '2 hours',jsonb_build_object('queued_since',qtime),transaction_timestamp()-interval '1 minute')
      RETURNING escalation_id INTO aid;
      SELECT to_jsonb(d) INTO oldd FROM private.lf_harness_dispatch_v1 d WHERE dispatch_id=did;
      r:=pg_temp.a3_reconcile_progress(eid,aid,did,'ZZT-A3-PARENT');
      ASSERT r->>'status'='BLOCKED' AND r->'failures' ? 'RECONCILE_ACCEPTED_PROGRESS_REQUIRED',r::text;
      r:=pg_temp.a3_record('stage','{"value":"accepted after escalation"}',true,eid);
      ASSERT r->>'outcome'='STEP_RECORDED',r::text;
      ASSERT private.lf_execution_cursor_v1(eid)->>'next_step'='local','RECONCILE_EXPECTED_ACTIVE_CURSOR';
      SELECT to_jsonb(p) INTO oldp FROM public.lf_operation_execution_steps p WHERE execution_id=eid AND step_id='stage';
      SELECT to_jsonb(e) INTO olde FROM public.lf_operation_execution e WHERE execution_id=eid;
      r:=pg_temp.a3_reconcile_progress(eid,aid,did,'wrong-owner');
      ASSERT r->>'status'='BLOCKED' AND r->'failures' ? 'RECONCILE_ACTIVE_OWNER_REQUIRED',r::text;
      r:=pg_temp.a3_reconcile_progress(eid,aid,did+999999,'ZZT-A3-PARENT');
      ASSERT r->>'status'='BLOCKED' AND r->'failures' ? 'RECONCILE_EXACT_EXPIRED_DISPATCH_REQUIRED',r::text;
      ASSERT (SELECT resolved_at IS NULL FROM private.lf_harness_execution_escalation_v1 WHERE escalation_id=aid);
      r:=pg_temp.a3_reconcile_progress(eid,aid,did,'ZZT-A3-PARENT');
      ASSERT r->>'status'='RECONCILED' AND r->'effect_authority'='false'::jsonb,r::text;
      ASSERT (SELECT resolved_at IS NOT NULL AND resolution_evidence=r->'proof'
        FROM private.lf_harness_execution_escalation_v1 WHERE escalation_id=aid),r::text;
      r:=pg_temp.a3_reconcile_progress(eid,aid,did,'ZZT-A3-PARENT');
      ASSERT r->>'status'='RECONCILED' AND r->'idempotent'='true'::jsonb,r::text;
      ASSERT oldd=(SELECT to_jsonb(d) FROM private.lf_harness_dispatch_v1 d WHERE dispatch_id=did);
      ASSERT oldp=(SELECT to_jsonb(p) FROM public.lf_operation_execution_steps p WHERE execution_id=eid AND step_id='stage');
      ASSERT olde=(SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id=eid);
      ASSERT private.lf_execution_cursor_v1(eid)->>'next_step'='local';
    END $reconcile_cases$;
    SELECT 'D07_A3_RECORDED_STEP_PG17_PASS 10/10 evidence_only=true normative_pass_not_fabricated=true budget_and_expiry=true successor_overlay_tested=true historical_producer_unchanged=true active_escalation_reconciled_only_after_real_progress=true';
    """
    output=query("BEGIN;\n"+setup+tests+"\nROLLBACK;")
    assert "D07_A3_RECORDED_STEP_PG17_PASS" in output,output
    print(output.strip().splitlines()[-1],flush=True)

    # Exercise the native semantic bridge itself, against the real core,
    # D06 observation and A3 carrier. The catalog/inputs are disposable
    # projections; no operational run, pin or profile is mutated.
    profile_bridge(root, query, setup)


def profile_bridge(root, query, setup):
    import re
    mig=root/"supabase/migrations"
    judge,=mig.glob("*_lf_profile_same_context_judge_v1.sql")
    base,=mig.glob("20260921062500_*.sql")
    def function(source, name):
        pattern=rf"(?is)CREATE (?:OR REPLACE )?FUNCTION public[.]{name}[(].*?AS (\$\w*\$).*?\1;"
        match=re.search(pattern,source)
        assert match is not None,name
        return match.group()
    # Same published verifier and trust validators, not an alternative judge.
    sources=base.read_text(),judge.read_text()
    names=("lf_profile_execution_trust_validation_v1","lf_profile_execution_trust_validation_v2",
           "lf_profile_step70_clean_eval_context_verify_v1","lf_profile_native_bridge_record_semantic_v1")
    functions="\n".join(function(sources[0 if i==0 else 1],name) for i,name in enumerate(names))
    family,=mig.glob("*_lf_input_family_inheritance_reference_v1.sql")
    functions+="\n"+function(family.read_text(),"lf_input_family_semantic_transfer_eval_for_run_v1")
    auto_train,=mig.glob("20261118214500_*.sql")
    functions+="\n"+function(auto_train.read_text(),"lf_ig_step70_functional_train_auto_v1")
    j18,=mig.glob("20261207131000_*.sql")
    functions+="\n"+function(j18.read_text(),"lf_j18_scope_requested_v1")
    # Resolve the existing public wrapper from repository history. Reject
    # source drift rather than building a replacement recorder.
    wrappers=[]
    for path in sorted(mig.glob("*.sql")):
        material=path.read_text()
        if "lf_record_profile_execution_step_v1(" not in material or "lf_record_operation_step_core_v1(" not in material:
            continue
        try:
            wrapper=function(material,"lf_record_profile_execution_step_v1")
        except AssertionError:
            continue
        if "lf_record_operation_step_core_v1(" in wrapper and "lf_profile_execution_trust_validation_v2(" in wrapper:
            wrappers.append(wrapper)
    assert wrappers,"PROFILE_BRIDGE_EXISTING_RECORDER_SOURCE_MISSING"
    fixture=r"""
    -- Same projected receipt ledger used by profile_judge_pg17.sql.
    CREATE TABLE IF NOT EXISTS public.lf_ig_native_chat_receipt_v1(execution_id text,seq int);
    CREATE TABLE IF NOT EXISTS public.lf_ig_functional_train_evidence_v1(id text);
    INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,applies_to_asset_type,lifecycle_state_code)
     VALUES('EJECUCION_PERFIL_LF','v0.1','PRODUCCION_CONTROLADA_READ_ONLY','Supabase/LF_OPERATION_GOVERNANCE','PERFIL','OP_OPERATIONAL');
    INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,evidence_required,source_path,execution_order)
     SELECT 'EJECUCION_PERFIL_LF',n,s,'fixture','fixture/profile',n FROM (VALUES(0,'init_execution'),(10,'router'),(20,'profile_resolve'),(30,'profile_source_read'),
       (40,'input_validate'),(45,'context_admission'),(47,'research_baseline_freeze'),(50,'execute_profile'),
       (60,'output_validate'),(70,'semantic_judge'),(80,'report_output')) v(n,s);
    INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,pass_if,fail_if,result_values,status)
     VALUES('EJECUCION_PERFIL_LF','JUDGE-EJECUCION-PERFIL-LF-v0.1','fixture/profile','[]','[]',
     '["STEP_PASS_WITH_EVIDENCE","BLOCKED_STEP_NOT_CLEAN","RETURN_TO_ROUTER"]','ACTIVE_ENFORCEMENT');
    INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value,required_evidence_keys)
     SELECT operation_code,step_order,step_id,'JUDGE-EJECUCION-PERFIL-LF-v0.1','STEP_PASS_WITH_EVIDENCE','BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER',
     CASE WHEN step_id='semantic_judge' THEN '["semantic_judge_result","unsupported_claims"]'::jsonb ELSE '[]'::jsonb END
     FROM public.lf_operation_steps WHERE operation_code='EJECUCION_PERFIL_LF';
    INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,blocking_code,mini_judge_code,status,next_if_pass)
     VALUES('EJECUCION_PERFIL_LF','semantic_judge',70,70,'CONTRACT-EJECUCION-PERFIL-LF-v0.1','Validar soporte semántico.',
     'BLOCKED_EJECUCION_PERFIL_LF_SEMANTIC_JUDGE_NOT_CLEAN','JUDGE-EJECUCION-PERFIL-LF-v0.1','ACTIVE_ENFORCEMENT','report_output'),
     ('EJECUCION_PERFIL_LF','report_output',80,80,'CONTRACT-EJECUCION-PERFIL-LF-v0.1','Reportar resultado verificado.',
     'BLOCKED_EJECUCION_PERFIL_LF_REPORT_OUTPUT_NOT_CLEAN','JUDGE-EJECUCION-PERFIL-LF-v0.1','ACTIVE_ENFORCEMENT',NULL);
    INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_path,target_repo,status,manifest,created_by_execution_id,idempotency_key,request_sha256)
     SELECT 'ZZT-A3-PROFILE','EJECUCION_PERFIL_LF','PERFIL','FIXTURE-PROFILE','fixture/profile',target_repo,'IN_PROGRESS',
      jsonb_set(manifest,'{profile_handoff,skill_run_id}','"A3-PROFILE"')||
      '{"executor_mode":"GPT_NATIVE","executor_provider":"OPENAI_CHATGPT_NATIVE"}'::jsonb,
      created_by_execution_id,'ZZT-A3-PROFILE',request_sha256 FROM public.lf_operation_execution WHERE execution_id='ZZT-A3';
    INSERT INTO public.lf_skill_invocation_v1(skill_run_id,parent_execution_id,child_execution_id,status,output)
     VALUES('A3-PROFILE','ZZT-A3-PARENT','ZZT-A3-PROFILE','COMPLETED',
      '{"escribe":false,"target_code":"FIXTURE-PROFILE","target_path":"fixture/profile","operacion_requerida":"EJECUCION_PERFIL_LF"}');
    INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,created_by_execution_id)
     SELECT 'ZZT-A3-PROFILE',n,s,'STEP_PASS_WITH_EVIDENCE','fixture/'||s,p,'ZZT-A3-PARENT'
     FROM (VALUES(0,'init_execution','{}'::jsonb),(10,'router','{}'::jsonb),
     (20,'profile_resolve','{}'::jsonb),(30,'profile_source_read','{}'::jsonb),
     (45,'context_admission','{}'::jsonb),(47,'research_baseline_freeze','{}'::jsonb),
     (40,'input_validate',jsonb_build_object('scope_authority_packet_sha256','sha256:'||repeat('b',64))),
     (50,'execute_profile',jsonb_build_object('raw_output_sha256',repeat('a',64),'candidate_digest','sha256:'||repeat('a',64))),
     (60,'output_validate','{"deterministic_validation":{"status":"PASS"}}'::jsonb)) v(n,s,p);
    CREATE TEMP TABLE bridge_before AS SELECT step_id,evidence_ref,evidence_payload,status FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-A3-PROFILE';
    CREATE TEMP TABLE bridge_input AS SELECT jsonb_build_object('review_mode','CURRENT_CONTEXT_REVIEW',
      'verdict','PASS_REVIEWED_CURRENT_CONTEXT','status','PASS','validator_status','PASS',
      'candidate_sha256',repeat('c',64),'scope_packet_sha256',repeat('b',64)) AS review;
    DO $original$ DECLARE r jsonb; BEGIN
      r:=public.lf_profile_native_bridge_record_semantic_v1('ZZT-A3-PROFILE',(SELECT review FROM bridge_input),'fixture/review','ZZT-A3-PARENT');
      ASSERT r->>'blocking_code'='LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT',r::text;
      ASSERT NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-A3-PROFILE' AND step_id='semantic_judge');
    END $original$;
    """
    # Same exact receiver, with one failure branch changed. The server's
    # rejected verification becomes a non-effect canonical recorder input.
    patch=r"""
    DO $patch$
    DECLARE src text; old0 text:=$old$      RETURN v_verified_native||jsonb_build_object('action','Recover steps 40/50/60 and the bound V3 procedure receipt for this run.');$old$;
    new0 text:=$new$
      SELECT status INTO v_existing FROM public.lf_operation_execution_steps
       WHERE execution_id=p_execution_id AND step_id='semantic_judge';
      IF (v_existing IS NULL OR v_existing IN ('BLOCKED_STEP_NOT_CLEAN','RETURN_TO_ROUTER'))
         AND private.lf_execution_cursor_v1(p_execution_id)->>'next_step'='semantic_judge' THEN
        v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
        v_step:=public.lf_record_profile_execution_step_v1(p_execution_id,'semantic_judge',p_evidence_ref,
          jsonb_build_object('semantic_judge_result',jsonb_build_object(
             'status','BLOCKED','validator_status','BLOCKED','review_mode','CURRENT_CONTEXT_REVIEW',
             'blocking_code',v_verified_native->>'blocking_code'),
             'submitted_semantic_review',p_semantic_judge_result,'semantic_precheck',v_verified_native-'effect_authority',
             'semantic_review_receipt_ref',p_evidence_ref,'unsupported_claims','[]'::jsonb,
             'judge_mode','SAME_CONTEXT_NON_INDEPENDENT','effect_authority',false),v_actor);
      END IF;
      RETURN v_verified_native||jsonb_build_object('effect_authority',false,
          'recorder_result',v_step,'action','Recover the same step and original D07 order; preserve the accepted producer.');
$new$;
    BEGIN
      SELECT pg_get_functiondef('public.lf_profile_native_bridge_record_semantic_v1(text,jsonb,text,text)'::regprocedure) INTO src;
      ASSERT (length(src)-length(replace(src,old0,'')))/length(old0)=1,'PROFILE_BRIDGE_PREDECESSOR_DRIFT';
      EXECUTE replace(src,old0,new0);
    END $patch$;
    """
    cases=r"""
    DO $bridge$
    DECLARE r jsonb; ord jsonb; claim0 jsonb; cnt int;
    BEGIN
      r:=public.lf_profile_native_bridge_record_semantic_v1('ZZT-A3-PROFILE',(SELECT review FROM bridge_input),'fixture/review','ZZT-A3-PARENT');
      ASSERT r->>'blocking_code'='LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT' AND r->'effect_authority'='false'::jsonb,r::text;
      ASSERT r#>>'{recorder_result,status}'='BLOCKED_STEP_NOT_CLEAN',r::text;
      ASSERT (SELECT evidence_payload#>>'{semantic_precheck,blocking_code}' FROM public.lf_operation_execution_steps
        WHERE execution_id='ZZT-A3-PROFILE' AND step_id='semantic_judge')='LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT',r::text;
      ord:=r#>'{recorder_result,d07_step_recovery,order}';
      ASSERT ord->>'state'='OFFERED' AND ord->'effect_authority'='false'::jsonb,r::text;
      claim0:=public.lf_d07_recorded_step_recovery_v1('ZZT-A3-PROFILE','semantic_judge',ord->>'source_d06_receipt_sha256',
           'fixture/repo','fixture/repo/.github/workflows/example.yml@refs/heads/main');
      ASSERT claim0->>'outcome'='CLAIMED' AND claim0#>>'{repair_order,budget,attempts_used}'='1',claim0::text;
      ASSERT NOT EXISTS(SELECT 1 FROM bridge_before b JOIN public.lf_operation_execution_steps s USING(step_id)
        WHERE s.execution_id='ZZT-A3-PROFILE' AND (s.evidence_payload,s.evidence_ref,s.status) IS DISTINCT FROM (b.evidence_payload,b.evidence_ref,b.status)),r::text;
      SELECT count(*) INTO cnt FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-A3-PROFILE';
      ASSERT cnt=10 AND private.lf_execution_cursor_v1('ZZT-A3-PROFILE')->>'next_step'='semantic_judge',r::text;
      r:=public.lf_profile_native_bridge_record_semantic_v1('ZZT-A3-PARENT',(SELECT review FROM bridge_input),'fixture/review','ZZT-A3-PARENT');
      ASSERT r->>'blocking_code'='BLOCK_PROFILE_NATIVE_SEMANTIC_EXECUTION_INVALID',r::text;
    END $bridge$;
    -- Synthetic review follows the SAME_CONTEXT V3 evidence shape already
    -- exercised by profile_judge_pg17.sql; no claim of business evaluation.
    -- The original 40/50/60 evidence and D07 source receipt remain immutable.
    DO $retry$
    DECLARE v jsonb; j jsonb; review jsonb; r jsonb; order0 jsonb; retry0 jsonb;
    BEGIN
      order0:=private.lf_d07_recorded_step_latest_v1('ZZT-A3-PROFILE','semantic_judge')->'order';
      ASSERT order0->>'state'='DISPATCHED',order0::text;
      v:=jsonb_build_object('review_mode','CURRENT_CONTEXT_REVIEW','verdict','PASS_REVIEWED_CURRENT_CONTEXT',
       'candidate_sha256',repeat('a',64),'scope_packet_sha256',repeat('b',64),'reviewer_is_producer',true,
       'producer_independence_proven',false,'model_call_count',0,'blocking_codes','[]'::jsonb,'unsupported_claims','[]'::jsonb);
      j:=v||jsonb_build_object('source_refs',jsonb_build_array('fixture'),'resolved_context_refs',jsonb_build_array('fixture'),
       'router_direct_consistency','NOT_TESTED','counterfactual_result','PASS','decision_checks',
       (SELECT jsonb_object_agg(k,jsonb_build_object('result',true)) FROM unnest(string_to_array(
        'context_resolution_valid evidence_supported decision_resolves_objective authority_resolution_valid constraints_preserved claims_authorized materiality_handled_correctly tradeoff_defensible acceptance_detects_wrong_implementation handoff_implementation_ready counterfactual_trajectory',' ')) k)
        ||'{"router_direct_consistency":{"result":"not_applicable","applicability":"ROUTER_ONLY"}}'::jsonb);
      review:=v||jsonb_build_object('status','PASS','validator_status','PASS','judge_v3_evidence',j,'result',v);
      r:=public.lf_profile_native_bridge_record_semantic_v1('ZZT-A3-PROFILE',review,'fixture/review-corrected','ZZT-A3-PARENT');
      ASSERT r->>'status'='SEMANTIC_JUDGE_RECORDED' AND r->>'next_step'='report_output',r::text;
      retry0:=private.lf_d07_recorded_step_latest_v1('ZZT-A3-PROFILE','semantic_judge')->'order';
      ASSERT retry0->>'state'='STEP_REVALIDATED' AND retry0->>'source_d06_receipt_sha256'=order0->>'source_d06_receipt_sha256'
        AND retry0->'budget'=order0->'budget',retry0::text;
      ASSERT EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id='ZZT-A3-PROFILE'
        AND dispatch_id=(order0->>'dispatch_id')::bigint AND status='DONE'),retry0::text;
      ASSERT NOT EXISTS(SELECT 1 FROM bridge_before b JOIN public.lf_operation_execution_steps s USING(step_id)
        WHERE s.execution_id='ZZT-A3-PROFILE' AND (s.evidence_payload,s.evidence_ref,s.status) IS DISTINCT FROM (b.evidence_payload,b.evidence_ref,b.status)),'producer changed';
      r:=public.lf_record_profile_execution_step_v1('ZZT-A3-PROFILE','report_output','fixture/report',
        jsonb_build_object('result','PASS_REVIEWED_CURRENT_CONTEXT','profile_code','FIXTURE-PROFILE',
         'execution_id','ZZT-A3-PROFILE','no_write_performed',true,'candidate_sha256',repeat('a',64),
         'scope_packet_sha256',repeat('b',64)),'ZZT-A3-PARENT');
      ASSERT r->>'status'='STEP_PASS_WITH_EVIDENCE',r::text;
      ASSERT (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-A3-PROFILE'
        AND status='STEP_PASS_WITH_EVIDENCE')=11,r::text;
    END $retry$;
    SELECT 'PROFILE_BRIDGE_D07_REJECTION_PG17_PASS exact_bridge=true recorder=true claim=true revalidated=true report_80=true rollback=true no_effect=true synthetic_review=true';
    """
    output=query("BEGIN;\n"+setup+"\nSET LOCAL check_function_bodies=off;\n"+functions+"\n"+wrappers[-1]+"\n"+fixture+patch+cases+"\nROLLBACK;")
    assert "PROFILE_BRIDGE_D07_REJECTION_PG17_PASS" in output,output
    print(output.strip().splitlines()[-1],flush=True)
