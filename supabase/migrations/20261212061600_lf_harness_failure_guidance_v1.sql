-- D07: current-step failure guidance from immutable attempts and existing EKB.
-- Only advisory readback; no additional write, grant, counter update or mandatory block.
BEGIN;
DO $guard$
DECLARE train text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_failure_guidance_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_FAILURE_GUIDANCE_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_harness_recovery_plan_v1(text)'::regprocedure) IS DISTINCT FROM 'b1872b9a845d6cc38d5dd681daf83ae7'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_execution_cursor_v1(text)'::regprocedure) IS DISTINCT FROM '345f56bbc4f766756975e93bea00925d'
 THEN RAISE EXCEPTION 'HARNESS_FAILURE_GUIDANCE_SOURCE_DRIFT'; END IF;
END $guard$;
-- Read the current failed attempt; never use a mutable latest row as historical evidence.
CREATE OR REPLACE FUNCTION private.lf_harness_current_failure_guidance_v1(p_execution_id text,p_step_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog' AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; a private.lf_operation_step_attempts_v1%ROWTYPE;
 x public.lf_operation_execution_steps%ROWTYPE; pin0 text; known jsonb:='[]'::jsonb; codes jsonb:='[]'::jsonb;
 next0 text; evidence0 text; state0 text; rev0 text;
BEGIN
 IF p_step_id IS NULL OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id THEN RETURN NULL; END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND status='IN_PROGRESS';
 IF NOT FOUND THEN RETURN NULL; END IF;
 pin0:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps'->>p_step_id;
 rev0:=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256;
 IF coalesce(pin0,'') !~ '^[0-9a-f]{64}$' OR coalesce(rev0,'') !~ '^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
 SELECT * INTO a FROM private.lf_operation_step_attempts_v1 WHERE execution_id=p_execution_id AND step_id=p_step_id
 ORDER BY attempt_id DESC LIMIT 1;
 IF NOT FOUND OR a.outcome='CLEAN' THEN RETURN NULL; END IF;
 IF a.operation_code IS DISTINCT FROM e.operation_code OR a.target_code IS DISTINCT FROM e.target_code
  OR a.operation_revision_sha256 IS DISTINCT FROM rev0 OR NOT coalesce(a.identity_verifiable,false)
  OR pin0 IS DISTINCT FROM private.lf_step_contract_set_v1(e.operation_code)->>p_step_id THEN
  state0:='ATTEMPT_IDENTITY_UNATTESTED';next0:='RECONCILE_ATTEMPT_IDENTITY';
 ELSE
  SELECT * INTO x FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=p_step_id
   AND observed_at IS NOT DISTINCT FROM a.step_observed_at AND status=a.step_status;
  IF NOT FOUND OR nullif(btrim(x.evidence_ref),'') IS NULL THEN
   state0:='ORIGINAL_EVIDENCE_UNAVAILABLE';next0:='RECOVER_ORIGINAL_FAILURE_EVIDENCE';
  ELSE
   state0:='CURRENT_FAILURE_OBSERVED';evidence0:=x.evidence_ref;
   SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c),'[]'::jsonb) INTO codes
    FROM (SELECT DISTINCT v #>> '{}' c FROM jsonb_array_elements(
     CASE WHEN jsonb_typeof(x.evidence_payload->'blocking_codes')='array' THEN x.evidence_payload->'blocking_codes' ELSE '[]'::jsonb END) v
     WHERE jsonb_typeof(v)='string' AND (v #>> '{}') ~ '^[A-Za-z0-9_-]{1,160}$' ORDER BY 1 LIMIT 32) q;
   -- The detector recorded the code on this exact attempt. Only an existing,
   -- active registered detector plus a unique active EKB entry is a match.
   -- The chat must still validate semantic applicability; no repair grant.
   SELECT coalesce(jsonb_agg(z.item ORDER BY z.code),'[]'::jsonb) INTO known FROM (
    SELECT k.codigo AS code,jsonb_build_object('code',k.codigo,'finding_ref','supabase://private/lf_operation_step_attempts_v1/'||a.attempt_id,
     'knowledge_ref','supabase://public/lf_error_knowledge/'||k.codigo,
     'knowledge_sha256',private.lf_sha256_jsonb_v1(jsonb_build_object('code',k.codigo,'pattern',k.patron,'prevention',k.prevencion,'validation',k.validacion,
      'cause',k.causa_raiz,'state',k.estado,'source_ref',k.source_ref,'detector_regex',p.pattern_regex)),
     'semantic_applicability','REQUIRES_CURRENT_JUDGMENT') item
    FROM public.lf_error_knowledge k JOIN private.lf_harness_evidence_integrity_patterns_v1 p ON p.code=k.codigo AND p.active
    WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO') AND nullif(btrim(k.source_ref),'') IS NOT NULL
     AND (SELECT count(*) FROM public.lf_error_knowledge q WHERE q.codigo=k.codigo)=1
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(a.evidence_integrity_findings)='array' THEN a.evidence_integrity_findings ELSE '[]'::jsonb END) v
      WHERE v->>'code'=k.codigo)
    ORDER BY k.codigo LIMIT 12) z;
   next0:=CASE WHEN jsonb_array_length(known)>0 THEN 'READ_REGISTERED_PATTERN_AND_VALIDATE_APPLICABILITY'
    ELSE 'ANALYZE_ORIGINAL_FAILURE' END;
  END IF;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_FAILURE_GUIDANCE_V1','execution_id',p_execution_id,'step_id',p_step_id,
  'step_contract_sha256',pin0,'attempt_id',a.attempt_id,'attempt_status',a.step_status,'attempt_ref','supabase://private/lf_operation_step_attempts_v1/'||a.attempt_id,
  'state',state0,'next_action',next0,'evidence_ref',evidence0,'reported_codes',codes,'registered_patterns',known,
  'learning_route',CASE WHEN public.lf_pre_ekb_gate_consumer_v1(e.operation_code) THEN 'EXISTING_PRE_EKB_GATE' ELSE 'RESOLVE_EXISTING_LEARNING_AUTHORITY' END,
  'judge_required',true,'new_block',false,'repair_authorized',false,'effect_authority',false,'learning_write_executed',false);
