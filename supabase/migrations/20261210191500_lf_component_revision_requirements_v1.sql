-- Governed component qualification: revision-scoped requirements, not a new registry.
-- #5687 / 7597519760. No binding changes, qualification issuance, CURRENT or effects.
BEGIN;
DO $preflight$
DECLARE n integer; train text; p record;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
     AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_component_revision_requirements_v1$'
     AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
     AND e.manifest->>'producer'='lf-migration-merge-train'
     AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'LF_COMPONENT_REVISION_REQUIREMENTS_TRAIN_REQUIRED';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('lf_component_revision_requirements_v1',0));
  FOR p IN SELECT * FROM (VALUES ('public.lf_required_test_suite_fingerprint_v1(text,text)','9423787ccf74b11e56967c0212be71b2'),
      ('public.lf_qualification_current_v1(text,text,text)','f37955624830424a6cdc5328c8d032ce'),
      ('private.lf_component_proof_v1(text,text,text,text,uuid[])','dabdb8cc297a19e39c665549387c51b3'),
      ('private.lf_component_qualify_v1(text,text,text,uuid[],text)','89f0556bdce356231f6530d733ae9765'),
      ('public.lf_test_requirement_applies_v1(text,text,text)','b4fe825aa2b2c4d094d9680e7c80d89b'),
      ('private.lf_component_qualification_guard_v1()','4b863a16307bce0aab656521ff5cf762')) AS v(signature,digest)
  LOOP
    IF md5(pg_get_functiondef(to_regprocedure(p.signature))) IS DISTINCT FROM p.digest THEN
      RAISE EXCEPTION 'LF_COMPONENT_REVISION_REQUIREMENTS_PREIMAGE_DRIFT:%',p.signature;
    END IF;
  END LOOP;
  IF to_regprocedure('public.lf_test_requirement_applies_v1(text,text,text,text)') IS NOT NULL
     OR to_regprocedure('public.lf_required_test_suite_fingerprint_v1(text,text,text)') IS NOT NULL
     OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.lf_test_requirement_bindings'::regclass AND conname='lf_capability_requirement_exact_v1'
       AND pg_get_constraintdef(oid) LIKE '%"ALWAYS"%')
  THEN RAISE EXCEPTION 'LF_COMPONENT_REVISION_REQUIREMENTS_PREIMAGE_DRIFT:binding'; END IF;
END $preflight$;
-- Existing obligations remain ALWAYS unless an explicitly governed migration
-- restricts an individual binding to its intended immutable component revision.
ALTER TABLE public.lf_test_requirement_bindings
 DROP CONSTRAINT lf_capability_requirement_exact_v1,
 ADD CONSTRAINT lf_capability_requirement_exact_v1 CHECK (
   subject_type<>'CAPABILITY' OR (
     subject_code ~ '^[A-Z][A-Z0-9_]*$' AND characteristic_code IS NULL
     AND currentness_mode='EXACT_REVISION' AND min_pass_rate=1 AND false_pass_tolerance=0
     AND (activation_condition='{"type":"ALWAYS"}'::jsonb OR (
       activation_condition->>'type'='COMPONENT_REVISION_EXACT'
       AND activation_condition->>'revision_sha256' ~ '^[0-9a-f]{64}$'
       AND activation_condition - ARRAY['type','revision_sha256']='{}'::jsonb
     ))
   ) IS TRUE
 );
CREATE FUNCTION public.lf_test_requirement_applies_v1(p_binding_code text,p_subject_type text,p_subject_code text,p_revision_sha256 text)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,public AS $fn$
  SELECT CASE WHEN p_subject_type IS DISTINCT FROM 'CAPABILITY' THEN
    public.lf_test_requirement_applies_v1(p_binding_code,p_subject_type,p_subject_code)
  ELSE (p_revision_sha256 ~ '^[0-9a-f]{64}$' AND EXISTS(
    SELECT 1 FROM public.lf_test_requirement_bindings b
    JOIN public.lf_capability_version_registry v ON v.capability_code=b.subject_code AND v.manifest_sha256=p_revision_sha256
    WHERE b.binding_code=p_binding_code AND b.subject_type=p_subject_type AND b.subject_code=p_subject_code
      AND (b.activation_condition='{"type":"ALWAYS"}'::jsonb OR
        b.activation_condition=jsonb_build_object('type','COMPONENT_REVISION_EXACT','revision_sha256',p_revision_sha256))
  )) IS TRUE END
