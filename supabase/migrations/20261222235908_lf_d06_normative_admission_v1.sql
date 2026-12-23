BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
 IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a' THEN RAISE EXCEPTION 'Review current EKB writer and rebase before applying'; END IF;
END $guard$;
-- D06. Only first admission, after reference capture and before the immutable pins.
DO $admission$
DECLARE
 f regprocedure:='public.lf_execution_admit_v1(text,jsonb)'::regprocedure;
 original text; body0 text; patched text;
 marker constant text:=' INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES';
 addition constant text:=$insert$
 -- R1. Authority comes from the active contract and the two dispatch receipts.
 IF NOT adopted AND normative_snapshot->>'state'='CAPTURED_REFERENCES' THEN
  DECLARE
   lc jsonb; cap text; orch text; plan0 text; ledger text;
   child text; kind0 text; sha0 text; receipt0 uuid; result0 jsonb;
   bindings jsonb:='{}'::jsonb;
  BEGIN
   SELECT CASE WHEN count(*)=1 THEN jsonb_agg(c.allowed->'lifecycle')->0 END INTO lc
   FROM public.lf_operation_contracts c
   WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
     AND c.contract_sha ~ '^[0-9a-f]{64}$' AND jsonb_typeof(c.allowed->'lifecycle')='object';
   cap:=nullif(btrim(lc#>>'{normative_binding,producer_capability}'),'');
   IF cap IS NOT NULL AND cap<>'EVIDENCE_LEDGER' AND lc->>'domain'='plataforma'
    AND (SELECT count(*)>0 AND count(*)=count(DISTINCT (ev->>'step_id',ev->>'harness_action'))
      AND bool_and(coalesce(jsonb_typeof(ev->'normative_outputs')='array'
      AND (normative_snapshot->'scopes') ? private.lf_step_stage_v1(e.operation_code,ev->>'step_id')
      AND cs->>(ev->>'step_id')=ev->>'step_contract_sha256'
      AND ev->>'producer_definition_sha256' ~ '^[0-9a-f]{64}$'
      AND ev->>'event_contract_sha256' ~ '^[0-9a-f]{64}$'
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(ev->'normative_outputs')='array'
        THEN ev->'normative_outputs' ELSE '[]'::jsonb END) o
        WHERE nullif(btrim(o->>'output_code'),'') IS NULL OR jsonb_typeof(o->'fact_resolver_refs') IS DISTINCT FROM 'object'
          OR o->'fact_resolver_refs'='{}'::jsonb OR NOT EXISTS (SELECT 1 FROM private.lf_evidence_resolver_registry_v1 ar
            WHERE ar.active AND ar.trust_level='TRUSTED_PROVIDER_BOUND' AND ar.resolver_id=o->>'resolver_id')),false))
      FROM jsonb_array_elements(lc->'events') ev WHERE ev->>'harness_action' IN ('PRODUCE','COMPLETE')
       AND ev->'normative_outputs'<>'[]'::jsonb)
   THEN
    orch:=e.manifest->>'orchestrator_execution_id';
    plan0:=e.manifest->>'plan_digest';
    IF e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.manifest->>'capability_code' IS DISTINCT FROM cap
       OR nullif(btrim(orch),'') IS NULL OR orch=p_execution_id OR coalesce(plan0,'') !~ '^[0-9a-f]{64}$' THEN
     RAISE EXCEPTION 'D06_PRODUCER_CONTEXT_MISSING' USING HINT='Reserve the producer with its authorized orchestrator, capability and plan before admission.';
    END IF;
    SELECT CASE WHEN count(*)=1 THEN min(d.consumer_execution_id) END INTO ledger
    FROM private.lf_orchestrator_dispatch_receipts_v1 d
    WHERE d.orchestrator_execution_id=orch AND d.plan_digest=plan0
     AND d.capability_code='EVIDENCE_LEDGER' AND d.dispatch_scope->>'producer_execution_id'=p_execution_id AND d.dispatch_scope->>'producer_capability_code'=cap;
    IF ledger IS NULL OR ledger IN (p_execution_id,orch) THEN
     RAISE EXCEPTION 'D06_LEDGER_ACTOR_UNRESOLVED' USING HINT='Dispatch one separate EVIDENCE_LEDGER actor for this producer and plan.';
    END IF;
    -- R2. Both bindings and all pins share one transaction. No direct ledger writes.
    FOREACH child IN ARRAY ARRAY[p_execution_id,ledger] LOOP
     kind0:=CASE WHEN child=ledger THEN 'EVIDENCE_LEDGER' ELSE cap END;
     SELECT CASE WHEN count(*)=1 THEN min(d.receipt_id::text)::uuid END INTO receipt0
     FROM private.lf_orchestrator_dispatch_receipts_v1 d
     WHERE d.orchestrator_execution_id=orch AND d.plan_digest=plan0 AND d.consumer_execution_id=child
      AND d.capability_code=kind0 AND d.dispatch_scope->>'producer_execution_id'=p_execution_id AND d.dispatch_scope->>'producer_capability_code'=cap;
     SELECT c.manifest_sha256 INTO sha0 FROM public.lf_capability_current c WHERE c.capability_code=kind0 FOR SHARE;
     IF receipt0 IS NULL OR sha0 IS NULL THEN
      RAISE EXCEPTION 'D06_DISPATCH_UNRESOLVED:%',kind0 USING HINT='Reconcile the unique scoped receipt and the current capability.';
     END IF;
     result0:=public.fn_lf_capability_bind_from_orchestrator_v1(child,kind0,sha0,plan0,receipt0,child);
     IF result0->'ready' IS DISTINCT FROM 'true'::jsonb OR NOT EXISTS(
       SELECT 1 FROM public.lf_capability_binding b JOIN public.lf_capability_current c
         ON c.capability_code=b.capability_code AND c.version=b.bound_version AND c.manifest_sha256=b.bound_manifest_sha256
       WHERE b.execution_id=child AND b.capability_code=kind0 AND b.binding_state IN ('BOUND','PINNED')
        AND c.manifest_sha256=sha0) THEN
      RAISE EXCEPTION 'D06_BINDING_UNVERIFIED:%',kind0 USING HINT='Reconcile the guarded dispatch and binding before retrying admission.';
     END IF;
     bindings:=bindings||jsonb_build_object(kind0,jsonb_build_object('execution_id',child,'dispatch_receipt_id',receipt0,'manifest_sha256',sha0));
    END LOOP;
    -- R3. Bind the readback to this new snapshot before computing its digest.
    normative_snapshot:=normative_snapshot||jsonb_build_object('normative_binding',
      jsonb_build_object('orchestrator_execution_id',orch,'plan_digest',plan0,'bindings',bindings,'producer_capability',cap,
       'events',(SELECT jsonb_object_agg(k,actions) FROM (
        SELECT ev->>'step_id' k,jsonb_agg(ev ORDER BY CASE ev->>'harness_action' WHEN 'PRODUCE' THEN 1 ELSE 2 END) actions
        FROM jsonb_array_elements(lc->'events') ev WHERE ev->>'harness_action' IN ('PRODUCE','COMPLETE')
        AND jsonb_typeof(ev->'normative_outputs')='array' AND ev->'normative_outputs'<>'[]'::jsonb
        AND (normative_snapshot->'scopes') ? private.lf_step_stage_v1(e.operation_code,ev->>'step_id') GROUP BY 1) events0)));
   END IF;
  END;
 END IF;
