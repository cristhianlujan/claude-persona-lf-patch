-- ISOLATED PG17 PROTOTYPE ONLY. Not a migration or a granted runtime RPC.
-- Existing graph + D06 receipts + same-step recorder/D07, without overwriting history.
CREATE FUNCTION pg_temp.succession(eid text, root_step text, rev text, cv int, dv int, proofs jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE e public.lf_operation_execution%ROWTYPE; s public.lf_operation_execution_steps%ROWTYPE;
 r private.lf_execution_transition_receipts_v1%ROWTYPE; item record; steps text[]; pending text[]; reachable text[]; errs text[]:='{}';
 old jsonb; code0 text; b text; count0 int; offer jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=eid FOR UPDATE;
 IF NOT FOUND OR e.status<>'IN_PROGRESS' OR (e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp())
  OR private.lf_d07_recorded_step_scope_v1(eid) IS NULL THEN
  RETURN jsonb_build_object('state','BLOCKED','failures',jsonb_build_array('EXECUTION_OR_CARRIER_UNAVAILABLE'));
 END IF;
 IF rev IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code) THEN
  RETURN jsonb_build_object('state','BLOCKED','failures',jsonb_build_array('REVISION_MISMATCH'));
 END IF;
 IF NOT EXISTS(SELECT 1 FROM private.lf_harness_step_edges_v1 x WHERE x.operation_code=e.operation_code AND x.dependency_version=dv)
 OR EXISTS(SELECT 1 FROM private.lf_harness_step_edges_v1 x WHERE x.operation_code=e.operation_code AND x.dependency_version=dv AND (x.input_kind='ALL_PRIOR' OR (x.input_kind='STEP' AND x.derivation NOT IN ('OBSERVED_CONSUMPTION','INFERRED_SEMANTIC')))) THEN
  RETURN jsonb_build_object('state','BLOCKED','failures',jsonb_build_array('DEPENDENCY_CLOSURE_UNATTESTED'));
 END IF;
 WITH RECURSIVE closure(step) AS (SELECT root_step UNION SELECT x.step_id FROM closure c JOIN private.lf_harness_step_edges_v1 x
 ON x.depends_on_step_id=c.step AND x.operation_code=e.operation_code AND x.dependency_version=dv
 AND x.input_kind='STEP' AND x.derivation IN ('OBSERVED_CONSUMPTION','INFERRED_SEMANTIC'))
 SELECT array_agg(c.step ORDER BY os.execution_order,os.step_order),
  array_agg(c.step ORDER BY os.execution_order,os.step_order) FILTER (WHERE es.step_id IS NOT NULL),
  coalesce(array_agg(c.step ORDER BY os.execution_order,os.step_order) FILTER (WHERE es.step_id IS NULL),'{}')
 INTO reachable,steps,pending FROM closure c
 LEFT JOIN public.lf_operation_steps os ON os.operation_code=e.operation_code AND os.step_id=c.step
 LEFT JOIN public.lf_operation_execution_steps es ON es.execution_id=eid AND es.step_id=c.step;
 -- Projected consumers with no materialized result stay pending. They cannot
 -- inherit a PASS or a fabricated rejection from the prior material.
 IF EXISTS(SELECT 1 FROM unnest(reachable) u(step) WHERE NOT EXISTS(
  SELECT 1 FROM public.lf_operation_steps os WHERE os.operation_code=e.operation_code AND os.step_id=u.step))
 OR steps IS NULL OR steps[1]<>root_step OR jsonb_typeof(proofs) IS DISTINCT FROM 'object'
 OR (SELECT count(*) FROM jsonb_object_keys(proofs))<>cardinality(steps) THEN
  RETURN jsonb_build_object('state','BLOCKED','failures',jsonb_build_array('EXACT_CLOSURE_PROOF_REQUIRED'));
 END IF;
 -- Preflight all rows before any projection mutation.
 FOREACH b IN ARRAY steps LOOP
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id=b FOR UPDATE;
  IF NOT FOUND OR NOT private.lf_step_is_clean_v1(e.operation_code,b,s.status) THEN
   errs:=array_append(errs,b||':CLEAN_PREDECESSOR_REQUIRED'); CONTINUE;
  END IF;
  IF NOT EXISTS(SELECT 1 FROM private.lf_harness_step_class_v1 c WHERE c.operation_code=e.operation_code AND c.step_id=b
     AND c.classification_version=cv AND c.classified_for_revision_sha256=rev AND c.effect_class IN ('COGNITIVE_RESULT','DETERMINISTIC_READ'))
   THEN errs:=array_append(errs,b||':NO_EFFECT_CLASS_REQUIRED'); END IF;
  SELECT * INTO r FROM private.lf_execution_transition_receipts_v1 z WHERE z.execution_id=eid AND z.step_id=b
    AND z.receipt_sha256=proofs->>b AND z.receipt_sha256=private.lf_sha256_jsonb_v1(z.decision_material)
    AND z.decision IN ('BLOCK','REPAIR') AND z.decision_material#>>'{recorder_observation,mode}' IN ('SHADOW','ENFORCED') AND NOT (z.decision_material ? 'd07_step_recovery')
    AND z.decision_material#>>'{recorder_observation,payload_sha256}'=private.lf_sha256_jsonb_v1(s.evidence_payload)
    AND z.decision_material->'effect_authority'='false'::jsonb;
  IF NOT FOUND OR r.seq IS DISTINCT FROM (SELECT max(z.seq) FROM private.lf_execution_transition_receipts_v1 z
       WHERE z.execution_id=eid AND z.step_id=b AND NOT (z.decision_material ? 'd07_step_recovery')) THEN
   errs:=array_append(errs,b||':D06_EXACT_REJECTION_REQUIRED');
  END IF;
 END LOOP;
 IF cardinality(errs)>0 THEN RETURN jsonb_build_object('state','BLOCKED','failures',to_jsonb(errs)); END IF;
 -- Only the rollback fixture projects a rejected current result. The full predecessor
 -- is retained in existing attempt_history and its hash; production authority is not granted.
 FOREACH b IN ARRAY steps LOOP
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id=b;
  SELECT * INTO r FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=eid AND step_id=b AND receipt_sha256=proofs->>b;
  SELECT blocked_result_value INTO STRICT code0 FROM public.lf_operation_step_judge_bindings
    WHERE operation_code=e.operation_code AND step_id=b AND status='ACTIVE_ENFORCEMENT';
  old:=to_jsonb(s);
  UPDATE public.lf_operation_execution_steps SET status=code0,
   evidence_payload=s.evidence_payload||jsonb_build_object('step_result',code0,'derived_result',code0,'mini_judge_result',code0,
    'attempt_history',coalesce(s.evidence_payload->'attempt_history','[]'::jsonb)||jsonb_build_array(jsonb_build_object(
     'at',clock_timestamp(),'outcome','BLOCKED','code',r.codes->>0,'evidence_ref',s.evidence_ref,
     'details',jsonb_build_object('source_d06_receipt_sha256',r.receipt_sha256,'predecessor_sha256',private.lf_sha256_jsonb_v1(old),
      'predecessor',old))))
   WHERE execution_id=eid AND step_id=b;
 END LOOP;
 offer:=public.lf_d07_recorded_step_recovery_v1(eid,root_step,proofs->>root_step);
 IF offer#>>'{order,state}' IS DISTINCT FROM 'OFFERED' THEN RAISE EXCEPTION 'SUCCESSION_D07_OFFER_NOT_ATTESTED:%',offer; END IF;
 RETURN jsonb_build_object('state','OFFERED','steps',to_jsonb(steps),'pending_successors',to_jsonb(pending),'offer',offer,'effect_authority',false);