$fn$;
-- The same fingerprint formula preserves historical receipts; the new argument
-- changes only the set of applicable binding rows, not their identity or hash.
CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(p_subject_type text, p_subject_code text, p_revision_sha256 text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE v text;
BEGIN
 SELECT string_agg(b.binding_code||':'||b.suite_code||'@'||public.lf_test_suite_revision_sha256_v1(b.suite_code)||':'||b.currentness_mode||':'||b.min_pass_rate::text||':'||b.false_pass_tolerance::text||':'||b.independent_review_required::text,'|' ORDER BY b.binding_code)
 INTO v
 FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code,p_revision_sha256);
 RETURN encode(extensions.digest(convert_to(coalesce(v,''),'UTF8'),'sha256'),'hex');
END $function$;
CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(p_subject_type text, p_subject_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE v text;
BEGIN
 IF p_subject_type='CAPABILITY' AND EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings b WHERE b.subject_type=p_subject_type AND b.subject_code=p_subject_code AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp() AND b.activation_condition->>'type'='COMPONENT_REVISION_EXACT') THEN
   RAISE EXCEPTION 'LF_COMPONENT_REVISION_REQUIRED';
 END IF;
 SELECT string_agg(b.binding_code||':'||b.suite_code||'@'||public.lf_test_suite_revision_sha256_v1(b.suite_code)||':'||b.currentness_mode||':'||b.min_pass_rate::text||':'||b.false_pass_tolerance::text||':'||b.independent_review_required::text,'|' ORDER BY b.binding_code)
 INTO v
 FROM public.lf_test_requirement_bindings b
 WHERE b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
   AND b.subject_type=p_subject_type AND (b.subject_code='*' OR b.subject_code=p_subject_code)
   AND public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject_code);
 RETURN encode(extensions.digest(convert_to(coalesce(v,''),'UTF8'),'sha256'),'hex');
END $function$;
CREATE OR REPLACE FUNCTION private.lf_component_proof_v1(p_subject_type text, p_subject text, p_revision text, p_contract text, p_suite_runs uuid[])
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  WITH requirements AS MATERIALIZED (
    SELECT b.suite_code, b.independent_review_required, b.rollback_required,
      public.lf_test_suite_revision_sha256_v1(b.suite_code) AS suite_revision
      FROM public.lf_test_requirement_bindings b
     WHERE b.subject_type=p_subject_type AND b.subject_code=p_subject
       AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
       AND (p_subject_type<>'CAPABILITY' OR public.lf_test_requirement_applies_v1(b.binding_code,p_subject_type,p_subject,p_revision))
  ), proven AS (
    SELECT s.suite_run_id, s.suite_code
      FROM requirements b JOIN public.lf_test_suite_runs s USING (suite_code)
     WHERE s.suite_run_id=ANY(p_suite_runs)
       AND b.independent_review_required IS FALSE AND b.rollback_required IS FALSE
       AND s.status='PASSED' AND s.tests_total>=2 AND s.tests_passed=s.tests_total
       AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0
       AND s.executor_type='GITHUB_ACTIONS_NORMALIZED_CI' AND s.commit_sha ~ '^[0-9a-f]{40}$'
       AND s.manifest->'exact_case_set'='true'::jsonb
       AND s.manifest->>'external_ci_evidence_sha256' ~ '^[0-9a-f]{64}$'
       AND s.metadata->>'recorder'='lf_record_external_ci_suite_evidence_v1'
       AND EXISTS (SELECT 1 FROM public.lf_test_artifacts a WHERE a.suite_run_id=s.suite_run_id
         AND a.artifact_type='CI_RUN' AND a.sha256=s.manifest->>'external_ci_evidence_sha256'
         AND a.storage_ref=s.manifest->>'source_ref')
       -- Every active case of the suite must have been executed in this run;
       -- tests_total alone is self-reported by the run.
       AND NOT EXISTS (SELECT 1 FROM public.lf_test_suite_cases c2
         WHERE c2.suite_code=s.suite_code AND c2.status IN ('CANDIDATO','ACTIVE','VIGENTE')
           AND NOT EXISTS (SELECT 1 FROM public.lf_test_runs t2
             WHERE t2.suite_run_id=s.suite_run_id AND t2.suite_code=s.suite_code AND t2.test_code=c2.test_code))
       AND (
         SELECT count(DISTINCT t.test_code)=s.tests_total
           AND count(*)=s.tests_total
           AND bool_and((t.status='PASS' AND t.commit_sha=s.commit_sha
             AND t.actual_output->>'subject_code'=p_subject
             AND t.actual_output->>'revision_sha256'=p_revision
             AND t.actual_output->>'contract_sha256'=p_contract
             AND t.actual_output->>'suite_revision_sha256'=b.suite_revision
             AND t.evidence_payload->>'external_ci_evidence_sha256'=s.manifest->>'external_ci_evidence_sha256') IS TRUE)
           AND bool_or(c.metadata->>'qualification_role'='POSITIVE')
           AND bool_or(c.metadata->>'qualification_role'='NEGATIVE')
         FROM public.lf_test_runs t JOIN public.lf_test_suite_cases c USING (suite_code,test_code)
         WHERE t.suite_run_id=s.suite_run_id AND t.suite_code=s.suite_code
           AND c.status IN ('CANDIDATO','ACTIVE','VIGENTE')
       )
  )
  SELECT EXISTS (SELECT 1 FROM requirements)
    AND cardinality(p_suite_runs)=(SELECT count(*) FROM proven)
    AND NOT EXISTS (SELECT 1 FROM requirements b
      WHERE (SELECT count(*) FROM proven p WHERE p.suite_code=b.suite_code)<>1);