END $function$;
REVOKE ALL ON FUNCTION private.lf_harness_current_failure_guidance_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.lf_harness_recovery_plan_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_exec public.lf_operation_execution%ROWTYPE; v_scope private.lf_harness_shadow_scope_v1%ROWTYPE; v_in_scope boolean;
 v_rev_state text := 'NOT_PINNED'; v_ctx jsonb; v_action text; v_steps jsonb := '[]'::jsonb; v_dirty text[] := '{}';
 v_st record; v_row public.lf_operation_execution_steps%ROWTYPE; v_clean text; v_id jsonb; v_cand jsonb;
 v_src private.lf_operation_step_attempts_v1%ROWTYPE; v_cur jsonb; v_old jsonb; v_k record; v_reasons jsonb;
 v_decision text; v_cursor text; v_err text;
BEGIN
 SELECT * INTO v_exec FROM public.lf_operation_execution WHERE execution_id = p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_HARNESS_RECOVERY_PLAN_V1','execution_id',p_execution_id,'status','NOT_FOUND'); END IF;
 SELECT * INTO v_scope FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = v_exec.operation_code AND enabled;
 v_in_scope := FOUND AND v_scope.mode = 'REUSE_PILOT' AND v_exec.target_code = ANY (v_scope.reuse_targets);
 -- Canonical executions outside the explicitly authorized legacy reuse scope
 -- use the same lifecycle pins and cursor for any operation. No automatic
 -- authorization for cross-execution reuse or successor invocation.
 IF v_scope.operation_code IS NULL OR v_scope.mode='REUSE_GOVERNED' OR (NOT coalesce(v_in_scope,false)
     AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL) THEN
  v_in_scope:=coalesce(private.lf_harness_reuse_scope_allowed_v1(v_exec,v_scope),false);
  v_ctx:=public.lf_execution_continuation_decide_v1(p_execution_id);
  v_cur:=jsonb_build_object('schema_version','LF_HARNESS_RECOVERY_PLAN_V1','execution_id',p_execution_id,
   'operation_code',v_exec.operation_code,'execution_status',v_exec.status,'target_code',v_exec.target_code,
   'in_reuse_scope',v_in_scope,'recovery_basis','CANONICAL_EXECUTION_PINS','continuation',v_ctx,
   'guarantees',jsonb_build_object('read_only',true,'judge_required_for_every_build',true,
   'approvals_transferred',false,'effects_transferred',false),'effect_authority',false);
  IF v_ctx->>'decision' IS DISTINCT FROM 'SAME_EXECUTION' THEN
   RETURN v_cur||jsonb_build_object('status','BLOCKED','code',coalesce(v_ctx->>'code','CONTINUATION_UNAVAILABLE'),
    'recovery_action',CASE WHEN v_ctx->>'decision'='SUCCESSOR_REQUIRED' THEN 'OPEN_SUCCESSOR_EXECUTION'
      WHEN v_ctx->>'decision'='ADMIT_REQUIRED' THEN 'ADMIT_REQUIRED' ELSE 'NONE_EXECUTION_NOT_IN_PROGRESS' END,
    'recovery_route',NULL,'revision_state','UNDETERMINED','steps','[]'::jsonb);
  END IF;
  v_old:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps';
  IF jsonb_typeof(v_old) IS DISTINCT FROM 'object' THEN
   RETURN v_cur||jsonb_build_object('status','BLOCKED','code','RECOVERY_STEP_PINS_UNAVAILABLE','steps','[]'::jsonb);
  END IF;
  v_id:=private.lf_execution_cursor_v1(p_execution_id);
  v_cursor:=v_id->>'next_step';
  FOR v_st IN SELECT s.step_id,s.execution_order,s.step_order FROM public.lf_operation_steps s
    WHERE s.operation_code=v_exec.operation_code AND s.active AND s.required ORDER BY s.execution_order,s.step_order LOOP
   IF coalesce(v_old->>v_st.step_id,'') !~ '^[0-9a-f]{64}$' THEN
    RETURN v_cur||jsonb_build_object('status','BLOCKED','code','RECOVERY_STEP_PIN_UNAVAILABLE','step_id',v_st.step_id,'steps','[]'::jsonb);
   END IF;
   IF NOT (v_id->'pending_steps' ? v_st.step_id) THEN
    SELECT x.* INTO v_row FROM public.lf_operation_execution_steps x
      WHERE x.execution_id=p_execution_id AND x.step_id=v_st.step_id ORDER BY x.observed_at DESC NULLS LAST LIMIT 1;
    IF NOT FOUND OR private.lf_step_is_clean_v1(v_exec.operation_code,v_st.step_id,v_row.status) IS NOT TRUE
     OR nullif(btrim(v_row.evidence_ref),'') IS NULL OR jsonb_typeof(v_row.evidence_payload) IS DISTINCT FROM 'object' THEN
     RETURN v_cur||jsonb_build_object('status','BLOCKED','code','RECOVERY_COMPLETED_EVIDENCE_UNAVAILABLE','step_id',v_st.step_id,'steps','[]'::jsonb);
    END IF;
    v_steps:=v_steps||jsonb_build_object('step_id',v_st.step_id,'execution_order',v_st.execution_order,
     'decision','DONE','step_contract_sha256',v_old->>v_st.step_id,'evidence_ref',v_row.evidence_ref);
   ELSE
    -- Reuse the official typed artifact reader. Return references only for
    -- the cursor, and do not interpret content or claim a completed judgment.
    SELECT coalesce(jsonb_agg(jsonb_build_object('key',p.pin_key,'sha256',p.pin_sha256,'seq',p.seq) ORDER BY p.seq),'[]'::jsonb)
     INTO v_reasons FROM private.lf_execution_pins_v1 p
     WHERE p.execution_id=p_execution_id AND p.pin_kind='ARTIFACT' AND p.pin_key LIKE 'typed:%'
      AND p.pin_payload#>>'{material,step_id}'=v_st.step_id
      AND p.pin_payload#>>'{material,step_contract_sha256}'=v_old->>v_st.step_id
      AND p.pin_payload#>>'{material,operation_revision_sha256}'=(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256
      AND v_st.step_id=v_cursor
      AND private.lf_execution_typed_artifact_readback_v1(p_execution_id,p.pin_key,p.pin_sha256)->>'state'='PRESENT';
    -- Preserve same-execution material first. Cross-run reuse is a proposal for
    -- the cursor only, and never bypasses its existing claim guard or judge.
    v_cand:=NULL;
    IF v_st.step_id=v_cursor AND jsonb_array_length(v_reasons)=0 AND v_in_scope
       AND v_scope.mode='REUSE_GOVERNED' THEN
     IF EXISTS (SELECT 1 FROM private.lf_harness_step_class_v1 c
       WHERE c.operation_code=v_exec.operation_code AND c.classification_version=v_scope.classification_version
       AND c.step_id=v_st.step_id) THEN
      v_cand:=private.lf_harness_reuse_candidate_core_v1(p_execution_id,v_st.step_id);
     ELSE v_cand:=jsonb_build_object('status','NO_CANDIDATE','reason','STEP_CLASSIFICATION_UNAVAILABLE'); END IF;
    END IF;
    v_steps:=v_steps||jsonb_strip_nulls(jsonb_build_object('step_id',v_st.step_id,'execution_order',v_st.execution_order,
     'decision',CASE WHEN v_cand->>'status'='CANDIDATE' THEN 'REUSE_READY' ELSE 'RESUME_PENDING' END,
     'step_contract_sha256',v_old->>v_st.step_id,'judge_required',true,
     'pinned_artifact_refs',v_reasons,
     'reuse_claim',CASE WHEN v_cand->>'status'='CANDIDATE' THEN v_cand->'claim' END,
     'source_execution_id',CASE WHEN v_cand->>'status'='CANDIDATE' THEN v_cand->>'source_execution_id' END,
     'reasons',jsonb_build_array(coalesce(v_cand->>'reason',CASE WHEN v_cand->>'status'='CANDIDATE'
       THEN 'GOVERNED_ARTIFACT_REJUDGE' WHEN jsonb_array_length(v_reasons)>0 THEN 'EXISTING_EXECUTION_ARTIFACT'
       ELSE 'EXECUTION_CONTRACT_REQUIRED_FOR_NEXT_ACTION' END))));
   END IF;
  END LOOP;
  RETURN v_cur||jsonb_build_object('status','PLANNED','revision_state',CASE WHEN v_ctx->>'code'='OPERATION_REVISION_COMPATIBLE_DRIFT' THEN 'COMPATIBLE_DRIFT' ELSE 'CURRENT' END,
   'recovery_action','CONTINUE_SAME_EXECUTION','cursor',v_cursor,
   'summary',(SELECT coalesce(jsonb_object_agg(d,n),'{}'::jsonb) FROM (SELECT x->>'decision' d,count(*) n FROM jsonb_array_elements(v_steps) x GROUP BY 1) q),
   'rebuild_steps','[]'::jsonb,'steps',v_steps)||coalesce((SELECT jsonb_build_object('failure_guidance',g) FROM
    (SELECT private.lf_harness_current_failure_guidance_v1(p_execution_id,v_cursor) g) q WHERE g IS NOT NULL),'{}'::jsonb);
 END IF;

 -- Pinned revision: an execution bound to a revision that no longer resolves is recovered by its successor.
 IF v_scope.operation_code IS NOT NULL AND v_scope.input_locators ? 'OPERATION_REVISION'
  AND private.lf_harness_manifest_locate_v1(v_exec.manifest, v_scope.input_locators, 'OPERATION_REVISION') IS NOT NULL THEN
  BEGIN v_ctx := public.lf_creator_pinned_context_v1(p_execution_id); EXCEPTION WHEN OTHERS THEN v_ctx := NULL; END;
  v_rev_state := CASE WHEN v_ctx IS NULL THEN 'STALE' ELSE 'CURRENT' END;
 END IF;
 v_action := CASE WHEN v_exec.status <> 'IN_PROGRESS' THEN 'NONE_EXECUTION_NOT_IN_PROGRESS'
  WHEN v_rev_state = 'STALE' THEN 'OPEN_SUCCESSOR_EXECUTION' ELSE 'CONTINUE_SAME_EXECUTION' END;

 FOR v_st IN SELECT s.step_id, s.execution_order FROM public.lf_operation_steps s
   WHERE s.operation_code = v_exec.operation_code AND s.active IS TRUE AND s.execution_order IS NOT NULL ORDER BY s.execution_order LOOP
  v_reasons := '[]'::jsonb; v_cand := NULL; v_id := NULL; v_src := NULL;
  SELECT b.clean_result_value INTO v_clean FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code = v_exec.operation_code AND b.step_id = v_st.step_id AND b.status = 'ACTIVE_ENFORCEMENT';
  SELECT s.* INTO v_row FROM public.lf_operation_execution_steps s
   WHERE s.execution_id = p_execution_id AND s.step_id = v_st.step_id ORDER BY s.observed_at DESC NULLS LAST LIMIT 1;
  IF FOUND AND v_clean IS NOT NULL AND v_row.status = v_clean THEN
   v_steps := v_steps || jsonb_build_object('step_id',v_st.step_id,'execution_order',v_st.execution_order,'decision','DONE');
   CONTINUE;
  END IF;
  IF NOT v_in_scope THEN
   v_decision := 'BUILD'; v_reasons := '["NOT_IN_PILOT_SCOPE"]';
  ELSE
   BEGIN
    v_id := private.lf_harness_build_identity_v1(v_exec, v_scope, v_st.step_id, '{}'::jsonb);
   EXCEPTION WHEN OTHERS THEN v_err := split_part(SQLERRM, ':', 1); v_id := NULL; END;
   IF v_id IS NULL THEN
    v_decision := 'BUILD'; v_reasons := jsonb_build_array(coalesce(v_err,'BUILD_IDENTITY_UNAVAILABLE'));
   ELSIF v_id->>'effect_class' <> 'COGNITIVE_RESULT' OR (v_id->>'never_reuse')::boolean
    OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_id->'facets') f WHERE (f->>'always_rerun')::boolean) THEN
    -- Effects, authorizations and deterministic reads always run again; their unchanged output keeps dependents clean.
    v_decision := 'RERUN_ALWAYS'; v_reasons := jsonb_build_array(CASE WHEN v_id->>'effect_class' <> 'COGNITIVE_RESULT'
      THEN 'EFFECT_CLASS:' || (v_id->>'effect_class') WHEN (v_id->>'never_reuse')::boolean THEN 'NEVER_REUSE' ELSE 'FACET_RERUN_REQUIRED' END);
   ELSIF NOT (v_id->>'identity_verifiable')::boolean THEN
    v_decision := 'BUILD'; v_reasons := '["REVISION_IDENTITY_UNVERIFIABLE"]';
   ELSE
    v_cand := private.lf_harness_reuse_candidate_core_v1(p_execution_id, v_st.step_id);
    IF v_cand->>'status' = 'CANDIDATE' THEN
     v_decision := 'REUSE_READY';
    ELSE
     v_cur := v_id->'build_inputs';
     -- Closest prior clean build of this target: same contract, mode and non-step inputs first; then the latest one.
     SELECT a.* INTO v_src FROM private.lf_operation_step_attempts_v1 a
      WHERE a.operation_code = v_exec.operation_code AND a.target_code = v_exec.target_code AND a.step_id = v_st.step_id
        AND a.execution_id <> p_execution_id AND a.outcome = 'CLEAN' AND a.build_inputs_complete AND a.identity_verifiable
        AND a.normalization_version = v_scope.normalization_version
      ORDER BY (a.build_inputs->>'worker_contract_sha256' IS NOT DISTINCT FROM v_cur->>'worker_contract_sha256'
                AND a.build_inputs->>'execution_mode' IS NOT DISTINCT FROM v_cur->>'execution_mode'
                AND a.build_inputs->>'model_id' IS NOT DISTINCT FROM v_cur->>'model_id'
                AND NOT EXISTS (SELECT 1 FROM jsonb_each(a.build_inputs->'upstream') u
                  WHERE u.key NOT LIKE 'step:%' AND u.value IS DISTINCT FROM v_cur #> ARRAY['upstream',u.key])) DESC,
               a.attempt_id DESC LIMIT 1;
     IF v_src.attempt_id IS NULL THEN
      v_decision := 'BUILD'; v_reasons := '["NO_SOURCE"]';
     ELSE
      v_old := v_src.build_inputs;
      IF v_old->>'worker_contract_sha256' IS DISTINCT FROM v_cur->>'worker_contract_sha256' THEN v_reasons := v_reasons || '"DIRTY_CONTRACT"'; END IF;
      IF v_old->>'execution_mode' IS DISTINCT FROM v_cur->>'execution_mode' OR v_old->>'model_id' IS DISTINCT FROM v_cur->>'model_id' THEN
       v_reasons := v_reasons || '"DIRTY_MODE"'; END IF;
      FOR v_k IN SELECT u.key, u.value FROM jsonb_each(v_old->'upstream') u ORDER BY u.key LOOP
       IF v_k.key LIKE 'step:%' THEN
        IF substr(v_k.key, 6) = ANY (v_dirty) THEN v_reasons := v_reasons || to_jsonb('DIRTY_UPSTREAM:' || substr(v_k.key, 6));
        ELSIF v_cur->'upstream' ? v_k.key AND v_cur #> ARRAY['upstream',v_k.key] IS DISTINCT FROM v_k.value THEN
         v_reasons := v_reasons || to_jsonb('DIRTY_UPSTREAM:' || substr(v_k.key, 6)); END IF;
       ELSIF v_cur #> ARRAY['upstream',v_k.key] IS DISTINCT FROM v_k.value THEN
        v_reasons := v_reasons || to_jsonb('DIRTY_INPUT:' || v_k.key); END IF;
      END LOOP;
      IF jsonb_array_length(v_reasons) > 0 THEN v_decision := 'BUILD';
      ELSIF (v_id->>'complete')::boolean THEN
       -- Same identity but the candidate was withdrawn (source or upstream row no longer verifiable): rebuild.
       v_decision := 'BUILD'; v_reasons := jsonb_build_array(coalesce(v_cand->>'reason','CANDIDATE_WITHDRAWN'));
      ELSE
       -- Upstream not built yet in this execution but unchanged so far: the prior build is expected to be offered.
       v_decision := 'REUSE_EXPECTED';
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
  IF v_decision = 'BUILD' THEN v_dirty := v_dirty || v_st.step_id; END IF;
  IF v_cursor IS NULL THEN v_cursor := v_st.step_id; END IF;
  v_steps := v_steps || jsonb_strip_nulls(jsonb_build_object('step_id',v_st.step_id,'execution_order',v_st.execution_order,
   'decision',v_decision,'reasons',CASE WHEN jsonb_array_length(v_reasons) > 0 THEN v_reasons END,
   'judge_required',true,'current_status',v_row.status,
   'source_attempt_id',coalesce((v_cand #>> '{claim,source_attempt_id}')::bigint, v_src.attempt_id),
   -- Executable through the existing reuse path: the claim the continuation submits (the guard re-verifies it at write
   -- time and the judge evaluates the artifact for this execution).
   'reuse_claim',CASE WHEN v_decision = 'REUSE_READY' THEN v_cand->'claim' END,
   'source_execution_id',coalesce(v_cand->>'source_execution_id', v_src.execution_id)));
  v_row := NULL;
 END LOOP;

 RETURN jsonb_build_object('schema_version','LF_HARNESS_RECOVERY_PLAN_V1','execution_id',p_execution_id,'status','PLANNED',
  'execution_status',v_exec.status,'target_code',v_exec.target_code,'in_reuse_scope',v_in_scope,
  'revision_state',v_rev_state,'recovery_action',v_action,
  'recovery_route',CASE WHEN v_action = 'OPEN_SUCCESSOR_EXECUTION' THEN 'LF_SKILL_OPEN_SUCCESSOR_EXECUTION' END,
  'cursor',v_cursor,
  'summary',(SELECT jsonb_object_agg(d, n) FROM (SELECT x->>'decision' d, count(*) n FROM jsonb_array_elements(v_steps) x GROUP BY 1) q),
  'rebuild_steps',to_jsonb(v_dirty),
  'steps',v_steps,
  'guarantees',jsonb_build_object('read_only',true,'judge_required_for_every_build',true,
   'approvals_transferred',false,'effects_transferred',false));
END $function$;
DO $verify$
BEGIN
 IF has_function_privilege('anon','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
 OR has_function_privilege('service_role','private.lf_harness_current_failure_guidance_v1(text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'HARNESS_FAILURE_GUIDANCE_ACL_DRIFT'; END IF;
END $verify$;
COMMIT;
