-- J18 specialized scope resolution owned by the Reparador, validated by existing consumer.
-- Original Router receipt and request remain immutable. Alias metadata is limited to the already authorized J18 pilot.
-- No judge mutation, privilege grant, promotion, or existing execution edit.
BEGIN;
DO $policy$
DECLARE n int;
BEGIN
 UPDATE public.lf_skill_selector_policy_v1
 SET applicability_contract=applicability_contract||jsonb_build_object('specialized_target_resolution',$map${"operation":"CREACION_PERFIL_LF","step":"evals_depth_validation","judge":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","accepted_hints":["juez 18 del profile creator","juez número 18 del profile creator","juez 18 del profile creator de lf","juez número 18 del profile creator de lf"],"source_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5171#issuecomment-7470103700"}$map$::jsonb)
 WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND skill_code='LF_JUDGE_UPDATER'
 AND enabled AND channels=ARRAY['PROGRAMACION']::text[] AND required_operation='EJECUCION_PERFIL_LF'
 AND allowed_effects=ARRAY['READ_ONLY']::text[] AND owner_decision_required=false
 AND applicability_contract->>'selection_business'='LF'
 AND applicability_contract->>'pilot_judge'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
 AND applicability_contract->'effect_authority'='false'::jsonb
 AND NOT (applicability_contract ? 'specialized_target_resolution')
 AND policy_evidence_ref='https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5171#issuecomment-7470103700';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'J18_SPECIALIZED_POLICY_PREIMAGE_DRIFT'; END IF;
END $policy$;

-- Identifies an effect-request scope even before the specialized packet is present.
-- This predicate is a closure requirement, not authority or a completed resolution.
CREATE FUNCTION public.lf_j18_scope_requested_v1(h jsonb) RETURNS boolean
 LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog', 'public'
 AS $requested$
 SELECT coalesce(h->>'business'='LF' AND h->>'channel'='PROGRAMACION' AND (
  (h#>>'{scope,target_type}'='COMPONENTE' AND h#>>'{scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')
  OR (h#>>'{scope,target_type}'='JUDGE' AND lower(regexp_replace(btrim(h#>>'{scope,target_hint}'),'[[:space:]]+',' ','g')) IN ('juez 18 del profile creator','juez número 18 del profile creator','juez 18 del profile creator de lf','juez número 18 del profile creator de lf'))
 ),false)
$requested$;

CREATE FUNCTION public.lf_j18_scope_resolution_v1(p_parent text) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'public', 'extensions'
 AS $resolve$
DECLARE e public.lf_operation_execution%ROWTYPE; h jsonb; s jsonb; a jsonb; m jsonb; hint text; d text; n int;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent
 AND operation_code='EJECUCION_PERFIL_LF' AND target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
 AND target_type='PERFIL' AND status IN ('IN_PROGRESS','COMPLETED');
 IF NOT FOUND THEN RETURN NULL; END IF;
 h:=e.manifest->'router_profile_handoff';
 IF NOT public.lf_j18_scope_requested_v1(h)
 OR h#>>'{scope,target_type}' IS DISTINCT FROM 'JUDGE'
 OR h->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb
 OR e.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb
 OR e.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR e.request_sha256 IS DISTINCT FROM h->>'request_sha256'
 OR public.lf_router_profile_execution_handoff_validate_v1(h,h->>'literal_request',e.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RETURN NULL; END IF;
 SELECT evidence_payload INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_parent AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE';
 IF NOT FOUND OR s->>'recorded_by_rpc' IS DISTINCT FROM 'lf_record_profile_execution_step_v1'
 OR s->'server_validated' IS DISTINCT FROM 'true'::jsonb
 OR s#>'{trust_validation,valid}' IS DISTINCT FROM 'true'::jsonb
 OR s#>>'{trust_validation,details,execution_id}' IS DISTINCT FROM p_parent
 OR s->'resolved_scope' IS DISTINCT FROM h->'scope'
 THEN RETURN NULL; END IF;
 a:=s->'scope_authority_packet'; d:=s->>'scope_authority_packet_sha256';
 IF jsonb_typeof(a) IS DISTINCT FROM 'object'
 OR a->>'execution_id' IS DISTINCT FROM p_parent
 OR a->>'packet_version' IS DISTINCT FROM 'LF_SCOPE_AUTHORITY_PACKET_V1'
 OR a->>'canonicalization_rule' IS DISTINCT FROM 'POSTGRES_JSONB_TEXT_UTF8_SHA256_V1'
 OR a->>'sha256' IS DISTINCT FROM d
 OR d IS DISTINCT FROM 'sha256:'||encode(extensions.digest(convert_to((a-'sha256')::text,'UTF8'),'sha256'),'hex')
 OR NOT coalesce(a->'authorized_requirements' @> jsonb_build_array(jsonb_build_object('id','REQ-INPUT-LITERAL','statement',h->>'literal_request')),false)
 THEN RETURN NULL; END IF;
 SELECT applicability_contract->'specialized_target_resolution' INTO m FROM public.lf_skill_selector_policy_v1
 WHERE profile_code=e.target_code AND skill_code='LF_JUDGE_UPDATER' AND enabled AND 'PROGRAMACION'=ANY(channels)
 AND required_operation='EJECUCION_PERFIL_LF' AND allowed_effects=ARRAY['READ_ONLY']::text[]
 AND owner_decision_required=false AND applicability_contract->>'selection_business'='LF'
 AND applicability_contract->>'pilot_judge'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
 AND applicability_contract->'effect_authority'='false'::jsonb AND policy_evidence_ref='https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5171#issuecomment-7470103700';
 hint:=lower(regexp_replace(btrim(h#>>'{scope,target_hint}'),'[[:space:]]+',' ','g'));
 IF NOT FOUND OR m IS DISTINCT FROM $map${"operation":"CREACION_PERFIL_LF","step":"evals_depth_validation","judge":"MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1","accepted_hints":["juez 18 del profile creator","juez número 18 del profile creator","juez 18 del profile creator de lf","juez número 18 del profile creator de lf"],"source_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5171#issuecomment-7470103700"}$map$::jsonb OR NOT coalesce(m->'accepted_hints' ? hint,false) THEN RETURN NULL; END IF;
 SELECT count(*) INTO n FROM public.lf_operation_step_contracts c
 JOIN public.lf_operation_step_judge_bindings b USING(operation_code,step_id)
 JOIN public.lf_operation_judges j USING(operation_code,judge_code)
 WHERE c.operation_code=m->>'operation' AND c.step_id=m->>'step' AND b.judge_code=m->>'judge'
 AND b.status='ACTIVE_ENFORCEMENT' AND j.status='ACTIVE_ENFORCEMENT';
 IF n<>1 THEN RETURN NULL; END IF;
 RETURN jsonb_build_object(
  'parent_execution_id',p_parent,'request_sha256',e.request_sha256,'scope_authority_packet_sha256',d,
  'target',jsonb_build_object('operation',m->>'operation','step',m->>'step','judge',m->>'judge'),
  'binding_ref','supabase://public/lf_operation_step_judge_bindings/CREACION_PERFIL_LF/evals_depth_validation',
  'resolution_source_ref',m->>'source_ref','effect_authority',false);
END $resolve$;
REVOKE ALL ON FUNCTION public.lf_j18_scope_requested_v1(jsonb),public.lf_j18_scope_resolution_v1(text) FROM PUBLIC,anon,authenticated,service_role;

DO $patch$
DECLARE f record; def text; patched text; acl aclitem[];
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure;
 IF md5(def) IS DISTINCT FROM '46b8c96b938cd5962b932224b4f8fe23' THEN RAISE EXCEPTION 'J18_SCOPE_LF_SKILL_H_LF_JUDGE_UPDATER_V1_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 IF (length(patched)-length(replace(patched,$old0$(h#>>'{scope,target_type}'='COMPONENTE' AND h#>>'{scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$,'')))/length($old0$(h#>>'{scope,target_type}'='COMPONENTE' AND h#>>'{scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$)<>1 THEN RAISE EXCEPTION 'J18_SCOPE_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old0$(h#>>'{scope,target_type}'='COMPONENTE' AND h#>>'{scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$,$new0$((h#>>'{scope,target_type}'='COMPONENTE' AND h#>>'{scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1') OR (h#>>'{scope,target_type}'='JUDGE' AND public.lf_j18_scope_resolution_v1(e.execution_id) IS NOT NULL AND p_input->'specialized_scope'=public.lf_j18_scope_resolution_v1(e.execution_id)))$new0$);
 IF (length(patched)-length(replace(patched,$old1$'write_performed',false));$old1$,'')))/length($old1$'write_performed',false));$old1$)<>1 THEN RAISE EXCEPTION 'J18_SCOPE_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old1$'write_performed',false));$old1$,$new1$'write_performed',false)||CASE WHEN h#>>'{scope,target_type}'='JUDGE' THEN jsonb_build_object('specialized_scope',public.lf_j18_scope_resolution_v1(e.execution_id)) ELSE '{}'::jsonb END);$new1$);
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_SCOPE_ACL_DRIFT'; END IF;
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_j18_effect_context_v1(text,text,text)'::regprocedure;
 IF md5(def) IS DISTINCT FROM 'd575ce1d1490fb067b695a07f897b83c' THEN RAISE EXCEPTION 'J18_SCOPE_LF_J18_EFFECT_CONTEXT_V1_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 IF (length(patched)-length(replace(patched,$old0$OR par.manifest#>>'{router_profile_handoff,scope,target_type}' IS DISTINCT FROM 'COMPONENTE'
 OR par.manifest#>>'{router_profile_handoff,scope,target_hint}' IS DISTINCT FROM target->>'judge'$old0$,'')))/length($old0$OR par.manifest#>>'{router_profile_handoff,scope,target_type}' IS DISTINCT FROM 'COMPONENTE'
 OR par.manifest#>>'{router_profile_handoff,scope,target_hint}' IS DISTINCT FROM target->>'judge'$old0$)<>1 THEN RAISE EXCEPTION 'J18_SCOPE_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old0$OR par.manifest#>>'{router_profile_handoff,scope,target_type}' IS DISTINCT FROM 'COMPONENTE'
 OR par.manifest#>>'{router_profile_handoff,scope,target_hint}' IS DISTINCT FROM target->>'judge'$old0$,$new0$OR NOT public.lf_j18_scope_requested_v1(par.manifest->'router_profile_handoff')$new0$);
 IF (length(patched)-length(replace(patched,$old1$ rev:=i.output#>>'{binding_receipt,skill_source_revision}';$old1$,'')))/length($old1$ rev:=i.output#>>'{binding_receipt,skill_source_revision}';$old1$)<>1 THEN RAISE EXCEPTION 'J18_SCOPE_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old1$ rev:=i.output#>>'{binding_receipt,skill_source_revision}';$old1$,$new1$ IF par.manifest#>>'{router_profile_handoff,scope,target_type}'='JUDGE' AND (public.lf_j18_scope_resolution_v1(p_parent) IS NULL OR i.output#>'{binding_receipt,specialized_scope}' IS DISTINCT FROM public.lf_j18_scope_resolution_v1(p_parent)) THEN RETURN jsonb_build_object('valid',false,'code','J18_SPECIALIZED_SCOPE_RECEIPT_INVALID'); END IF;
 rev:=i.output#>>'{binding_receipt,skill_source_revision}';$new1$);
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_j18_effect_context_v1(text,text,text)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_SCOPE_ACL_DRIFT'; END IF;
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure;
 IF md5(def) IS DISTINCT FROM '8ae5d15be6442d07a30d970aa8ad05a2' THEN RAISE EXCEPTION 'J18_SCOPE_LF_SKILL_INVOKE_V1_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 IF (length(patched)-length(replace(patched,$old0$(par.manifest#>>'{router_profile_handoff,business}'='LF' AND par.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND par.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND par.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$,'')))/length($old0$(par.manifest#>>'{router_profile_handoff,business}'='LF' AND par.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND par.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND par.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$)<>3 THEN RAISE EXCEPTION 'J18_SCOPE_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old0$(par.manifest#>>'{router_profile_handoff,business}'='LF' AND par.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND par.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND par.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$,$new0$public.lf_j18_scope_requested_v1(par.manifest->'router_profile_handoff')$new0$);
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_SCOPE_ACL_DRIFT'; END IF;
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 IF md5(def) IS DISTINCT FROM 'b4ab2229f3cbd5b3bcd09487a074910d' THEN RAISE EXCEPTION 'J18_SCOPE_LF_PROFILE_EXECUTION_TRUST_VALIDATION_V2_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 IF (length(patched)-length(replace(patched,$old0$(e.manifest#>>'{router_profile_handoff,business}'='LF' AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND e.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND e.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$,'')))/length($old0$(e.manifest#>>'{router_profile_handoff,business}'='LF' AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND e.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND e.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$)<>1 THEN RAISE EXCEPTION 'J18_SCOPE_PATCH_ANCHOR_DRIFT'; END IF;
 patched:=replace(patched,$old0$(e.manifest#>>'{router_profile_handoff,business}'='LF' AND e.manifest#>>'{router_profile_handoff,channel}'='PROGRAMACION' AND e.manifest#>>'{router_profile_handoff,scope,target_type}'='COMPONENTE' AND e.manifest#>>'{router_profile_handoff,scope,target_hint}'='MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1')$old0$,$new0$public.lf_j18_scope_requested_v1(e.manifest->'router_profile_handoff')$new0$);
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'J18_SCOPE_ACL_DRIFT'; END IF;
END $patch$;

-- Actual live ledger read-only regression on the existing pilot (no invocation row, no effect).
-- Test at the real handler boundary; incomplete candidate must remain blocked, not count as a semantic pass.
DO $test$
DECLARE id text:='EXEC-PROFILE-GATE2-62614B589C67E808E68D2323'; v jsonb; i jsonb; o jsonb; bad jsonb; mode text; h jsonb;
BEGIN
 SELECT manifest->>'executor_mode',manifest->'router_profile_handoff' INTO STRICT mode,h FROM public.lf_operation_execution WHERE execution_id=id AND status='IN_PROGRESS';
 v:=public.lf_j18_scope_resolution_v1(id);
 IF v IS NULL OR v#>>'{target,judge}' IS DISTINCT FROM 'MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' OR v->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'J18_SPECIALIZED_SCOPE_REAL_PACKET_MISSING'; END IF;
 i:=jsonb_build_object('execution_id',id,'specialized_scope',v,'skill_source_blob','1f9a581de361afb2d4dfdfe3fd47548090e1c673','operation_revision',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'diagnostic',jsonb_build_object('native_mode',mode),'native_output',jsonb_build_object('repair',jsonb_build_object('preimage_sha256',encode(extensions.digest(convert_to(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),'UTF8'),'sha256'),'hex'))));
 o:=public.lf_skill_h_lf_judge_updater_v1(i);
 IF o->>'blocking_code' IS DISTINCT FROM 'J18_NATIVE_CANDIDATE_CONTRACT_INVALID' THEN RAISE EXCEPTION 'J18_SPECIALIZED_SCOPE_HANDLER_DID_NOT_REACH_CANDIDATE_GATE:%',o->>'blocking_code'; END IF;
 FOR bad IN SELECT x FROM jsonb_array_elements(jsonb_build_array(
  v||jsonb_build_object('parent_execution_id','OTHER'),
  v||jsonb_build_object('request_sha256',repeat('0',64)),
  v||jsonb_build_object('scope_authority_packet_sha256','sha256:'||repeat('0',64)),
  jsonb_set(v,'{target,judge}','"OTHER_JUDGE"'),
  v||jsonb_build_object('effect_authority',true),
  v||jsonb_build_object('resolution_source_ref','unknown')
 )) x LOOP
  o:=public.lf_skill_h_lf_judge_updater_v1(jsonb_set(i,'{specialized_scope}',bad));
  IF o->>'blocking_code' IS DISTINCT FROM 'J18_NATIVE_SCOPE_OR_SOURCE_DRIFT' THEN RAISE EXCEPTION 'J18_SPECIALIZED_SCOPE_NEGATIVE_ESCAPED'; END IF;
 END LOOP;
 o:=public.lf_skill_h_lf_judge_updater_v1(i-'specialized_scope');
 IF o->>'blocking_code' IS DISTINCT FROM 'J18_NATIVE_SCOPE_OR_SOURCE_DRIFT'
 OR public.lf_j18_scope_requested_v1(jsonb_set(h,'{business}','"SALY"'))
 OR public.lf_j18_scope_requested_v1(jsonb_set(h,'{scope,target_hint}','"juez 19 del Profile Creator"'))
 THEN RAISE EXCEPTION 'J18_SPECIALIZED_SCOPE_NEGATIVE_ESCAPED'; END IF;
 RAISE NOTICE 'J18_SPECIALIZED_SCOPE_REAL_HANDLER_POSITIVE_BOUNDARY_AND_9_NEGATIVES_PASS';
END $test$;
COMMIT;
