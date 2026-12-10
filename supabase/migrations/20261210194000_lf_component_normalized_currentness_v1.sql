-- #5724 readback correction: preserve normalized evidence and reuse existing proof.
-- No receipt, binding, suite, registry, activation, writer or effect mutation.
BEGIN;
DO $preflight$
DECLARE n integer; train text; role_name text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_component_normalized_currentness_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'LF_COMPONENT_NORMALIZED_CURRENTNESS_TRAIN_REQUIRED'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('lf_component_revision_requirements_v1',0));
 IF md5(pg_get_functiondef('public.lf_qualification_current_v1(text,text,text)'::regprocedure)) IS DISTINCT FROM 'f4211b5b9d18aa177f3ae831917237d6'
 OR md5(pg_get_functiondef('private.lf_component_proof_v1(text,text,text,text,uuid[])'::regprocedure)) IS DISTINCT FROM '752c483ab6e24e00e3df33b120f4d5df'
 OR EXISTS(SELECT 1 FROM pg_proc WHERE oid='private.lf_component_proof_v1(text,text,text,text,uuid[])'::regprocedure AND prosecdef)
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='private.lf_component_proof_v1(text,text,text,text,uuid[])'::regprocedure AND proacl::text='{postgres=X/postgres}')
 THEN RAISE EXCEPTION 'LF_COMPONENT_NORMALIZED_CURRENTNESS_PREIMAGE_DRIFT'; END IF;
 FOREACH role_name IN ARRAY ARRAY['service_role','supabase_read_only_user'] LOOP
  IF NOT has_schema_privilege(role_name,'private','USAGE') OR NOT has_schema_privilege(role_name,'public','USAGE')
   OR EXISTS (SELECT 1 FROM unnest(ARRAY['lf_capability_version_registry','lf_test_requirement_bindings','lf_test_suite_runs','lf_test_suite_cases','lf_test_runs','lf_test_artifacts','lf_qualification_receipts']) t(name)
     WHERE NOT has_table_privilege(role_name,'public.'||t.name,'SELECT'))
   OR NOT has_function_privilege(role_name,'public.lf_test_suite_revision_sha256_v1(text)','EXECUTE')
  THEN RAISE EXCEPTION 'LF_COMPONENT_NORMALIZED_CURRENTNESS_READ_SCOPE_DRIFT:%',role_name; END IF;
 END LOOP;
END $preflight$;
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE q public.lf_qualification_receipts%rowtype; qs text; fp text; sid bigint; req_count int;
BEGIN
 qs:=public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION');
 SELECT count(*) INTO req_count FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256);
 IF req_count=0 THEN RETURN false; END IF;
 SELECT * INTO q FROM public.lf_qualification_receipts
 WHERE subject_type=p_subject_type AND subject_code=p_subject_code AND revision_sha256=p_revision_sha256
   AND lifecycle_state_code=qs AND invalidated_at IS NULL
 ORDER BY qualified_at DESC NULLS LAST,created_at DESC LIMIT 1;
 IF NOT FOUND THEN RETURN false; END IF;
 fp:=public.lf_required_test_suite_fingerprint_v1(p_subject_type,p_subject_code,p_revision_sha256);
 IF q.suite_set_fingerprint IS DISTINCT FROM fp THEN RETURN false; END IF;
 -- Normalized component evidence binds identity at case level, not at
 -- suite-run metadata level. Reuse the exact proof predicate used on issuance.
 IF p_subject_type='CAPABILITY' THEN
   IF q.qualification_authority IS DISTINCT FROM 'LF_COMPONENT_QUALIFICATION_V1'
      OR q.qualified_at IS NULL OR q.classification_fingerprint !~ '^[0-9a-f]{64}
   SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1;
   IF sid IS NULL OR q.classification_fingerprint IS DISTINCT FROM public.lf_strategy_classification_fingerprint_v1(sid) THEN RETURN false; END IF;
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.lf_test_requirement_bindings b
   WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
     AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
     AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256)
     AND NOT EXISTS(
       SELECT 1 FROM public.lf_test_suite_runs sr
       WHERE sr.suite_run_id=ANY(q.suite_run_ids) AND sr.suite_code=b.suite_code AND sr.status='PASSED'
         AND sr.metadata->>'subject_type'=p_subject_type
         AND sr.metadata->>'subject_code'=p_subject_code
         AND sr.metadata->>'revision_sha256'=p_revision_sha256
         AND sr.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1(b.suite_code)
     )
 ) THEN RETURN false; END IF;
 RETURN true;
END $function$

      OR q.suite_run_ids IS NULL THEN RETURN false; END IF;
   RETURN private.lf_component_proof_v1(p_subject_type,p_subject_code,p_revision_sha256,
     q.classification_fingerprint,q.suite_run_ids) IS TRUE;
 END IF;
 IF p_subject_type='STRATEGY' THEN
   SELECT id INTO sid FROM public.lf_strategy_snapshots WHERE snapshot_code=p_subject_code ORDER BY id DESC LIMIT 1;
   IF sid IS NULL OR q.classification_fingerprint IS DISTINCT FROM public.lf_strategy_classification_fingerprint_v1(sid) THEN RETURN false; END IF;
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.lf_test_requirement_bindings b
   WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
     AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
     AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256)
     AND NOT EXISTS(
       SELECT 1 FROM public.lf_test_suite_runs sr
       WHERE sr.suite_run_id=ANY(q.suite_run_ids) AND sr.suite_code=b.suite_code AND sr.status='PASSED'
         AND sr.metadata->>'subject_type'=p_subject_type
         AND sr.metadata->>'subject_code'=p_subject_code
         AND sr.metadata->>'revision_sha256'=p_revision_sha256
         AND sr.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1(b.suite_code)
     )
 ) THEN RETURN false; END IF;
 RETURN true;
END $function$;
-- Same invoker and underlying read privileges. No security definer and no
-- schema, table, writer, reservation, or broad role grants.
GRANT EXECUTE ON FUNCTION private.lf_component_proof_v1(text,text,text,text,uuid[])
 TO service_role,supabase_read_only_user;
DO $verify$
BEGIN
 IF has_function_privilege('anon','private.lf_component_proof_v1(text,text,text,text,uuid[])','EXECUTE')
 OR has_function_privilege('authenticated','private.lf_component_proof_v1(text,text,text,text,uuid[])','EXECUTE')
 THEN RAISE EXCEPTION 'LF_COMPONENT_NORMALIZED_CURRENTNESS_UNSAFE_ACL'; END IF;
END $verify$;
COMMIT;
