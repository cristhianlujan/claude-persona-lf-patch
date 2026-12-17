-- LF #5082: recognize the current Router handoff's explicit promotion denial.
-- Keep the original parent authorization guards and accept the legacy denial
-- only when the current field is absent. Apply exclusively through Merge Train.
DO $skill_update_parent$
DECLARE
  source text;
  patched text;
  acl aclitem[];
  fn constant regprocedure := 'public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)'::regprocedure;
  old_guard constant text := $old$OR v_par.manifest->>'no_promotion' IS DISTINCT FROM 'true'$old$;
  new_guard constant text := $new$OR (CASE WHEN v_par.manifest ? 'promotion_allowed'
         THEN v_par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
         ELSE v_par.manifest->>'no_promotion' IS DISTINCT FROM 'true'
       END)$new$;
BEGIN
  IF (
    SELECT count(*) FROM public.lf_operation_execution e
    WHERE e.operation_code = 'ACTUALIZACION_DB_LF'
      AND e.target_type = 'MIGRATION'
      AND e.status = 'IN_PROGRESS'
      AND e.target_repo = 'cristhianlujan/claude-persona-lf-patch'
      AND e.target_code ~ '^[0-9]{14}_lf_skill_update_parent_promotion_guard_v1$'
      AND e.target_path = 'supabase/migrations/' || e.target_code || '.sql'
      AND e.manifest->>'producer' = 'lf-migration-merge-train'
      AND e.execution_id = concat('EXEC-DB-TRAIN-PR', e.manifest->>'pr', '-', left(e.target_code, 14), '-R', e.manifest->>'train_run_id')
      AND e.manifest#>>'{router_authority_receipt,schema_version}' = 'LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
      AND e.manifest#>>'{router_authority_receipt,producer_ref}' = 'public.lf_router_operation_catalog_match_v1'
      AND e.manifest#>>'{router_authority_receipt,router}' = 'ACT-0001'
      AND e.manifest#>>'{router_authority_receipt,operation_code}' = e.operation_code
      AND e.manifest#>>'{router_authority_receipt,action_code}' = 'UPDATE'
      AND e.manifest#>>'{router_authority_receipt,execution_id}' = e.execution_id
      AND e.manifest#>>'{router_authority_receipt,target_repo}' = e.target_repo
      AND e.manifest#>>'{router_authority_receipt,target_code}' = e.target_code
      AND e.manifest#>>'{router_authority_receipt,target_type}' = e.target_type
      AND e.manifest#>>'{router_authority_receipt,target_path}' = e.target_path
      AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}' = 'true'
      AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$'
  ) <> 1 THEN
    RAISE EXCEPTION 'SKILL_UPDATE_PARENT_TRAIN_RECEIPT_REQUIRED';
  END IF;

  SELECT pg_get_functiondef(fn), proacl INTO STRICT source, acl FROM pg_proc WHERE oid = fn;
  IF md5(source) IS DISTINCT FROM 'b01b64f88593ee67e13bf855d51857c4'
    OR length(source) - length(replace(source, old_guard, '')) <> length(old_guard)
    OR md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure))
      IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11'
  THEN
    RAISE EXCEPTION 'SKILL_UPDATE_PARENT_OPENER_PREIMAGE_DRIFT';
  END IF;

  patched := replace(source, old_guard, new_guard);
  EXECUTE patched;
  IF pg_get_functiondef(fn) IS DISTINCT FROM patched
    OR (SELECT proacl FROM pg_proc WHERE oid = fn) IS DISTINCT FROM acl
  THEN
    RAISE EXCEPTION 'SKILL_UPDATE_PARENT_OPENER_READBACK_DRIFT';
  END IF;
END $skill_update_parent$;
