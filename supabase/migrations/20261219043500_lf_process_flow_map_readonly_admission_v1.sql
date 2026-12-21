-- Admission of the published LF AS-IS map skill (#6123). One read-only handler and
-- selection data. No rule, flow, business action, shared function or execution write.
BEGIN;
DO $preflight$
DECLARE tr text;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_process_flow_map_readonly_admission_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_MAP_TRAIN_REQUIRED' USING HINT='Recover the authorized Train.'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code='LF_PROCESS_FLOW_MAP')
 OR EXISTS(SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code='LF_PROCESS_FLOW_MAP')
 OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code='LF_PROCESS_FLOW_MAP')
 OR to_regprocedure('public.lf_skill_h_lf_process_flow_map_v1(jsonb)') IS NOT NULL
 THEN RAISE EXCEPTION 'MAP_ADMISSION_ALREADY_EXISTS' USING HINT='Reconcile existing catalog and handler; do not overwrite.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e JOIN public.lf_operation_execution_steps s USING(execution_id)
   WHERE e.execution_id='EXEC-SKILL-9C74393523F60453' AND e.target_code='LF_PROCESS_FLOW_MAP' AND e.status='IN_PROGRESS'
   AND s.step_id='github_readback' AND s.status='STEP_CLEAN_PASS'
   AND s.evidence_payload->>'write_plan_hash'='5eea2e427aefa141f4a4509df90a37326472b25d543703fa2afa1c6c131b907a'
   AND s.evidence_payload->'readback_files' @> '[{"path":"skills/lf_process_flow_map/SKILL.md","file_sha":"5a7dd4d2bd7b3f52c5a36eb82e530d825e9cd740"}]'::jsonb)
 OR NOT EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 r JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
 WHERE r.profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND r.descriptor_status='CURRENT' AND 'PROGRAMACION'=ANY(p.channels))
 THEN RAISE EXCEPTION 'MAP_SOURCE_OR_CONSUMER_DRIFT' USING HINT='Read the original creation and exact published skill revision.'; END IF;
