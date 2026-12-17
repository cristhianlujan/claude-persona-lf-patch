-- #5226: join candidate, Train and profile closure through existing trusted recorders.
-- No J18 mutation, no new grants, no promotion, no new writer.
BEGIN;
DO $repair$
DECLARE source text; patched text; acl aclitem[]; tr text; n int; fn regprocedure;
BEGIN
 SELECT count(*),min(execution_id) INTO n,tr FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch' AND target_code~'^[0-9]{14}_lf_j18_effect_continuation_a08_v1$'
 AND target_path='supabase/migrations/'||target_code||'.sql' AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'J18_CONTINUATION_TRAIN_REQUIRED'; END IF;
 IF md5(pg_get_functiondef('public.lf_j18_train_effect_readback_v1(text,text,text)'::regprocedure)) IS DISTINCT FROM '39db2acd97077d5b0870e6b1f6d7ddaa' THEN RAISE EXCEPTION 'J18_EFFECT_HELPER_DRIFT';END IF;
 fn:='public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure;
 SELECT pg_get_functiondef(fn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF md5(source) IS DISTINCT FROM '27305b47b6d5d67226e21731f2a036bb' THEN RAISE EXCEPTION 'J18_CONTINUATION_PREIMAGE_DRIFT:lf_skill_invoke_v1';END IF;
 patched:=source;
 patched:=replace(patched,$old$when v_prior.status='COMPLETED' then 'CONTINUE_PROFILE'$old$,$new$when v_prior.status='COMPLETED' and p_skill='LF_JUDGE_UPDATER' and (par.manifest#>>'{router_profile_handoff,business}'='LF' AND par.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND par.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND par.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1') then 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE'
              when v_prior.status='COMPLETED' then 'CONTINUE_PROFILE'$new$);
 patched:=replace(patched,$old$return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action','CONTINUE_PROFILE');$old$,$new$return jsonb_build_object('status','COMPLETED','skill_run_id',v_run,'output',v_out,'evidence_ref',v_ev,'next_action',CASE WHEN p_skill='LF_JUDGE_UPDATER' AND (par.manifest#>>'{router_profile_handoff,business}'='LF' AND par.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND par.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND par.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1') THEN 'CONTINUE_GOVERNED_DB_EFFECT_OR_VERIFY_TRAIN_BEFORE_PROFILE_CLOSE' ELSE 'CONTINUE_PROFILE' END) || CASE WHEN p_skill='LF_JUDGE_UPDATER' AND (par.manifest#>>'{router_profile_handoff,business}'='LF' AND par.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND par.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND par.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1') THEN jsonb_build_object('effect_verified',false,'workflow_completed',false,'required_effect_operation','ACTUALIZACION_DB_LF') ELSE '{}'::jsonb END;$new$);
 IF patched=source THEN RAISE EXCEPTION 'J18_CONTINUATION_ANCHOR_FAILURE:lf_skill_invoke_v1';END IF;
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_CONTINUATION_READBACK:lf_skill_invoke_v1';END IF;
 fn:='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 SELECT pg_get_functiondef(fn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF md5(source) IS DISTINCT FROM '830c90c884a9cc7603d0b96ac644d6ee' THEN RAISE EXCEPTION 'J18_CONTINUATION_PREIMAGE_DRIFT:lf_profile_execution_trust_validation_v2';END IF;
 patched:=source;
 patched:=replace(patched,$old$canonical_read_judge jsonb;$old$,$new$canonical_read_judge jsonb;
  v_j18_receipt jsonb; v_j18_refs jsonb;$new$);
 patched:=replace(patched,$old$  if jsonb_array_length(hard)>0 then$old$,$new$  -- This is the exact LF J18 repair pilot, not a generic read-only diagnosis.
  -- It has no automatic write. Completion requires the existing Train readback.
  IF e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND (e.manifest#>>'{router_profile_handoff,business}'='LF' AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND e.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND e.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1') AND p_step_id IN ('execute_profile','report_output') THEN
    IF p_step_id='execute_profile' THEN v_j18_refs:=p_evidence_payload#>'{profile_output,j18_governed_effect}';
    ELSE
      SELECT s.evidence_payload#>'{profile_output,j18_governed_effect}' INTO v_j18_refs FROM public.lf_operation_execution_steps s
      WHERE s.execution_id=p_execution_id AND s.step_id='execute_profile' AND s.status='STEP_PASS_WITH_EVIDENCE';
    END IF;
    IF jsonb_typeof(v_j18_refs) IS DISTINCT FROM 'object' OR nullif(btrim(coalesce(v_j18_refs->>'skill_run_id','')),'') IS NULL OR nullif(btrim(coalesce(v_j18_refs->>'train_execution_id','')),'') IS NULL THEN
      RETURN jsonb_build_object('valid',false,'code','J18_GOVERNED_EFFECT_PENDING','details',jsonb_build_object('step_id',p_step_id,'next_action','CONTINUE_EXISTING_TRAIN_AND_READBACK'), 'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
    END IF;
    v_j18_receipt:=public.lf_j18_train_effect_readback_v1(p_execution_id,v_j18_refs->>'skill_run_id',v_j18_refs->>'train_execution_id');
    IF v_j18_receipt->>'status' IS DISTINCT FROM 'EFFECT_READBACK_VERIFIED' OR v_j18_receipt->'effect_verified' IS DISTINCT FROM 'true'::jsonb THEN
      RETURN jsonb_build_object('valid',false,'code',coalesce(v_j18_receipt->>'code','J18_GOVERNED_EFFECT_PENDING'),'details',jsonb_build_object('step_id',p_step_id,'effect_verified',false),'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
    END IF;
  END IF;
  if jsonb_array_length(hard)>0 then$new$);
 patched:=replace(patched,$old$'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id),$old$,$new$'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id)||CASE WHEN v_j18_receipt IS NOT NULL THEN jsonb_build_object('j18_effect_readback',v_j18_receipt) ELSE '{}'::jsonb END,$new$);
 IF patched=source THEN RAISE EXCEPTION 'J18_CONTINUATION_ANCHOR_FAILURE:lf_profile_execution_trust_validation_v2';END IF;
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_CONTINUATION_READBACK:lf_profile_execution_trust_validation_v2';END IF;
 fn:='public.lf_skill_creation_integral_acceptance_v1(text)'::regprocedure;
 SELECT pg_get_functiondef(fn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF md5(source) IS DISTINCT FROM 'aa5a8b6602bbbdb011f4e88d19387d57' THEN RAISE EXCEPTION 'J18_CONTINUATION_PREIMAGE_DRIFT:lf_skill_creation_integral_acceptance_v1';END IF;
 patched:=source;
 patched:=replace(patched,$old$enforce_effect_contract boolean:=false;$old$,$new$enforce_effect_contract boolean:=false;
 consumer_train_effect boolean:=false;$new$);
 patched:=replace(patched,$old$   IF c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code'
   THEN RETURN jsonb_build_object('valid',false,'code','A08_GOVERNED_EFFECT_ROUTE_REQUIRED'); END IF;$old$,$new$   -- The only currently implemented consumer-owned DB effect adapter is the LF J18 pilot.
   -- READ_ONLY describes the skill component, not the terminal outcome.
   consumer_train_effect:=coalesce(c.skill_code='LF_JUDGE_UPDATER' AND c.effect='READ_ONLY'
     AND c.required_operation='EJECUCION_PERFIL_LF' AND businesses='["LF"]'::jsonb
     AND expected_effect->>'operation_code'='ACTUALIZACION_DB_LF'
     AND expected_effect->>'target_type'='COMPONENTE'
     AND expected_effect->>'target_code'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
     AND expected_effect->>'target_path'='supabase://public/lf_record_creacion_perfil_step_v1',false);
   IF NOT consumer_train_effect AND (c.effect IS DISTINCT FROM 'WRITE_GOVERNED' OR c.required_operation IS DISTINCT FROM expected_effect->>'operation_code')
   THEN RETURN jsonb_build_object('valid',false,'code','A08_GOVERNED_EFFECT_ROUTE_REQUIRED'); END IF;$new$);
 patched:=replace(patched,$old$     AND (
       (c.effect='READ_ONLY' AND i.child_execution_id IS NULL$old$,$new$     AND (NOT consumer_train_effect OR (
       par.status='COMPLETED' AND EXISTS(
         SELECT 1 FROM public.lf_operation_execution_steps s
         CROSS JOIN LATERAL (SELECT s.evidence_payload#>'{trust_validation,details,j18_effect_readback}' r) proof_row
         JOIN public.lf_operation_execution tr ON tr.execution_id=proof_row.r->>'train_execution_id'
         WHERE s.execution_id=par.execution_id AND s.step_id='report_output' AND s.status='STEP_PASS_WITH_EVIDENCE'
         AND s.evidence_payload#>>'{trust_validation,code}'='PROFILE_EXECUTION_SERVER_VALIDATED_V2'
         AND s.evidence_payload#>>'{trust_validation,valid}'='true'
         AND proof_row.r->>'status'='EFFECT_READBACK_VERIFIED' AND proof_row.r->'effect_verified'='true'::jsonb
         AND proof_row.r->>'skill_run_id'=i.skill_run_id AND proof_row.r->>'parent_execution_id'=i.parent_execution_id
         AND proof_row.r->>'source_revision'=d.source_revision AND proof_row.r->>'invocation_evidence_ref'=i.evidence_ref
         AND tr.operation_code='ACTUALIZACION_DB_LF' AND tr.status='COMPLETED' AND tr.manifest->'operation_closed'='true'::jsonb
         AND tr.manifest#>>'{j18_effect_binding_v1,skill_run_id}'=i.skill_run_id
         AND tr.manifest#>>'{j18_effect_binding_v1,parent_execution_id}'=i.parent_execution_id
         AND tr.manifest#>>'{j18_effect_binding_v1,after_sha256}'=proof_row.r->>'after_sha256'
         AND proof_row.r->>'after_sha256'=encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex')
         AND proof_row.r->>'after_operation_revision'=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF')
         AND EXISTS(SELECT 1 FROM public.lf_operation_effect_guard g WHERE g.execution_id=tr.execution_id AND g.state='SUCCEEDED' AND g.effect_request_sha256=proof_row.r->>'migration_sha256' AND g.receipt#>>'{apply_receipt,status}'='PASS')
       )
       AND EXISTS(SELECT 1 FROM public.lf_operation_execution_steps sem WHERE sem.execution_id=par.execution_id AND sem.step_id='semantic_judge' AND sem.status='STEP_PASS_WITH_EVIDENCE')
     ))
     AND (
       (c.effect='READ_ONLY' AND i.child_execution_id IS NULL$new$);
 patched:=replace(patched,$old$   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id));$old$,$new$   proof:=proof||jsonb_build_array(jsonb_build_object('business',b,'profile_code',inv.profile_code,'skill_run_id',inv.skill_run_id,'parent_execution_id',inv.parent_execution_id,'child_execution_id',inv.child_execution_id)||CASE WHEN consumer_train_effect THEN jsonb_build_object('consumer_effect_receipt',(SELECT s.evidence_payload#>'{trust_validation,details,j18_effect_readback}' FROM public.lf_operation_execution_steps s WHERE s.execution_id=inv.parent_execution_id AND s.step_id='report_output' AND s.status='STEP_PASS_WITH_EVIDENCE')) ELSE '{}'::jsonb END);$new$);
 IF patched=source THEN RAISE EXCEPTION 'J18_CONTINUATION_ANCHOR_FAILURE:lf_skill_creation_integral_acceptance_v1';END IF;
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_CONTINUATION_READBACK:lf_skill_creation_integral_acceptance_v1';END IF;
 RAISE NOTICE 'J18_EFFECT_CONTINUATION_A08_PATCHED';
END $repair$;
COMMIT;
