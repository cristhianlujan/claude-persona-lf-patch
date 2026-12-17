-- C1 foundation: allow a profile as a qualification subject without qualifying it.
-- No data insertion, lifecycle transition, router change or effect authority.
-- Candidate: run isolated PG17 tests before PASE/push/Train.
-- Rebased on 2ed8786a3bb738d6ceb2cddcac39e0616c878032; L2 SQL foundation only.
BEGIN;
DO $train$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
     AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
     AND e.target_code ~ '^[0-9]{14}_lf_profile_qualification_subject_v1$'
     AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
     AND e.manifest->>'producer'='lf-migration-merge-train'
     AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
     AND e.manifest#>>'{router_authority_receipt,schema_version}'='LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
     AND e.manifest#>>'{router_authority_receipt,producer_ref}'='public.lf_router_operation_catalog_match_v1'
     AND e.manifest#>>'{router_authority_receipt,router}'='ACT-0001'
     AND e.manifest#>>'{router_authority_receipt,operation_code}'=e.operation_code
     AND e.manifest#>>'{router_authority_receipt,action_code}'='UPDATE'
     AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
     AND e.manifest#>>'{router_authority_receipt,target_repo}'=e.target_repo
     AND e.manifest#>>'{router_authority_receipt,target_code}'=e.target_code
     AND e.manifest#>>'{router_authority_receipt,target_type}'=e.target_type
     AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
     AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}'='true'
     AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$'
     AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID';
  IF n<>1 THEN RAISE EXCEPTION 'PROFILE_QUAL_SUBJECT_TRAIN_RECEIPT_REQUIRED'; END IF;
  IF (SELECT md5(pg_get_constraintdef(oid)) FROM pg_constraint
      WHERE conrelid='public.lf_qualification_receipts'::regclass
        AND conname='lf_qualification_receipts_subject_type_check') IS DISTINCT FROM '1160a23183f28d4b394ab664f84fff59'
    OR (SELECT md5(pg_get_constraintdef(oid)) FROM pg_constraint
      WHERE conrelid='public.lf_test_requirement_bindings'::regclass
        AND conname='lf_test_requirement_bindings_subject_type_check') IS DISTINCT FROM '23c3718110250d521c4df4bf23813e64'
  THEN RAISE EXCEPTION 'PROFILE_QUAL_SUBJECT_PREIMAGE_DRIFT'; END IF;
  IF to_regprocedure('public.lf_profile_qualification_subject_v1(text)') IS NOT NULL
     OR to_regprocedure('public.lf_profile_creation_integral_readback_v1(text,text)') IS NOT NULL
  THEN RAISE EXCEPTION 'PROFILE_QUAL_SUBJECT_RPC_ALREADY_EXISTS'; END IF;
  IF EXISTS (SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='PERFIL')
     OR EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='PERFIL')
  THEN RAISE EXCEPTION 'PROFILE_QUAL_SUBJECT_UNEXPECTED_EXISTING_ROWS'; END IF;
END $train$;

ALTER TABLE public.lf_test_requirement_bindings
  DROP CONSTRAINT lf_test_requirement_bindings_subject_type_check,
  ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check
    CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL')),
  ADD CONSTRAINT lf_test_requirement_bindings_profile_exact_v1_check CHECK (
    subject_type<>'PERFIL' OR (
      subject_code ~ '^PERFIL-[A-Z0-9]+(-[A-Z0-9]+)*$'
      AND characteristic_code IS NULL
      AND currentness_mode='EXACT_REVISION'
      AND activation_condition='{"type":"ALWAYS"}'::jsonb
    ) IS TRUE
  );

