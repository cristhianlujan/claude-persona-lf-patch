-- #5226: close gate A08 binds intended outcome to original request and verified governed effect.
-- Forward-only; no update of historical receipts, no ACL change, no new writer, no J18 mutation.
BEGIN;
DO $repair$
DECLARE source text; patched text; acl aclitem[]; tr text; n int; cutover timestamptz;
 fn constant regprocedure:='public.lf_skill_creation_integral_acceptance_v1(text)'::regprocedure;
BEGIN
 SELECT count(*),min(execution_id),min(created_at) INTO n,tr,cutover FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch' AND target_code~'^[0-9]{14}_lf_skill_creator_a08_terminal_effect_v1$'
 AND target_path='supabase/migrations/'||target_code||'.sql' AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR cutover IS NULL OR public.lf_router_downstream_authority_validate_v1(tr)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'A08_EFFECT_CONTRACT_TRAIN_REQUIRED'; END IF;
 SELECT pg_get_functiondef(fn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF md5(source) IS DISTINCT FROM 'f5a7a03a8362ea3ac05c7f52b8f21442' THEN RAISE EXCEPTION 'A08_EFFECT_CONTRACT_PREIMAGE_DRIFT'; END IF;
 patched:=source;
 patched:=replace(patched,$old$rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;$old$,$new$rb jsonb; cl jsonb; source_blob text; b text; businesses jsonb; proof jsonb:='[]'::jsonb; inv record; match_count int;
 effect_contract jsonb; effect_review jsonb; effect_sha text; intended text; expected_effect jsonb;
 parent_row public.lf_operation_execution%ROWTYPE; handoff jsonb; intake jsonb; design jsonb; judgment jsonb;
 enforce_effect_contract boolean:=false;$new$);
 patched:=replace(patched,$old$ FOR b IN SELECT jsonb_array_elements_text(businesses) LOOP$old$,replace($new$ -- Forward-only: the authoritative migration's registration time is frozen in this definition.
 -- Historical executions and already registered in-flight executions retain their contract.
 IF e.created_at IS NULL THEN RETURN jsonb_build_object('valid',false,'code','A08_CREATION_TIME_REQUIRED'); END IF;
 enforce_effect_contract:=e.created_at>=__EFFECT_CUTOVER__;
 IF enforce_effect_contract THEN
  SELECT * INTO parent_row FROM public.lf_operation_execution WHERE execution_id=e.manifest#>>'{profile_handoff,source_execution_id}'
    AND execution_id=e.created_by_execution_id AND operation_code='EJECUCION_PERFIL_LF' AND target_type='PERFIL';
  IF NOT FOUND THEN RETURN jsonb_build_object('valid',false,'code','A08_ORIGINAL_REQUEST_PARENT_REQUIRED'); END IF;
  handoff:=parent_row.manifest->'router_profile_handoff';
  IF e.request_sha256 IS DISTINCT FROM parent_row.request_sha256
   OR e.request_sha256 IS DISTINCT FROM handoff->>'request_sha256'
   OR coalesce(e.request_sha256,'') !~ '^[0-9a-f]{64}$'
   OR encode(extensions.digest(convert_to(coalesce(handoff->>'literal_request',''),'UTF8'),'sha256'),'hex') IS DISTINCT FROM e.request_sha256
   OR coalesce(parent_row.manifest->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
   OR public.lf_router_profile_execution_handoff_validate_v1(handoff,handoff->>'literal_request',parent_row.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
  THEN RETURN jsonb_build_object('valid',false,'code','A08_ORIGINAL_REQUEST_BINDING_INVALID'); END IF;
  SELECT s.evidence_payload INTO intake FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='intake';
  SELECT s.evidence_payload INTO design FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='canonical_design';
  SELECT s.evidence_payload INTO judgment FROM public.lf_operation_execution_steps s JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value WHERE s.execution_id=p_execution_id AND s.step_id='contract_judge';
  effect_contract:=intake->'terminal_effect_contract';
  intended:=effect_contract->>'intended_outcome';
  expected_effect:=effect_contract->'expected_effect';
  IF jsonb_typeof(effect_contract) IS DISTINCT FROM 'object'
   OR effect_contract->>'schema_version' IS DISTINCT FROM 'LF_SKILL_TERMINAL_EFFECT_CONTRACT_V1'
   OR effect_contract->>'request_sha256' IS DISTINCT FROM e.request_sha256
   OR effect_contract->>'target_code' IS DISTINCT FROM e.target_code
   OR effect_contract->>'target_path' IS DISTINCT FROM e.target_path
   OR effect_contract->'authorized_scope' IS DISTINCT FROM handoff->'scope'
   OR coalesce(intended,'') NOT IN ('INFORMATION_ONLY','CANDIDATE_DELIVERY','GOVERNED_EFFECT_REQUIRED')
   OR length(btrim(coalesce(effect_contract->>'rationale','')))<20
  THEN RETURN jsonb_build_object('valid',false,'code','A08_TERMINAL_EFFECT_CONTRACT_REQUIRED'); END IF;
  effect_sha:=encode(extensions.digest(convert_to(effect_contract::text,'UTF8'),'sha256'),'hex');
  effect_review:=judgment->'terminal_effect_review';
  IF cl->>'terminal_effect_contract_sha256' IS DISTINCT FROM effect_sha
   OR design->>'terminal_effect_contract_sha256' IS DISTINCT FROM effect_sha
   OR jsonb_typeof(effect_review) IS DISTINCT FROM 'object'
   OR effect_review->>'schema_version' IS DISTINCT FROM 'LF_SKILL_TERMINAL_EFFECT_REVIEW_V1'
   OR effect_review->>'request_sha256' IS DISTINCT FROM e.request_sha256
   OR effect_review->>'contract_sha256' IS DISTINCT FROM effect_sha
   OR effect_review->>'intended_outcome' IS DISTINCT FROM intended
   OR effect_review->>'reviewer_role' IS DISTINCT FROM 'NATIVE_CONTRACT_JUDGE'
   OR effect_review->>'verdict' IS DISTINCT FROM 'PASS'
   OR length(btrim(coalesce(effect_review->>'rationale','')))<20
  THEN RETURN jsonb_build_object('valid',false,'code','A08_TERMINAL_EFFECT_REVIEW_REQUIRED'); END IF;
  -- The native interpretation is reviewed in the existing contract-judge step.
  -- This server gate validates binding and evidence, not cognitive independence.
  IF intended='GOVERNED_EFFECT_REQUIRED' THEN
   IF jsonb_typeof(expected_effect) IS DISTINCT FROM 'object'
    OR nullif(btrim(coalesce(expected_effect->>'operation_code','')),'') IS NULL
    OR nullif(btrim(coalesce(expected_effect->>'target_type','')),'') IS NULL
    OR nullif(btrim(coalesce(expected_effect->>'target_code','')),'') IS NULL
    OR nullif(btrim(coalesce(expected_effect->>'target_path','')),'') IS NULL
   THEN RETURN jsonb_build_object('valid',false,'code','A08_EXACT_EFFECT_TARGET_REQUIRED'); END IF;
   IF c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code'
   THEN RETURN jsonb_build_object('valid',false,'code','A08_GOVERNED_EFFECT_ROUTE_REQUIRED'); END IF;
  ELSE
   IF expected_effect IS DISTINCT FROM 'null'::jsonb OR c.effect IS DISTINCT FROM 'READ_ONLY'
   THEN RETURN jsonb_build_object('valid',false,'code','A08_TERMINAL_EFFECT_MODE_MISMATCH'); END IF;
  END IF;
 END IF;
 FOR b IN SELECT jsonb_array_elements_text(businesses) LOOP$new$,'__EFFECT_CUTOVER__',quote_literal(cutover::text)||'::timestamptz'));
 patched:=replace(patched,$old$AND ch.manifest#>>'{profile_handoff,source_execution_id}'=i.parent_execution_id$old$,$new$AND ch.manifest#>>'{profile_handoff,source_execution_id}'=i.parent_execution_id
           AND (NOT enforce_effect_contract OR (intended='GOVERNED_EFFECT_REQUIRED' AND ch.operation_code=expected_effect->>'operation_code' AND ch.target_type=expected_effect->>'target_type' AND ch.target_code=expected_effect->>'target_code' AND ch.target_path=expected_effect->>'target_path' AND ch.request_sha256=par.request_sha256))$new$);
 patched:=replace(patched,$old$'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY');$old$,$new$'receipts',proof,'scope','THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY') || CASE WHEN enforce_effect_contract THEN jsonb_build_object('terminal_effect_contract_sha256',effect_sha,'intended_outcome',intended) ELSE '{}'::jsonb END;$new$);
 IF patched=source OR position('A08_TERMINAL_EFFECT_CONTRACT_REQUIRED' in patched)=0 OR position('__EFFECT_CUTOVER__' in patched)>0 THEN RAISE EXCEPTION 'A08_EFFECT_CONTRACT_ANCHOR_FAILURE';END IF;
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'A08_EFFECT_CONTRACT_READBACK';END IF;
 RAISE NOTICE 'A08_EFFECT_CONTRACT_PATCHED';
END $repair$;
COMMIT;
