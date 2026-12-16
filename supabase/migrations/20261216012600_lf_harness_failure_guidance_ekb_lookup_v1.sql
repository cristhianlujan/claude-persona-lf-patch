-- D07: qualify existing EKB lookup expansion; no new RPC, grants, or data writes.
BEGIN;
DO $guard$
DECLARE train text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_failure_guidance_ekb_lookup_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_FAILURE_GUIDANCE_EKB_LOOKUP_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.lf_harness_current_failure_guidance_v1(text,text)'::regprocedure) IS DISTINCT FROM '37dadd91b1e8a9aaa6ce7a5794a417c6'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_harness_recovery_plan_v1(text)'::regprocedure) IS DISTINCT FROM 'd344e5fddcd2934270445fc15b1384fa'
 THEN RAISE EXCEPTION 'HARNESS_FAILURE_GUIDANCE_EKB_LOOKUP_SOURCE_DRIFT'; END IF;
END $guard$;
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
   -- Match only structured diagnostics from the same immutable attempt or
   -- its registered detector. EKB hits are candidates, never repair authority.
   SELECT coalesce(jsonb_agg(z.item ORDER BY z.code),'[]'::jsonb) INTO known FROM (
    SELECT k.codigo AS code,jsonb_build_object('code',k.codigo,'finding_ref','supabase://private/lf_operation_step_attempts_v1/'||a.attempt_id,
     'knowledge_ref','supabase://public/lf_error_knowledge/'||k.codigo,
     'knowledge_sha256',private.lf_sha256_jsonb_v1(jsonb_build_object('code',k.codigo,'pattern',k.patron,'prevention',k.prevencion,'validation',k.validacion,
      'cause',k.causa_raiz,'state',k.estado,'source_ref',k.source_ref,'detector_regex',CASE WHEN m.detector_match THEN p.pattern_regex END)),
     'match_basis',CASE WHEN m.detector_match THEN 'REGISTERED_DETECTOR' WHEN m.code_match THEN 'REPORTED_CODE' ELSE 'REPORTED_PATTERN' END,
     'semantic_applicability','REQUIRES_CURRENT_JUDGMENT') item
    FROM public.lf_error_knowledge k LEFT JOIN private.lf_harness_evidence_integrity_patterns_v1 p ON p.code=k.codigo AND p.active
    CROSS JOIN LATERAL (SELECT
     p.code IS NOT NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(a.evidence_integrity_findings)='array' THEN a.evidence_integrity_findings ELSE '[]'::jsonb END) v WHERE v->>'code'=k.codigo) AS detector_match,
     (codes ? k.codigo OR (jsonb_typeof(x.evidence_payload->'error_code')='string' AND x.evidence_payload->>'error_code'=k.codigo)) AS code_match,
     (nullif(btrim(k.patron),'') IS NOT NULL AND (codes ? k.patron OR (jsonb_typeof(x.evidence_payload->'error_pattern')='string' AND x.evidence_payload->>'error_pattern'=k.patron))) AS pattern_match) m
    WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO') AND nullif(btrim(k.source_ref),'') IS NOT NULL
     AND (SELECT count(*) FROM public.lf_error_knowledge q WHERE q.codigo=k.codigo)=1
     AND (m.detector_match OR m.code_match OR m.pattern_match)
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

DO $verify$
BEGIN
 IF has_function_privilege('anon','private.lf_harness_current_failure_guidance_v1(text,text)','EXECUTE')
 OR has_function_privilege('authenticated','private.lf_harness_current_failure_guidance_v1(text,text)','EXECUTE')
 OR has_function_privilege('service_role','private.lf_harness_current_failure_guidance_v1(text,text)','EXECUTE')
 OR has_function_privilege('anon','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.lf_harness_recovery_plan_v1(text)','EXECUTE')
 THEN RAISE EXCEPTION 'HARNESS_FAILURE_GUIDANCE_EKB_LOOKUP_ACL_DRIFT'; END IF;
END $verify$;
COMMIT;