ALTER TABLE public.lf_qualification_receipts
  DROP CONSTRAINT lf_qualification_receipts_subject_type_check,
  ADD CONSTRAINT lf_qualification_receipts_subject_type_check
    CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL')),
  ADD CONSTRAINT lf_qualification_receipts_profile_binding_v1_check CHECK (
    subject_type<>'PERFIL' OR (
      subject_code ~ '^PERFIL-[A-Z0-9]+(-[A-Z0-9]+)*$'
      AND qualification_authority='LF_PROFILE_CREATION_QUALIFICATION_V1'
      AND nullif(btrim(source_execution_id),'') IS NOT NULL
      AND jsonb_typeof(qualification_input)='object'
      AND qualification_input->>'creation_execution_id'=source_execution_id
      AND qualification_input->>'revision_sha256'=revision_sha256
      AND jsonb_typeof(qualification_input->'binding')='object'
      AND qualification_input#>>'{binding,profile_code}'=subject_code
    ) IS TRUE
  ),
  -- Deliberate fail-closed staging: the current generic finalizer does not
  -- support PERFIL. The next governed migration must replace this constraint
  -- atomically with the verified PERFIL finalizer and its actual test suite.
  ADD CONSTRAINT lf_qualification_receipts_profile_prequalification_v1_check
    CHECK (subject_type<>'PERFIL' OR lifecycle_state_code<>'QUAL_QUALIFIED');