$function$;
CREATE OR REPLACE FUNCTION private.lf_component_qualify_v1(p_type text, p_code text, p_revision text, p_suite_runs uuid[], p_train text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
  contract_sha text;
  subject_ref text;
  subject_type text;
  qualified uuid;
BEGIN
  IF NOT private.lf_component_train_authorized_v1(p_train,'QUALIFY',p_type,p_revision) THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED';
  END IF;
  IF p_type='CAPABILITY' THEN
    subject_type := 'CAPABILITY';
    subject_ref := 'supabase://public/lf_capability_version_registry/'||p_code;
    SELECT private.lf_component_digest_v1(v.manifest->'contract') INTO contract_sha
      FROM public.lf_capability_version_registry v
      JOIN public.lf_capability_registry c USING (capability_code)
      WHERE v.capability_code=p_code AND v.manifest_sha256=p_revision
        AND v.release_state='RELEASED' AND c.status='ACTIVE'
        AND jsonb_typeof(v.manifest->'contract')='object';
  ELSE
    subject_ref := 'supabase://private/lf_component_revisions_v1/'||p_type||'/'||p_code;
    SELECT qualification_subject_type INTO STRICT subject_type
      FROM private.lf_component_types_v1 WHERE component_type=p_type;
    SELECT contract_sha256 INTO STRICT contract_sha FROM private.lf_component_revisions_v1
      WHERE component_type=p_type AND component_code=p_code AND revision_sha256=p_revision;
    IF private.lf_component_compatibility_v1(p_type,p_code,p_revision)->'compatible' IS DISTINCT FROM 'true'::jsonb THEN
      RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
    END IF;
  END IF;
  IF contract_sha IS NULL
     OR private.lf_component_proof_v1(subject_type,p_code,p_revision,contract_sha,p_suite_runs) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_COMPONENT_QUALIFICATION_PROOF_INVALID';
  END IF;
  INSERT INTO public.lf_qualification_receipts
    (subject_type,subject_code,subject_ref,revision_sha256,classification_fingerprint,
     suite_set_fingerprint,suite_run_ids,source_execution_id,qualification_authority,created_by_execution_id,qualification_input)
    VALUES (subject_type,p_code,subject_ref,p_revision,contract_sha,
      public.lf_required_test_suite_fingerprint_v1(subject_type,p_code,p_revision),p_suite_runs,p_train,'LF_COMPONENT_QUALIFICATION_V1',p_train,
      jsonb_build_object('schema_version','LF_COMPONENT_QUALIFICATION_INPUT_V1','component_type',p_type,'component_code',p_code,
        'revision_sha256',p_revision,'contract_sha256',contract_sha,'train_execution_id',p_train))
    RETURNING qualification_id INTO qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'START_QUALIFICATION'),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  UPDATE public.lf_qualification_receipts SET lifecycle_state_code=public.lf_lifecycle_resolve_transition_v1(
    'QUALIFICATION_LIFECYCLE',lifecycle_state_code,'PASS_QUALIFICATION'),qualified_at=clock_timestamp(),updated_by_execution_id=p_train
    WHERE qualification_id=qualified;
  RETURN qualified;
END $function$;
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
-- New overloads are read-only invoker functions, no elevation or new writer.
GRANT EXECUTE ON FUNCTION public.lf_test_requirement_applies_v1(text,text,text,text),
 public.lf_required_test_suite_fingerprint_v1(text,text,text) TO PUBLIC,anon,authenticated,service_role;
COMMIT;