END $f$;

-- Escalation disposition is demonstrated only after an authenticated exact claim
-- for the same execution, never by deleting or reopening a terminal dispatch.
CREATE FUNCTION pg_temp.reconcile_expired(eid text, stale_id bigint, escalation bigint, claim0 jsonb)
RETURNS boolean LANGUAGE plpgsql AS $f$
DECLARE oldq private.lf_harness_dispatch_v1%ROWTYPE; newq private.lf_harness_dispatch_v1%ROWTYPE;
 ex private.lf_harness_execution_escalation_v1%ROWTYPE; sc jsonb; ord jsonb;
BEGIN
 PERFORM 1 FROM public.lf_operation_execution WHERE execution_id=eid AND status='IN_PROGRESS' FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT * INTO oldq FROM private.lf_harness_dispatch_v1 WHERE execution_id=eid AND dispatch_id=stale_id;
 SELECT * INTO ex FROM private.lf_harness_execution_escalation_v1 WHERE execution_id=eid AND escalation_id=escalation FOR UPDATE;
 IF NOT FOUND OR ex.resolved_at IS NOT NULL OR ex.cause_code<>'DISPATCH_UNCLAIMED'
  OR oldq.status IS DISTINCT FROM 'SUPERSEDED' OR oldq.cursor_step IS DISTINCT FROM ex.cursor_step
  OR oldq.created_at::text IS DISTINCT FROM ((ex.condition->>'queued_since')::timestamptz)::text THEN RETURN false; END IF;
 IF claim0->>'outcome' IS DISTINCT FROM 'CLAIMED' OR claim0->>'execution_id' IS DISTINCT FROM eid
  OR claim0->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN RETURN false; END IF;
 SELECT * INTO newq FROM private.lf_harness_dispatch_v1 WHERE execution_id=eid AND dispatch_id=(claim0->>'dispatch_id')::bigint FOR UPDATE;
 sc:=private.lf_d07_recorded_step_scope_v1(eid);
 ord:=private.lf_d07_recorded_step_latest_v1(eid,newq.cursor_step)->'order';
 IF newq.status IS DISTINCT FROM 'CLAIMED' OR newq.claimed_by IS DISTINCT FROM sc->>'owner'
  OR newq.lane IS DISTINCT FROM oldq.lane OR newq.cursor_step IS DISTINCT FROM private.lf_execution_cursor_v1(eid)->>'next_step'
  OR ord->>'state' IS DISTINCT FROM 'DISPATCHED' OR ord->>'dispatch_id' IS DISTINCT FROM newq.dispatch_id::text
  OR ord IS DISTINCT FROM claim0->'repair_order' THEN RETURN false; END IF;
 UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=clock_timestamp(),resolved_by=newq.claimed_by,
  resolution_evidence=jsonb_build_object('predecessor_dispatch',oldq.dispatch_id,'successor_dispatch',newq.dispatch_id,
    'order',ord,'same_execution',eid,'effect_authority',false)
 WHERE escalation_id=escalation AND resolved_at IS NULL;
 RETURN FOUND;