-- Read-only consumer of the existing creation operation and evidence ledger.
-- The future creation recorder must bind the EXACT GitHub readback to the
-- VERIFIED source receipt; input fields alone cannot establish this proof.
CREATE FUNCTION public.lf_profile_qualification_subject_v1(p_creation_execution_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE
  e public.lf_operation_execution%rowtype;
  g jsonb; b jsonb; source_id text; ledger private.lf_evidence_ledger_v1%rowtype;
  files jsonb; file_count integer; path_count integer; revision text;
BEGIN
  IF nullif(btrim(p_creation_execution_id),'') IS NULL THEN
    RETURN jsonb_build_object('status','BLOCKED','code','CREATION_EXECUTION_REQUIRED'); END IF;
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_creation_execution_id;
  IF NOT FOUND OR e.operation_code<>'CREACION_PERFIL_LF' OR e.target_type<>'PERFIL'
     OR e.status<>'COMPLETED' OR e.completed_at IS NULL THEN
    RETURN jsonb_build_object('status','BLOCKED','code','DOCUMENTARY_CREATION_NOT_COMPLETED'); END IF;
  IF public.lf_creacion_perfil_lf_no_close_gate(e.execution_id)->>'verdict' IS DISTINCT FROM 'PASS_CLEAN' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','DOCUMENTARY_CREATION_NOT_CLEAN'); END IF;
  SELECT s.evidence_payload INTO g FROM public.lf_operation_execution_steps s
    JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code
      AND j.step_id=s.step_id AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value
    WHERE s.execution_id=e.execution_id AND s.step_id='github_readback';
  IF NOT FOUND OR jsonb_typeof(g) IS DISTINCT FROM 'object' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','GITHUB_READBACK_NOT_VERIFIED'); END IF;
  b:=e.manifest->'integral_delivery_binding';
  source_id:=e.manifest->>'profile_source_receipt_id';
  IF jsonb_typeof(b) IS DISTINCT FROM 'object'
     OR coalesce(source_id,'') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
     OR b->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_CREATION_SOURCE_BINDING_V1'
     OR b->>'profile_code' IS DISTINCT FROM e.target_code
     OR b->>'repo' IS DISTINCT FROM e.target_repo
     OR b->>'repo_path' IS DISTINCT FROM e.target_path
     OR coalesce(b->>'profile_slug','') !~ '^[a-z0-9][a-z0-9_]{0,79}$'
     OR b->>'repo_path' IS DISTINCT FROM 'profiles/'||(b->>'profile_slug')
     OR nullif(btrim(b->>'canonical_profile_key'),'') IS NULL
     OR nullif(btrim(b->>'profile_pack_id'),'') IS NULL
     OR coalesce(b->>'commit_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(b->>'tree_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(b->>'entrypoint_blob_sha','') !~ '^[0-9a-f]{40}$'
     OR coalesce(b->>'artifact_sha256','') !~ '^[0-9a-f]{64}$'
     OR coalesce(b->>'rubric_sha256','') !~ '^[0-9a-f]{64}$'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_BINDING_MISSING_OR_INVALID'); END IF;
  SELECT * INTO ledger FROM private.lf_evidence_ledger_v1 WHERE receipt_id=source_id::uuid;
  IF NOT FOUND OR ledger.verification_state IS DISTINCT FROM 'VERIFIED'
     OR ledger.verified_at IS NULL OR ledger.execution_id IS DISTINCT FROM e.execution_id
     OR ledger.subject_type IS DISTINCT FROM 'PERFIL' OR ledger.subject_ref IS DISTINCT FROM e.target_code
     OR ledger.subject_sha256 IS DISTINCT FROM b->>'artifact_sha256'
     OR ledger.source_head_sha IS DISTINCT FROM b->>'commit_sha'
     OR ledger.receipt_payload->'integral_delivery_binding' IS DISTINCT FROM b
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_LEDGER_RECEIPT_INVALID'); END IF;
  files:=g->'readback_files';
  IF jsonb_typeof(files) IS DISTINCT FROM 'array' OR files IS DISTINCT FROM b->'readback_files'
     OR g->>'repo' IS DISTINCT FROM e.target_repo OR g->>'sha_match_status' IS DISTINCT FROM 'PASS'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_FILE_SET_MISMATCH'); END IF;
  file_count:=jsonb_array_length(files);
  SELECT count(DISTINCT f->>'path') INTO path_count FROM jsonb_array_elements(files) f;
  IF file_count=0 OR file_count<>path_count OR g->>'files_count' IS DISTINCT FROM file_count::text
     OR EXISTS (SELECT 1 FROM jsonb_array_elements(files) f
       WHERE jsonb_typeof(f) IS DISTINCT FROM 'object' OR left(coalesce(f->>'path',''),length(e.target_path)+1) IS DISTINCT FROM e.target_path||'/'
         OR position('..' in coalesce(f->>'path',''))>0 OR coalesce(f->>'file_sha','') !~ '^[0-9a-f]{40}$')
     OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(files) f
       WHERE f->>'path'=e.target_path||'/SKILL.md' AND f->>'file_sha'=b->>'entrypoint_blob_sha')
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_FILE_SET_INVALID'); END IF;
  revision:=encode(extensions.digest(convert_to(b::text,'UTF8'),'sha256'),'hex');
  RETURN jsonb_build_object('status','SUBJECT_RESOLVED','subject_type','PERFIL','subject_code',e.target_code,
    'creation_execution_id',e.execution_id,'revision_sha256',revision,'binding',b,
    'source_receipt_id',source_id,'qualification_authorized',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION public.lf_profile_qualification_subject_v1(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_qualification_subject_v1(text) TO service_role;

-- Real readback, not simulation. No input verdict or caller-supplied flags.
-- Will block until the guarded profile finalizer/real suite are installed.
CREATE FUNCTION public.lf_profile_creation_integral_readback_v1(p_creation_execution_id text,p_candidate_hash text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE s jsonb; q public.lf_qualification_receipts%rowtype;
BEGIN
  s:=public.lf_profile_qualification_subject_v1(p_creation_execution_id);
  IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' THEN RETURN s; END IF;
  IF coalesce(p_candidate_hash,'') !~ '^[0-9a-f]{64}$'
     OR p_candidate_hash IS DISTINCT FROM s#>>'{binding,artifact_sha256}' THEN
    RETURN jsonb_build_object('status','BLOCKED','code','CANDIDATE_HASH_MISMATCH'); END IF;
  SELECT * INTO q FROM public.lf_qualification_receipts
    WHERE subject_type='PERFIL' AND subject_code=s->>'subject_code'
      AND source_execution_id=p_creation_execution_id AND revision_sha256=s->>'revision_sha256'
      AND lifecycle_state_code='QUAL_QUALIFIED' AND invalidated_at IS NULL AND qualified_at IS NOT NULL
      AND qualification_input->'binding'=s->'binding'
    ORDER BY qualified_at DESC,created_at DESC LIMIT 1;
  IF NOT FOUND OR public.lf_qualification_current_v1('PERFIL',s->>'subject_code',s->>'revision_sha256') IS NOT TRUE
     OR q.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_QUALIFICATION_NOT_CURRENT',
      'subject',s,'effect_authority',false); END IF;
  -- Readiness is never authorization. Actual formalization and lifecycle
  -- transition require a separate governed migration re-resolving this source.
  RETURN jsonb_build_object('status','QUALIFICATION_CURRENT','subject',s,
    'qualification_id',q.qualification_id,'suite_set_fingerprint',q.suite_set_fingerprint,
    'effect_authority',false,'formalization_verified',false);
END $fn$;
REVOKE ALL ON FUNCTION public.lf_profile_creation_integral_readback_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_creation_integral_readback_v1(text,text) TO service_role;

COMMIT;