$insert$;
BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT body0,original FROM pg_proc WHERE oid=f;
 IF encode(sha256(convert_to(body0,'UTF8')),'hex') IS DISTINCT FROM '10eeabeab20e30a368835de062ddba1538a796fd68c3c2ec5afbf00a02442133'
 OR array_length(string_to_array(body0,marker),1)<>2 THEN
  RAISE EXCEPTION 'D06_ADMISSION_PREIMAGE_CHANGED' USING HINT='Rebase the admission change against the deployed body and preserve every branch.';
 END IF;
 patched:=replace(body0,marker,addition||marker);
 EXECUTE replace(original,body0,patched);
 IF (SELECT prosrc FROM pg_proc WHERE oid=f) IS DISTINCT FROM patched THEN
  RAISE EXCEPTION 'D06_ADMISSION_READBACK_FAILED' USING HINT='Compare pg_proc.prosrc with the proposed insertion before retry.';
 END IF;
END $admission$;
-- R4. Project only the sealed calculator groups. Never edit its manifest or status.
CREATE FUNCTION private.lf_d06_bound_report_v1(p_calc jsonb)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $report$
 WITH rules AS (
  SELECT r->>'rule_code' code,r->'revision' rev,r->>'digest' digest,r->>'applicability' applicability,
   r#>>'{disposition,reason}' reason,r#>'{disposition,groups}' groups0
  FROM jsonb_array_elements(p_calc#>'{manifest,rules}') r
 ), due AS (
  SELECT code,rev,digest,g->'condition_path' path
  FROM rules CROSS JOIN LATERAL jsonb_array_elements(groups0) g
  WHERE applicability='SELECTED' AND g->>'disposition'='APPLICABLE_DUE'
 ), outcomes AS (
  SELECT d.*, (SELECT CASE WHEN count(*)=1 THEN min(v->>'calculation') END
   FROM jsonb_array_elements(p_calc->'groups') v WHERE v->>'rule_code'=d.code
    AND v->'revision'=d.rev AND v->>'digest'=d.digest AND v->'condition_path'=d.path) result
  FROM due d
 ), per_rule AS (
  SELECT code,rev,digest,CASE WHEN bool_or(result='VIOLATION') THEN 'BLOCK'
    WHEN bool_and(result IS NOT DISTINCT FROM 'GROUP_COMPLIANT') THEN 'PASS'
    ELSE 'UNDETERMINED' END verdict
  FROM outcomes GROUP BY code,rev,digest
 )
 SELECT jsonb_build_object('global_status',p_calc->'status','calculation_digest',p_calc->'calculation_digest',
  'rules',coalesce((SELECT jsonb_agg(jsonb_build_object('code',code,'revision',rev,'digest',digest,'verdict',verdict)
     ORDER BY code,rev) FROM per_rule),'[]'::jsonb),
  'unbound',coalesce((SELECT jsonb_agg(jsonb_build_object('code',code,'action','vincular hechos') ORDER BY code)
     FROM rules WHERE reason='INTEGRATION_BINDING_PENDING'),'[]'::jsonb),
  'verdict',CASE WHEN EXISTS(SELECT 1 FROM per_rule WHERE verdict='BLOCK') THEN 'BLOCK'
    WHEN EXISTS(SELECT 1 FROM per_rule) AND NOT EXISTS(SELECT 1 FROM per_rule WHERE verdict<>'PASS')
    THEN 'PASS' ELSE 'UNDETERMINED' END)
$report$;
REVOKE ALL ON FUNCTION private.lf_d06_bound_report_v1(jsonb) FROM PUBLIC;

-- R5. Only server-resolved SQL evidence from the exact admitted pair is eligible.
CREATE FUNCTION private.lf_d06_bound_attempt_v1(p_id text,p_step text,p_transport jsonb,p_payload jsonb,p_snapshot jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $attempt$
DECLARE
 binding0 jsonb:=p_snapshot->'normative_binding'; cap text; actor text; head0 text;
 a jsonb; prepared jsonb; output0 jsonb; candidate jsonb; verified jsonb; m jsonb;
 refs jsonb; anchored jsonb; final0 jsonb; calc jsonb; projection jsonb;
 parts jsonb:='[]'; failed boolean:=false; incomplete boolean:=false;
BEGIN
 IF NOT (binding0->'events' ? p_step) THEN RETURN NULL; END IF;
 cap:=binding0->>'producer_capability';
 actor:=binding0#>>'{bindings,EVIDENCE_LEDGER,execution_id}';
 SELECT d.dispatch_scope->>'source_head_sha' INTO head0
 FROM private.lf_orchestrator_dispatch_receipts_v1 d
 WHERE d.receipt_id::text=binding0#>>ARRAY['bindings',cap,'dispatch_receipt_id']
   AND d.consumer_execution_id=p_id AND d.capability_code=cap
   AND d.plan_digest=binding0->>'plan_digest' AND d.orchestrator_execution_id=binding0->>'orchestrator_execution_id';
 IF coalesce(head0,'') !~ '^[0-9a-f]{40}$' OR actor IS NULL OR actor=p_id THEN
  RAISE EXCEPTION 'D06_DISPATCH_UNRESOLVED' USING HINT='Recover the original source revision and ledger dispatch.';
 END IF;
 FOR a IN SELECT value FROM jsonb_array_elements(binding0->'events'->p_step) LOOP
  refs:='{}';
  prepared:=public.lf_execution_transition_decide_v1(p_id,p_step,a->>'harness_action',p_transport,p_payload,'{}');
  IF prepared#>>'{occurrence_binding,phase}' IS DISTINCT FROM 'PREPARED'
   OR prepared#>>'{stage_context,harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED'
   OR prepared#>'{stage_context,harness,producer_binding,normative_outputs}' IS DISTINCT FROM a->'normative_outputs'
   OR prepared#>>'{live_validation,validation_report,verdict}'='FAIL'
   OR prepared->>'decision' IN ('BLOCK','REPAIR') THEN
    RETURN jsonb_build_object('verdict','UNDETERMINED','code','NORMATIVE_OCCURRENCE_NOT_PREPARED',
      'action','Revisar G05 y el contrato del evento','source',prepared->'receipt_sha256','events',parts);
  END IF;
  FOR output0 IN SELECT value FROM jsonb_array_elements(a->'normative_outputs') LOOP
   candidate:=private.lf_harness_prepare_fact_material_candidate_v1(p_id,p_step,a->>'harness_action',
     prepared->>'receipt_sha256',output0->>'output_code');
   m:=candidate->'material';
   IF candidate->>'state' IS DISTINCT FROM 'MATERIAL_PREPARED' OR m->'occurrence' IS DISTINCT FROM prepared->'occurrence'
    OR m->>'resolver_id' IS DISTINCT FROM output0->>'resolver_id'
    OR candidate->>'subject_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(m)
    OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 r WHERE r.resolver_id=m->>'resolver_id'
     AND r.active AND r.trust_level='TRUSTED_PROVIDER_BOUND' AND r.provider='SUPABASE'
     AND r.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST') THEN
    RETURN jsonb_build_object('verdict','UNDETERMINED','code',coalesce(candidate->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED'),
      'action','Releer hechos de la ocurrencia preparada','source',prepared->'receipt_sha256','events',parts);
   END IF;
   verified:=private.lf_harness_prepare_fact_material_candidate_v1(p_id,p_step,a->>'harness_action',
     prepared->>'receipt_sha256',output0->>'output_code');
   IF verified->>'state' IS DISTINCT FROM 'MATERIAL_PREPARED' OR verified->'material' IS DISTINCT FROM m
    OR verified->>'subject_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(m) THEN
    RAISE EXCEPTION 'FACT_PRODUCER_MATERIAL_UNVERIFIED' USING HINT='Reconcile the two provider reads before retrying.';
   END IF;
   anchored:=public.fn_lf_evidence_ledger_anchor_v1(p_id,cap,'D06','NORMATIVE_FACT_MATERIAL','OCCURRENCE',
     m#>>'{occurrence,event_id}',verified->>'subject_sha256',head0,m#>>'{occurrence,authority_receipt_ref}',
     m->>'resolver_id','SUPABASE','supabase://private/lf_execution_transition_receipts_v1/'||(prepared->>'receipt_sha256'),
     'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
     jsonb_build_object('provider_readback_verified',verified->'material'=m,
      'digest_recomputed',verified->>'subject_sha256'=private.lf_sha256_jsonb_v1(m),
      'producer_readback_sha256',verified->'producer_readback_sha256'),
     jsonb_build_object('normative_fact_material',m,'prepared_receipt_sha256',prepared->'receipt_sha256'),actor);
   IF anchored->>'verification_state' IS DISTINCT FROM 'VERIFIED' OR anchored->>'receipt_id' IS NULL THEN
    RAISE EXCEPTION 'FACT_LEDGER_READBACK_UNVERIFIED' USING HINT='Recover the verified ledger receipt for this actor.';
   END IF;
   refs:=refs||jsonb_build_object(output0->>'output_code','supabase://private/lf_evidence_ledger_v1/'||
     (anchored->>'receipt_id')||'#'||(anchored->>'receipt_sha256'));
  END LOOP;
  final0:=public.lf_execution_transition_decide_v1(p_id,p_step,a->>'harness_action',
   p_transport||jsonb_build_object('event_id',prepared#>>'{occurrence,event_id}'),p_payload,refs);
  calc:=final0#>'{normative_evidence_material,calculation}';
  IF final0#>>'{occurrence_binding,phase}' IS DISTINCT FROM 'REUSED'
    OR final0#>>'{occurrence_binding,source_receipt_sha256}' IS DISTINCT FROM prepared->>'receipt_sha256'
    OR calc->'occurrence' IS DISTINCT FROM prepared->'occurrence'
    OR calc->>'calculation_digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(calc-'calculation_digest')
    OR calc IS NULL THEN
    RETURN jsonb_build_object('verdict','UNDETERMINED','code',coalesce(final0#>>'{normative_direct,reason}','FACT_LEDGER_READBACK_UNVERIFIED'),
     'action','Revalidar los recibos y el cálculo fijado','source',final0->'receipt_sha256','events',parts);
  END IF;
  projection:=private.lf_d06_bound_report_v1(calc);
  parts:=parts||jsonb_build_array(projection||jsonb_build_object('action',a->>'harness_action',
    'prepared',prepared->'receipt_sha256','receipt',final0->'receipt_sha256'));
  failed:=failed OR projection->>'verdict'='BLOCK';
  incomplete:=incomplete OR projection->>'verdict'='UNDETERMINED' OR
    (final0->>'decision' IN ('BLOCK','REPAIR') AND projection->>'verdict'<>'BLOCK');
  EXIT WHEN failed OR incomplete;
 END LOOP;
 RETURN jsonb_build_object('events',parts,'verdict',CASE WHEN failed THEN 'BLOCK'
   WHEN incomplete OR parts='[]'::jsonb THEN 'UNDETERMINED' ELSE 'PASS' END);
END $attempt$;
REVOKE ALL ON FUNCTION private.lf_d06_bound_attempt_v1(text,text,jsonb,jsonb,jsonb) FROM PUBLIC;
-- R6. Preserve recorder identity, G05 and CI. The existing recorder persists BLOCK before D07.
DO $bridge$
DECLARE f regprocedure:='public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'::regprocedure;
 old0 text; def0 text; new0 text;
 marker text:=' rsha:=private.lf_sha256_jsonb_v1(core);';
 delta text:=$delta$
 IF phase IN ('PREPARED','REUSED') AND st.normative_basis='PINNED' AND NOT st.effect_stage THEN
  DECLARE snap0 jsonb; items0 jsonb;
  BEGIN
   snap0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload->'normative_reference_snapshot';
   IF snap0#>'{normative_binding,events}' ? p_step_id AND core#>'{live_validation,validation_report}' IS NOT NULL THEN
    SELECT coalesce(jsonb_agg(jsonb_build_object('code',item->>'rule_code','action','vincular hechos') ORDER BY item->>'rule_code'),'[]'::jsonb)
      INTO items0 FROM jsonb_array_elements(snap0#>ARRAY['scopes',st.stage,'manifest','rules']) item
      WHERE item#>>'{disposition,reason}'='INTEGRATION_BINDING_PENDING';
    core:=jsonb_set(core,'{live_validation,validation_report,unbound}',items0);
    IF material->'calculation' IS NOT NULL THEN
     core:=jsonb_set(core,'{live_validation,validation_report,normative}',private.lf_d06_bound_report_v1(material->'calculation'));
    END IF;
   END IF;
  END;
 END IF;
 IF recorder_enforced AND phase='OBSERVED' AND NOT st.effect_stage AND st.normative_basis='PINNED'
  AND decision NOT IN ('BLOCK','REPAIR') AND live0#>>'{validation_report,verdict}'='PASS' THEN
  DECLARE
   pin0 jsonb; snap jsonb; report0 jsonb; notes jsonb; issues jsonb; validation0 jsonb;
  BEGIN
   pin0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload;
   snap:=pin0->'normative_reference_snapshot';
   IF snap#>'{normative_binding,events}' ? p_step_id THEN
    IF pin0->>'normative_reference_snapshot_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(snap)
     OR snap->>'operation_revision_sha256' IS DISTINCT FROM occ->>'operation_revision_sha256' THEN
     RAISE EXCEPTION 'PINNED_NORMATIVE_REFERENCE_IDENTITY_MISMATCH' USING HINT='Reconcile the original admission snapshot.';
    END IF;
    IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(snap#>ARRAY['scopes',st.stage,'manifest','rules']) rule0
       WHERE rule0#>>'{disposition,reason}' IS DISTINCT FROM 'INTEGRATION_BINDING_PENDING'
         AND rule0->>'applicability' IS DISTINCT FROM 'NOT_DUE') THEN
     report0:='{"verdict":"UNDETERMINED","events":[]}'::jsonb;
    ELSE
     report0:=private.lf_d06_bound_attempt_v1(p_execution_id,p_step_id,transport,
      jsonb_build_object('evidence_payload',p_facts->'evidence_payload'),snap);
    END IF;
    SELECT coalesce(jsonb_agg(jsonb_build_object('code',code,'action','vincular hechos') ORDER BY code),'[]'::jsonb) INTO notes
    FROM (SELECT DISTINCT r->>'rule_code' code FROM jsonb_array_elements(snap#>ARRAY['scopes',st.stage,'manifest','rules']) r
       WHERE r#>>'{disposition,reason}'='INTEGRATION_BINDING_PENDING'
      UNION SELECT x->>'code' FROM jsonb_array_elements(report0->'events') ev
       CROSS JOIN LATERAL jsonb_array_elements(ev->'unbound') x) u;
    SELECT coalesce(jsonb_agg(jsonb_build_object('domain','normative','code',x->>'code','action','corregir hechos y reintentar el mismo paso') ORDER BY x->>'code'),'[]'::jsonb)
      INTO issues FROM jsonb_array_elements(report0->'events') ev CROSS JOIN LATERAL jsonb_array_elements(ev->'rules') x
      WHERE x->>'verdict'='BLOCK';
    nstatus:=coalesce(report0->>'verdict','UNDETERMINED');
    nreason:=report0->>'code';
    IF nstatus='BLOCK' OR nreason IS NOT NULL OR EXISTS(
      SELECT 1 FROM jsonb_array_elements(report0->'events') ev CROSS JOIN LATERAL jsonb_array_elements(ev->'rules') x
       WHERE x->>'verdict'='UNDETERMINED') THEN
     decision:='BLOCK';
     codes:=codes||jsonb_build_array(coalesce(nreason,CASE WHEN nstatus='BLOCK' THEN 'LIFECYCLE_NORMATIVE_VIOLATION_DIRECT' ELSE 'PINNED_EVIDENCE_UNRESOLVED' END));
     IF issues='[]'::jsonb THEN issues:=jsonb_build_array(jsonb_build_object('domain','normative',
        'code',codes->>-1,'action',coalesce(report0->>'action','releer evidencia vinculada'))); END IF;
    END IF;
    validation0:=live0->'validation_report';
    issues:=coalesce(validation0->'failures','[]')||issues;
    validation0:=validation0||jsonb_build_object('normative',report0,'unbound',notes,'failures',issues,
     'failure_count',jsonb_array_length(issues),'verdict',CASE WHEN issues='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END);
    IF jsonb_array_length(report0->'events')>0 THEN
     consumer:=jsonb_build_object('calculation',jsonb_build_object('calculation_digest',report0#>>'{events,-1,calculation_digest}'));
    END IF;
    core:=jsonb_set(core,'{live_validation,validation_report}',validation0)
     ||jsonb_build_object('decision',decision,'codes',codes,'normative_direct',(core->'normative_direct')||
      jsonb_build_object('status',nstatus,'reason',nreason,'calculation_digest',consumer#>>'{calculation,calculation_digest}',
       'events',report0->'events'));
   END IF;
  END;
 END IF;
$delta$;
BEGIN
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT old0,def0 FROM pg_proc WHERE oid=f;
 IF encode(sha256(convert_to(old0,'UTF8')),'hex')<>'e666115cd9b7e84ac4a55f23f24d5b14f6d8544c2277ddca7957403dab32efd6' OR array_length(string_to_array(old0,marker),1)<>2 THEN
  RAISE EXCEPTION 'D06_PREIMAGE_CHANGED' USING HINT='Reconcile the live D06 definition before applying.';
 END IF;
 new0:=replace(old0,marker,delta||marker);
 EXECUTE replace(def0,old0,new0);
 IF (SELECT prosrc FROM pg_proc WHERE oid=f) IS DISTINCT FROM new0 THEN RAISE EXCEPTION 'Reconcile the D06 definition after apply'; END IF;
 -- R7. A normative repair can close only with a calculated PASS on RETRY.
 f:='public.lf_d07_recorded_step_recovery_v1(text,text,text,text,text)'::regprocedure;
 SELECT prosrc,pg_get_functiondef(oid) INTO STRICT old0,def0 FROM pg_proc WHERE oid=f;
 marker:='IF state0=''DISPATCHED'' AND clean0 AND src.event=''RETRY''';
 IF encode(sha256(convert_to(old0,'UTF8')),'hex')<>'3afb6d25238857220d5966368e94de7102fed0f95e632bf1caa67a04a1a110fd' OR array_length(string_to_array(old0,marker),1)<>2 THEN
  RAISE EXCEPTION 'D07_PREIMAGE_CHANGED' USING HINT='Reconcile the live D07 definition before applying.';
 END IF;
 new0:=replace(old0,marker,marker||$retry$
  AND (NOT EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 orig
    WHERE orig.execution_id=p_execution_id AND orig.step_id=p_step_id
    AND orig.receipt_sha256=ord->>'source_d06_receipt_sha256'
    AND orig.decision_material#>'{live_validation,validation_report,normative}' IS NOT NULL)
   OR (src.normative_status='PASS' AND src.decision IN ('ALLOW','ALLOW_WITH_UNDETERMINED')
    AND src.decision_material#>>'{live_validation,validation_report,normative,verdict}'='PASS'
    AND src.normative_calculation_digest IS NOT NULL))$retry$);
 new0:=replace(new0,$a$'normative_pass',src.decision='ALLOW'$a$,$b$'normative_pass',CASE WHEN src.decision_material#>'{live_validation,validation_report,normative}' IS NOT NULL THEN src.normative_status='PASS' ELSE src.decision='ALLOW' END$b$);
 EXECUTE replace(def0,old0,new0);
 IF (SELECT prosrc FROM pg_proc WHERE oid=f) IS DISTINCT FROM new0 THEN RAISE EXCEPTION 'Reconcile the D07 definition after apply'; END IF;
END $bridge$;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "codigo": "D06-LEDGER-CROSSBIND-001",
    "categoria": "CONTRATO",
    "titulo": "Vincular productor y ledger al mismo plan antes de calcular D06",
    "descripcion": "En 60 ejecuciones de perfil faltaban orquestador, plan y capacidad. No había evidencia normativa anclada para sus 568 observaciones.",
    "causa_raiz": "El registrador observaba ENTER o RETRY sin una preparación sellada. El guard del ledger exige un productor y un actor EVIDENCE_LEDGER distintos bajo el mismo plan y orquestador.",
    "patron": "D06_LEDGER_CROSSBIND_001",
    "prevencion": "En admisiones nuevas comprobar contrato, productores, momentos y despachos. Usar el binding vigente de cada capacidad y preservar el guard. Distinguir el cálculo por regla del veredicto global.",
    "validacion": "Releer plan, despacho, binding, ocurrencia y material VERIFIED. Rechazar un plan cruzado y comprobar que reanudar no reescribe pines.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "D06, Supabase de solo lectura, corte del 22 de diciembre de 2026. Diagnóstico sobre los recibos hasta seq 1151.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045",
    "pr": "#6045",
    "lote_origen": "D06-NORMATIVE-ADMISSION",
    "evidencia": "EXEC-PROFILE-GATE2-95E7FBB3C90EA175AB312843, seq 1148, OBSERVED. En la cohorte 0/60 con plan_digest, 0/60 con orchestrator_execution_id y 0/60 con capability_code. fn_lf_evidence_ledger_guard_v1 exige coincidencia de los tres."
  },
  {
    "codigo": "D06-PG17-MANIFEST-001",
    "categoria": "CONTRATO",
    "titulo": "Conservar la versión del manifiesto en la prueba normativa",
    "descripcion": "PG17 detectó evidencia sin resolver antes de calcular la regla.",
    "causa_raiz": "El catálogo aislado omitió schema_version del paquete. El lector rechazó correctamente la forma incompleta.",
    "patron": "D06_PG17_MANIFEST_001",
    "prevencion": "Producir el manifiesto tipado completo antes de invocar el lector. Comprobar la violación y el digest además del bloqueo.",
    "validacion": "Exigir una violación calculada, un único despacho, RETRY y STEP_REVALIDATED sin cambiar de ejecución.",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "D06, Supabase de solo lectura, corte del 22 de diciembre de 2026. Diagnóstico sobre los recibos hasta seq 1151.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51203394340",
    "pr": "#6045",
    "lote_origen": "D06-NORMATIVE-ADMISSION",
    "evidencia": "En #6782 el run 51203394340 rechazó la prueba. En el run 51203604893 PG17 llegó a STEP_REVALIDATED en seq 9. La prueba compartida de tracking falló después."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_d06_normative_admission_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D06_NORMATIVE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   item:=item||jsonb_build_object('pr','#'||(SELECT manifest->>'pr' FROM public.lf_operation_execution WHERE execution_id=tr));
   expected:='NEW_ERROR';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D06_NORMATIVE_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D06_NORMATIVE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