END $f$;

DO $test$
DECLARE eid constant text:='ZZT-A3'; wf constant text:='fixture/repo/.github/workflows/example.yml@refs/heads/main';
 rev text; p jsonb:='{}'; r jsonb; c jsonb; b text; before0 jsonb; oldq bigint; esc bigint; qt timestamptz;
BEGIN
 UPDATE plataforma.config_global SET config_value='3' WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS' AND value_status='REAL' AND value_type='INTEGER';
 UPDATE private.lf_harness_deadline_policy_v1 SET max_idle=interval '10 minutes' WHERE policy_code='HARNESS_DEFAULT';
 -- Model recorded producers (50/60) and not-yet-executed consumers (70/80).
 -- The extra steps are declared only in this rollback fixture before the pin.
 INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,evidence_required,source_path,execution_order)
 VALUES('P4_FIXTURE',3,'semantic','PG17 pending consumer','fixture/a1',3),
       ('P4_FIXTURE',4,'deliver','PG17 pending consumer','fixture/a1',4);
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value)
 SELECT operation_code,step_order,step_id,'A1_JUDGE','STEP_CLEAN_PASS','BLOCKED','RETURN_TO_ROUTER'
 FROM public.lf_operation_steps WHERE operation_code='P4_FIXTURE' AND step_id IN ('semantic','deliver');
 PERFORM pg_temp.a3_record('stage','{"value":"obsolete"}',true);
 PERFORM pg_temp.a3_record('local','{"value":"dependent-obsolete"}',true);
 rev:=public.lf_operation_revision_sha256_v1('P4_FIXTURE');
 INSERT INTO private.lf_harness_step_class_v1(operation_code,classification_version,classified_for_revision_sha256,step_id,effect_class,destination_phase,facets,dependency_mode,never_reuse,rationale)
 SELECT 'P4_FIXTURE',999,rev,x,'COGNITIVE_RESULT','PRELIMINARY','[]','OBSERVED_CONSUMPTION',false,'rollback fixture'
 FROM unnest(ARRAY['stage','local']) x;
 INSERT INTO private.lf_harness_step_edges_v1(operation_code,dependency_version,step_id,input_kind,depends_on_step_id,derivation)
 VALUES('P4_FIXTURE',999,'local','STEP','stage','OBSERVED_CONSUMPTION'),
       ('P4_FIXTURE',999,'semantic','STEP','local','INFERRED_SEMANTIC'),
       ('P4_FIXTURE',999,'deliver','STEP','semantic','INFERRED_SEMANTIC');
 SELECT jsonb_object_agg(step_id,private.lf_sha256_jsonb_v1(to_jsonb(s))) INTO before0
 FROM public.lf_operation_execution_steps s WHERE execution_id=eid;
 r:=pg_temp.succession(eid,'stage',rev,999,999,'{}');
 ASSERT r->>'state'='BLOCKED';
 ASSERT before0=(SELECT jsonb_object_agg(step_id,private.lf_sha256_jsonb_v1(to_jsonb(s))) FROM public.lf_operation_execution_steps s WHERE execution_id=eid);
 -- Fixture deterministic rejection, not a judge invented for the actual profile.
 FOREACH b IN ARRAY ARRAY['stage','local'] LOOP
  SELECT evidence_payload INTO r FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id=b;
  ASSERT r->>'value' IN ('obsolete','dependent-obsolete');
  r:=public.lf_execution_transition_decide_v1(eid,b,'RETRY','{"mode":"SHADOW"}',
    jsonb_build_object('evidence_payload',r),'{}');
  ASSERT r->>'decision'='BLOCK' AND r#>>'{recorder_observation,mode}'='SHADOW',r::text;
  p:=p||jsonb_build_object(b,r->>'receipt_sha256');
 END LOOP;
 r:=pg_temp.succession(eid,'stage',rev,999,999,p||'{"semantic":"fabricated"}');
 ASSERT r->>'state'='BLOCKED' AND r->'failures' ? 'EXACT_CLOSURE_PROOF_REQUIRED',r::text;
 ASSERT before0=(SELECT jsonb_object_agg(step_id,private.lf_sha256_jsonb_v1(to_jsonb(s))) FROM public.lf_operation_execution_steps s WHERE execution_id=eid);
 r:=pg_temp.succession(eid,'stage',rev,999,999,p||'{"local":"wrong"}');
 ASSERT r->>'state'='BLOCKED' AND r->'failures' ? 'local:D06_EXACT_REJECTION_REQUIRED',r::text;
 ASSERT before0=(SELECT jsonb_object_agg(step_id,private.lf_sha256_jsonb_v1(to_jsonb(s))) FROM public.lf_operation_execution_steps s WHERE execution_id=eid);
 UPDATE private.lf_harness_step_class_v1 SET effect_class='EFFECT' WHERE operation_code='P4_FIXTURE' AND classification_version=999 AND step_id='local';
 r:=pg_temp.succession(eid,'stage',rev,999,999,p);
 ASSERT r->'failures' ? 'local:NO_EFFECT_CLASS_REQUIRED',r::text;
 UPDATE private.lf_harness_step_class_v1 SET effect_class='COGNITIVE_RESULT' WHERE operation_code='P4_FIXTURE' AND classification_version=999 AND step_id='local';
 r:=pg_temp.succession(eid,'stage',rev,999,999,p);
 ASSERT r->>'state'='OFFERED' AND r->'steps'='["stage","local"]'::jsonb
   AND r->'pending_successors'='["semantic","deliver"]'::jsonb,r::text;
 ASSERT private.lf_execution_cursor_v1(eid)->>'next_step'='stage';
 -- Expired ordinary dispatch: keep original terminal state. A new D07 claim, not
 -- just an offer, is what establishes recovery evidence.
 INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification,status,created_at,closed_at)
 VALUES(eid,'P4_FIXTURE','local','GPT_NATIVE','RESUME_SAME_EXECUTION','SUPERSEDED',clock_timestamp()-interval '3 hours',clock_timestamp())
 RETURNING dispatch_id,created_at INTO oldq,qt;
 INSERT INTO private.lf_harness_execution_escalation_v1(execution_id,cause_code,policy_code,operation_code,sweep_class,lane,cursor_step,observed,limit_value,condition)
 VALUES(eid,'DISPATCH_UNCLAIMED','HARNESS_DEFAULT','P4_FIXTURE','RESUME_SAME_EXECUTION','GPT_NATIVE','local','03:00:00','02:00:00',jsonb_build_object('queued_since',qt))
 RETURNING escalation_id INTO esc;
 ASSERT NOT pg_temp.reconcile_expired(eid,oldq,esc,'{}');
 c:=public.lf_d07_recorded_step_recovery_v1(eid,'stage',p->>'stage','fixture/repo',wf);
 ASSERT c->>'outcome'='CLAIMED',c::text;
 ASSERT pg_temp.reconcile_expired(eid,oldq,esc,c);
 ASSERT (SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=oldq)='SUPERSEDED';
 ASSERT (SELECT resolved_at IS NOT NULL FROM private.lf_harness_execution_escalation_v1 WHERE escalation_id=esc);
 r:=pg_temp.a3_record('stage','{"value":"corrected"}',true);
 ASSERT r#>>'{d07_step_recovery,order,state}'='STEP_REVALIDATED',r::text;
 ASSERT private.lf_execution_cursor_v1(eid)->>'next_step'='local';
 r:=public.lf_d07_recorded_step_recovery_v1(eid,'local',p->>'local');
 ASSERT r#>>'{order,state}'='OFFERED',r::text;
 c:=public.lf_d07_recorded_step_recovery_v1(eid,'local',p->>'local','fixture/repo',wf);
 ASSERT c->>'outcome'='CLAIMED' AND c#>>'{repair_order,budget,attempts_used}'='2',c::text;
 r:=pg_temp.a3_record('local','{"value":"dependent-corrected"}',true);
 ASSERT r#>>'{d07_step_recovery,order,state}'='STEP_REVALIDATED',r::text;
 ASSERT private.lf_execution_cursor_v1(eid)->>'next_step'='semantic';
 ASSERT NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=eid AND step_id IN ('semantic','deliver'));
 ASSERT NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s WHERE execution_id=eid AND
   (s.evidence_payload#>>'{attempt_history,0,details,predecessor_sha256}' IS DISTINCT FROM before0->>s.step_id OR
    private.lf_sha256_jsonb_v1(s.evidence_payload#>'{attempt_history,0,details,predecessor}') IS DISTINCT FROM before0->>s.step_id));
 ASSERT NOT EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 x WHERE execution_id=eid AND x.receipt_sha256<>private.lf_sha256_jsonb_v1(x.decision_material));
END $test$;
SELECT 'D07_EVIDENCE_SUCCESSION_PG17 PASS same_execution=true descendant_revalidated=true pending_successors_preserved=true history_preserved=true escalation_fixture=true rollback=true';