END $preflight$;
CREATE FUNCTION public.lf_skill_h_lf_process_flow_map_v1(p_input jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','extensions'
AS $handler$
DECLARE e public.lf_operation_execution%ROWTYPE; h jsonb; sc jsonb; mod0 text; ent0 text;
  scr jsonb; edge jsonb; refs jsonb; sm jsonb; em jsonb; findings jsonb:='[]'::jsonb;
  sr text; er text; result0 jsonb;
BEGIN
 IF jsonb_typeof(p_input) IS DISTINCT FROM 'object' OR coalesce(p_input->>'execution_id','')=''
   OR (p_input ? 'mutate' AND p_input->'mutate' IS DISTINCT FROM 'false'::jsonb)
   OR (p_input ? 'business' AND p_input->>'business' IS DISTINCT FROM 'LF')
 THEN RETURN jsonb_build_object('status','BLOCKED','map_status','BLOCKED_SCOPE','blocking_code','MAP_SCOPE_REQUIRED','action','Use the authorized LF read-only parent execution.'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_input->>'execution_id'
   AND operation_code='EJECUCION_PERFIL_LF' AND status='IN_PROGRESS';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','map_status','BLOCKED_SCOPE','blocking_code','MAP_PARENT_NOT_ACTIVE','action','Resume the active governed profile.'); END IF;
 h:=e.manifest->'router_profile_handoff';
 IF h->>'business' IS DISTINCT FROM 'LF' OR h->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'read_only' IS DISTINCT FROM 'true'::jsonb OR e.manifest->'no_write' IS DISTINCT FROM 'true'::jsonb
 OR e.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR e.request_sha256 IS DISTINCT FROM h->>'request_sha256'
 OR public.lf_router_profile_execution_handoff_validate_v1(h,h->>'literal_request',e.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RETURN jsonb_build_object('status','BLOCKED','map_status','BLOCKED_SCOPE','blocking_code','MAP_SCOPE_NOT_ATTESTED','action','Recover the LF Router read-only handoff.'); END IF;
 SELECT p.applicability_contract->'map_scope' INTO sc
 FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
 WHERE p.profile_code=e.target_code AND p.skill_code='LF_PROCESS_FLOW_MAP' AND p.enabled AND NOT p.owner_decision_required
 AND p.required_operation='EJECUCION_PERFIL_LF' AND 'READ_ONLY'=ANY(p.allowed_effects) AND h->>'channel'=ANY(p.channels)
 AND p.applicability_contract->>'selection_business'='LF' AND d.descriptor_status='CURRENT'
 AND d.source_kind='GITHUB_SKILL' AND d.source_revision~'^gitblob:[0-9a-f]{40}$';
 mod0:=sc->>'module_code'; ent0:=sc->>'entity_type';
 IF coalesce(mod0,'')='' OR coalesce(ent0,'')=''
 OR (p_input?'module_code' AND p_input->>'module_code' IS DISTINCT FROM mod0)
 OR (p_input?'entity_type' AND p_input->>'entity_type' IS DISTINCT FROM ent0)
 THEN RETURN jsonb_build_object('status','BLOCKED','map_status','BLOCKED_SCOPE','blocking_code','MAP_POLICY_SCOPE_NOT_BOUND','action','Resolve the authorized module/entity from the existing selection policy.'); END IF;
 -- Only the authoritative metadata projection is used; never take snapshots or hashes from the client.
 sr:='supabase://lf_ops.pantallas?module_code='||mod0;
 er:='supabase://lf_ops.estados_transiciones?entity_type='||ent0;
 SELECT jsonb_agg(to_jsonb(z) ORDER BY codigo) INTO scr FROM (
   SELECT codigo,nombre,descripcion,estado,allowed_profiles FROM lf_ops.pantallas WHERE module_code=mod0 LIMIT 1001) z;
 SELECT jsonb_agg(to_jsonb(z) ORDER BY transition_code) INTO edge FROM (
   SELECT transition_code,entity_type,from_state_code,to_state_code,action_code,required_permission_code,
      requires_comment,requires_idempotency_key,audit_required,status FROM lf_ops.estados_transiciones WHERE entity_type=ent0 LIMIT 1001) z;
 IF scr IS NULL OR edge IS NULL OR jsonb_array_length(scr)>1000 OR jsonb_array_length(edge)>1000
 THEN RETURN jsonb_build_object('status','BLOCKED','map_status','NEEDS_SOURCE_CONTEXT','blocking_code','MAP_SOURCE_UNAVAILABLE_OR_BOUND','action','Recover both exact metadata sources within the declared 1000-row bound; never truncate.'); END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(scr) v WHERE coalesce(v->>'codigo','')='' OR coalesce(v->>'estado','')='' OR jsonb_typeof(v->'allowed_profiles') IS DISTINCT FROM 'array')
 OR (SELECT count(DISTINCT v->>'codigo') FROM jsonb_array_elements(scr) v)<>jsonb_array_length(scr)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(edge) v WHERE coalesce(v->>'transition_code','')='' OR coalesce(v->>'from_state_code','')='' OR coalesce(v->>'to_state_code','')='' OR coalesce(v->>'action_code','')='' OR coalesce(v->>'status','')='' OR v->>'entity_type' IS DISTINCT FROM ent0 OR jsonb_typeof(v->'requires_comment') IS DISTINCT FROM 'boolean' OR jsonb_typeof(v->'requires_idempotency_key') IS DISTINCT FROM 'boolean' OR jsonb_typeof(v->'audit_required') IS DISTINCT FROM 'boolean')
 OR (SELECT count(DISTINCT v->>'transition_code') FROM jsonb_array_elements(edge) v)<>jsonb_array_length(edge)
 THEN RETURN jsonb_build_object('status','BLOCKED','map_status','RETURN_TO_WORKER','blocking_code','MAP_SOURCE_ROW_INVALID','action','Reconcile exact source rows and duplicates before mapping.'); END IF;
 refs:=jsonb_build_array(jsonb_build_object('ref',sr,'sha256',encode(extensions.digest(convert_to(scr::text,'UTF8'),'sha256'),'hex')),
                         jsonb_build_object('ref',er,'sha256',encode(extensions.digest(convert_to(edge::text,'UTF8'),'sha256'),'hex')));
 SELECT jsonb_agg(jsonb_build_object('screen_code',v->>'codigo','name',v->'nombre','description',v->'descripcion',
 'definition_status',v->>'estado','allowed_profiles',v->'allowed_profiles','responsible_owner','NOT_DOCUMENTED','source_ref',sr||'#'||(v->>'codigo')) ORDER BY v->>'codigo') INTO sm FROM jsonb_array_elements(scr) v;
 SELECT jsonb_agg(v||jsonb_build_object('source_ref',er||'#'||(v->>'transition_code')) ORDER BY v->>'transition_code') INTO em FROM jsonb_array_elements(edge) v;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(sm) v WHERE v->>'definition_status'<>'VIGENTE') OR EXISTS(SELECT 1 FROM jsonb_array_elements(em) v WHERE v->>'status'<>'VIGENTE')
 THEN findings:=findings||jsonb_build_array('Source contains non-VIGENTE definitions; not production evidence'); END IF;
 findings:=findings||jsonb_build_array('Allowed profiles are not responsible owners; owner not documented');
 result0:=jsonb_build_object('status','MAP_READY_WITH_FINDINGS','no_write',true,'production_verified',false,
 'source_refs',refs,'screens',sm,'transitions',em,'findings',findings);
 RETURN result0;
END $handler$;
REVOKE ALL ON FUNCTION public.lf_skill_h_lf_process_flow_map_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_lf_process_flow_map_v1(jsonb) TO service_role;
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('LF_PROCESS_FLOW_MAP','Mapa AS-IS trazable de definiciones LF, sin autoridad de efecto','EJECUCION_PERFIL_LF','lf_skill_h_lf_process_flow_map_v1','READ_ONLY',ARRAY['execution_id']::text[],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('LF_PROCESS_FLOW_MAP','{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","description":"Mapear AS-IS con fuentes canónicas de vistas y transiciones, controles y vacíos; no inferir responsables ni ejecución productiva.","selection_evidence":[{"kind":"PURPOSE","value":"Mapa de procesos LF y controles desde metadatos registrados","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Cuando el consumidor necesita mapa AS-IS del proceso y hay fuente autorizada","source_section":"Activation"},{"kind":"BOUNDARY","value":"Solo LF, READ_ONLY, scope de asociación; no cambios ni TO-BE ni activación de producto","source_section":"Boundary"}]}'::jsonb,'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/lf_process_flow_map/SKILL.md','gitblob:5a7dd4d2bd7b3f52c5a36eb82e530d825e9cd740','CURRENT');
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
VALUES('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','LF_PROCESS_FLOW_MAP',ARRAY['PROGRAMACION','OPERACIONES']::text[],'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY']::text[],'SEMANTIC_OPTIONAL',true,
'{"selection_business":"LF","evaluation":"PARENT_RUN_BUSINESS_EXACT","only_if_applicable":false,"effect_authority":false,"map_scope":{"module_code":"B2B_CARGAS","entity_type":"UPLOAD_BATCH","maximum_rows_per_source":1000}}'::jsonb,
'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6123',false);
DO $postflight$
DECLARE r jsonb;
BEGIN
 r:=public.lf_skill_h_lf_process_flow_map_v1('{}'::jsonb);
 IF r->>'status' IS DISTINCT FROM 'BLOCKED' THEN RAISE EXCEPTION 'MAP_NEGATIVE_SCOPE_FAILED'; END IF;
 -- Real source direct readback, no registered invocation: this does NOT satisfy A08.
 r:=public.lf_skill_h_lf_process_flow_map_v1('{"execution_id":"EXEC-PROFILE-GATE2-7017AB5FD8F956B2634738A3","business":"LF","mutate":false}'::jsonb);
 IF r->>'status' IS DISTINCT FROM 'MAP_READY_WITH_FINDINGS' OR r->'no_write' IS DISTINCT FROM 'true'::jsonb
 OR r->'production_verified' IS DISTINCT FROM 'false'::jsonb OR jsonb_array_length(r->'screens')<1 OR jsonb_array_length(r->'transitions')<1
 THEN RAISE EXCEPTION 'MAP_SOURCE_READBACK_FAILED:%',r->>'blocking_code'; END IF;
 r:=public.lf_skill_h_lf_process_flow_map_v1('{"execution_id":"EXEC-PROFILE-GATE2-7017AB5FD8F956B2634738A3","module_code":"OUT_OF_SCOPE","mutate":false}'::jsonb);
 IF r->>'blocking_code' IS DISTINCT FROM 'MAP_POLICY_SCOPE_NOT_BOUND' THEN RAISE EXCEPTION 'MAP_FOREIGN_SCOPE_FAILED'; END IF;
END $postflight$;
COMMIT;
