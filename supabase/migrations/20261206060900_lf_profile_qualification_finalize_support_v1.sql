-- Candidate L3 v2-R1, main fc63378b79f43c6a7a522d4a8a6ed996bf522f6e.
-- Install only after L2 #5094, isolated PG17 replay and governed review-mode resolution.
-- Filename proposed: <version>_lf_profile_qualification_finalize_support_v1.sql.
-- No profile or qualification is inserted by this installation migration.
BEGIN;
DO $install$
BEGIN
  IF (SELECT count(*) FROM public.lf_operation_execution e
    WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND e.target_code ~ '^[0-9]{14}_lf_profile_qualification_finalize_support_v1$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
      AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID') <> 1
  THEN RAISE EXCEPTION 'PROFILE_FINALIZER_INSTALL_TRAIN_REQUIRED'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)'::regprocedure)
    IS DISTINCT FROM 'f933db8760ef77d097623c21bf5befa2'
  THEN RAISE EXCEPTION 'PROFILE_FINALIZER_PREIMAGE_DRIFT'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.lf_qualification_receipts'::regclass
    AND conname='lf_qualification_receipts_profile_prequalification_v1_check' AND convalidated)
  THEN RAISE EXCEPTION 'PROFILE_FINALIZER_L2_REQUIRED'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_qualification_subject_v1(text)'))
    IS DISTINCT FROM 'd779850a0ed753b35ea237de9d8799e0'
    OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_creation_integral_readback_v1(text,text)'))
    IS DISTINCT FROM '1c5261006f543fe1a4781683d10722f3'
  THEN RAISE EXCEPTION 'PROFILE_FINALIZER_L2_RPC_PREIMAGE_DRIFT'; END IF;
  IF EXISTS (SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='PERFIL')
    OR EXISTS (SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='PERFIL')
  THEN RAISE EXCEPTION 'PROFILE_FINALIZER_UNEXPECTED_PROFILE_ROWS'; END IF;
END $install$;

-- Reuse the existing canonical Train execution receipt. The caller is the
-- migration owner, not a service-role endpoint. The per-profile apply migration
-- must contain the exact qualification and reviewer identities as literals.
CREATE FUNCTION private.lf_profile_qualification_train_ok_v1(p_id text)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog','public' AS $fn$
SELECT current_user=(SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
 AND EXISTS (SELECT 1 FROM public.lf_operation_execution e
 WHERE e.execution_id=p_id AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_[a-z0-9_]+$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID');
$fn$;
REVOKE ALL ON FUNCTION private.lf_profile_qualification_train_ok_v1(text) FROM PUBLIC,anon,authenticated,service_role;

-- Read-only: freeze the persisted suite/case set and RAW results for the
-- exact creation. No caller-provided PASS, no placeholder cases, no score.
-- New producer contract: each case has a VERIFIED EVIDENCE_LEDGER receipt
-- of kind PROFILE_CASE_EXECUTION, bound to the canonical case payload below.
CREATE FUNCTION public.lf_profile_qualification_bundle_v1(p_id uuid,p_phase text DEFAULT 'PRE')
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE q public.lf_qualification_receipts%rowtype; s jsonb; expected_suites text[];
  observed_suites text[]; sr public.lf_test_suite_runs%rowtype;
  c public.lf_test_suite_cases%rowtype; t public.lf_test_runs%rowtype;
  ev private.lf_evidence_ledger_v1%rowtype; receipt_text text; binding jsonb; digest text;
  items jsonb:='[]'::jsonb; count_cases integer;
BEGIN
  IF p_phase IS NULL OR p_phase NOT IN ('PRE','POST','CURRENT') THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_QUALIFICATION_PHASE_INVALID'); END IF;
  SELECT * INTO q FROM public.lf_qualification_receipts WHERE qualification_id=p_id;
  IF NOT FOUND OR q.subject_type IS DISTINCT FROM 'PERFIL' OR (p_phase='CURRENT' AND q.lifecycle_state_code IS DISTINCT FROM 'QUAL_QUALIFIED')
    OR (p_phase IN ('PRE','POST') AND q.lifecycle_state_code IS DISTINCT FROM 'QUAL_QUALIFYING')
    OR q.invalidated_at IS NOT NULL OR (p_phase='CURRENT' AND q.qualified_at IS NULL) THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_QUALIFICATION_NOT_STAGED'); END IF;
  s:=public.lf_profile_qualification_subject_v1(q.source_execution_id);
  IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR s->>'subject_code' IS DISTINCT FROM q.subject_code
    OR s->>'revision_sha256' IS DISTINCT FROM q.revision_sha256 OR s->'binding' IS DISTINCT FROM q.qualification_input->'binding'
    OR public.lf_required_test_suite_fingerprint_v1('PERFIL',q.subject_code) IS DISTINCT FROM q.suite_set_fingerprint
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_QUALIFICATION_SOURCE_OR_SUITE_STALE'); END IF;
  SELECT array_agg(DISTINCT b.suite_code ORDER BY b.suite_code) INTO expected_suites
    FROM public.lf_test_requirement_bindings b WHERE b.subject_type='PERFIL' AND b.subject_code=q.subject_code
    AND b.status='ACTIVE' AND b.required AND b.effective_from<=clock_timestamp()
    AND public.lf_test_requirement_applies_v1(b.binding_code,'PERFIL',q.subject_code);
  IF coalesce(cardinality(expected_suites),0)=0 OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings b
    WHERE b.subject_type='PERFIL' AND b.subject_code=q.subject_code AND b.status='ACTIVE' AND b.required
      AND b.effective_from<=clock_timestamp() AND (b.independent_review_required IS NOT TRUE OR b.min_pass_rate IS DISTINCT FROM 1::numeric OR b.false_pass_tolerance IS DISTINCT FROM 0))
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_REQUIRED_SUITE_POLICY_MISSING'); END IF;
  SELECT array_agg(sr0.suite_code ORDER BY sr0.suite_code) INTO observed_suites FROM public.lf_test_suite_runs sr0 WHERE sr0.suite_run_id=ANY(q.suite_run_ids);
  IF observed_suites IS DISTINCT FROM expected_suites OR cardinality(q.suite_run_ids) IS DISTINCT FROM cardinality(expected_suites)
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SUITE_SET_INCOMPLETE'); END IF;
  FOR sr IN SELECT * FROM public.lf_test_suite_runs WHERE suite_run_id=ANY(q.suite_run_ids) ORDER BY suite_code LOOP
    IF (p_phase='PRE' AND sr.status IS DISTINCT FROM 'REVIEW_REQUIRED')
      OR (p_phase IN ('POST','CURRENT') AND sr.status IS DISTINCT FROM 'PASSED') OR sr.execution_id IS DISTINCT FROM q.source_execution_id
      OR sr.commit_sha IS DISTINCT FROM s#>>'{binding,commit_sha}'
      OR sr.metadata->>'subject_type' IS DISTINCT FROM 'PERFIL' OR sr.metadata->>'subject_code' IS DISTINCT FROM q.subject_code
      OR sr.metadata->>'revision_sha256' IS DISTINCT FROM q.revision_sha256
      OR sr.metadata->>'suite_revision_sha256' IS DISTINCT FROM public.lf_test_suite_revision_sha256_v1(sr.suite_code)
    THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SUITE_RUN_BINDING_INVALID'); END IF;
    SELECT count(*) INTO count_cases FROM public.lf_test_suite_cases WHERE suite_code=sr.suite_code AND status='ACTIVE';
    IF count_cases=0 OR count_cases<>(SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sr.suite_run_id)
      OR sr.tests_total IS DISTINCT FROM count_cases
      OR (p_phase='PRE' AND (sr.tests_review_required IS DISTINCT FROM count_cases OR sr.tests_passed IS DISTINCT FROM 0))
      OR (p_phase IN ('POST','CURRENT') AND (sr.tests_review_required IS DISTINCT FROM 0 OR sr.tests_passed IS DISTINCT FROM count_cases))
      OR sr.tests_failed IS DISTINCT FROM 0 OR sr.tests_blocked IS DISTINCT FROM 0
    THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_CASE_SET_INCOMPLETE'); END IF;
    FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code=sr.suite_code AND status='ACTIVE' ORDER BY test_order,test_code LOOP
      SELECT * INTO t FROM public.lf_test_runs WHERE suite_run_id=sr.suite_run_id AND test_code=c.test_code;
      IF NOT FOUND OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sr.suite_run_id AND test_code=c.test_code)<>1
        OR (p_phase='PRE' AND t.status IS DISTINCT FROM 'REVIEW_REQUIRED')
        OR (p_phase IN ('POST','CURRENT') AND t.status IS DISTINCT FROM 'PASS') OR t.execution_id IS DISTINCT FROM q.source_execution_id
        OR t.suite_code IS DISTINCT FROM sr.suite_code OR t.commit_sha IS DISTINCT FROM sr.commit_sha
        OR t.input_payload IS DISTINCT FROM c.input_payload OR t.expected_output IS DISTINCT FROM c.expected_output
        OR jsonb_typeof(t.actual_output->'raw_output') IS DISTINCT FROM 'object' OR t.actual_output->'raw_output'='{}'::jsonb
        OR t.started_at IS NULL OR t.completed_at IS NULL OR t.completed_at<t.started_at
        OR jsonb_typeof(t.metadata->'llm_identity') IS DISTINCT FROM 'object'
        OR nullif(btrim(t.metadata#>>'{llm_identity,model}'),'') IS NULL
        OR nullif(btrim(t.metadata#>>'{llm_identity,provider}'),'') IS NULL
        OR coalesce(t.metadata#>>'{llm_identity,executor_mode}','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
        OR (p_phase IN ('POST','CURRENT') AND (t.actual_output->>'materialized_by' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'
          OR t.actual_output->>'reviewer_execution_id' IS NULL))
      THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_CASE_RAW_OR_BINDING_INVALID','test_code',c.test_code); END IF;
      binding:=jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V1','profile_code',q.subject_code,
        'creation_execution_id',q.source_execution_id,'revision_sha256',q.revision_sha256,'rubric_sha256',s#>>'{binding,rubric_sha256}',
        'suite_code',sr.suite_code,'suite_revision_sha256',sr.metadata->>'suite_revision_sha256',
        'test_code',t.test_code,'test_run_id',t.test_run_id,'llm_identity',t.metadata->'llm_identity',
        'input_sha256',encode(extensions.digest(convert_to(t.input_payload::text,'UTF8'),'sha256'),'hex'),
        'raw_sha256',encode(extensions.digest(convert_to((t.actual_output->'raw_output')::text,'UTF8'),'sha256'),'hex'));
      digest:=encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex');
      receipt_text:=t.evidence_payload->>'profile_case_receipt_id';
      IF coalesce(receipt_text,'') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_CASE_RECEIPT_MISSING'); END IF;
      SELECT * INTO ev FROM private.lf_evidence_ledger_v1 WHERE receipt_id=receipt_text::uuid;
      IF NOT FOUND OR ev.verification_state IS DISTINCT FROM 'VERIFIED' OR ev.verified_at IS NULL
        OR ev.capability_code IS DISTINCT FROM 'EVIDENCE_LEDGER' OR ev.receipt_kind IS DISTINCT FROM 'PROFILE_CASE_EXECUTION'
        OR ev.execution_id IS DISTINCT FROM q.source_execution_id OR ev.subject_type IS DISTINCT FROM 'PERFIL'
        OR ev.subject_ref IS DISTINCT FROM q.subject_code||'/'||t.test_run_id::text OR ev.subject_sha256 IS DISTINCT FROM digest
        OR ev.source_head_sha IS DISTINCT FROM sr.commit_sha OR ev.receipt_payload->'profile_case_binding' IS DISTINCT FROM binding
        OR ev.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
        OR ev.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
      THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_CASE_RECEIPT_INVALID'); END IF;
      items:=items||jsonb_build_array(binding||jsonb_build_object('receipt_id',ev.receipt_id,'receipt_sha256',ev.receipt_sha256));
    END LOOP;
  END LOOP;
  binding:=jsonb_build_object('schema_version','LF_PROFILE_QUALIFICATION_BUNDLE_V1','qualification_id',q.qualification_id,
    'profile_code',q.subject_code,'creation_execution_id',q.source_execution_id,'revision_sha256',q.revision_sha256,
    'suite_set_fingerprint',q.suite_set_fingerprint,'cases',items);
  RETURN jsonb_build_object('status','READY_FOR_REVIEW','bundle',binding,'bundle_sha256',
    encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'),'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION public.lf_profile_qualification_bundle_v1(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_qualification_bundle_v1(uuid,text) TO service_role;

-- Independent finalizer candidate: do not label same-context QUALITY_PACK independent.
-- Preserve current controls; governed non-independent profile mode remains required.
CREATE FUNCTION private.lf_profile_qualification_review_ready_v1(p_id uuid,p_reviewer text,p_review jsonb,p_phase text)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog','public','private' AS $fn$
DECLARE q public.lf_qualification_receipts%rowtype; b jsonb; ev private.lf_evidence_ledger_v1%rowtype; rid text; decision_rid text;
BEGIN
  SELECT * INTO q FROM public.lf_qualification_receipts WHERE qualification_id=p_id;
  IF NOT FOUND THEN RETURN false; END IF;
  IF p_phase='CURRENT' THEN
    IF q.independent_review_ref IS DISTINCT FROM p_review OR q.updated_by_execution_id IS DISTINCT FROM p_reviewer
      OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=p_review->>'train_execution_id'
        AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='COMPLETED' AND e.completed_at IS NOT NULL
        AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_[a-z0-9_]+$'
        AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
        AND e.manifest#>>'{closure_evidence,parity}'='PASS'
        AND e.manifest#>>'{closure_evidence,merge_sha}' ~ '^[0-9a-f]{40}$'
        AND e.manifest#>>'{closure_evidence,train_run_id}'=e.manifest->>'train_run_id'
        AND e.manifest#>>'{closure_evidence,ledger,version}'=left(e.target_code,14)
        AND e.manifest#>>'{closure_evidence,ledger,name}'=substring(e.target_code from 16)) THEN RETURN false; END IF;
  ELSIF private.lf_profile_qualification_train_ok_v1(p_review->>'train_execution_id') IS NOT TRUE THEN RETURN false; END IF;
  b:=public.lf_profile_qualification_bundle_v1(p_id,p_phase);
  IF b->>'status' IS DISTINCT FROM 'READY_FOR_REVIEW' OR p_review->>'profile_bundle_sha256' IS DISTINCT FROM b->>'bundle_sha256'
    OR p_review->>'review_type' IS DISTINCT FROM 'INDEPENDENT_REVIEW' OR p_reviewer IS NOT DISTINCT FROM q.source_execution_id
    OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p_reviewer
      AND operation_code='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' AND status='COMPLETED' AND completed_at IS NOT NULL)
    OR NOT EXISTS (SELECT 1 FROM public.v_lf_operation_execution_judge WHERE execution_id=p_reviewer
      AND judge_result='PASS' AND required_steps>0 AND required_steps_pass=required_steps)
  THEN RETURN false; END IF;
  rid:=p_review->>'review_receipt_id';
  IF coalesce(rid,'') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN RETURN false; END IF;
  SELECT * INTO ev FROM private.lf_evidence_ledger_v1 WHERE receipt_id=rid::uuid;
  IF NOT FOUND OR ev.verification_state IS DISTINCT FROM 'VERIFIED' OR ev.verified_at IS NULL
    OR ev.capability_code IS DISTINCT FROM 'INDEPENDENT_ASSURANCE' OR ev.receipt_kind IS DISTINCT FROM 'INDEPENDENT_REVIEW_RECEIPT'
    OR ev.execution_id IS DISTINCT FROM p_reviewer OR ev.subject_type IS DISTINCT FROM 'PERFIL'
    OR ev.subject_ref IS DISTINCT FROM q.subject_code||'/qualification/'||p_id::text OR ev.subject_sha256 IS DISTINCT FROM b->>'bundle_sha256'
    OR ev.source_head_sha IS DISTINCT FROM q.qualification_input#>>'{binding,commit_sha}' OR ev.receipt_payload->>'verdict' IS DISTINCT FROM 'PASS'
    OR ev.verification_payload->>'producer_execution_id' IS DISTINCT FROM q.source_execution_id
    OR ev.verification_payload->>'reviewer_execution_id' IS DISTINCT FROM p_reviewer
    OR ev.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
    OR ev.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
    OR (p_phase IN ('POST','CURRENT') AND EXISTS (SELECT 1 FROM public.lf_test_runs tr WHERE tr.suite_run_id=ANY(q.suite_run_ids)
      AND tr.actual_output->>'reviewer_execution_id' IS DISTINCT FROM p_reviewer))
  THEN RETURN false; END IF;
  decision_rid:=ev.receipt_payload->>'review_record_receipt_id';
  IF decision_rid IS DISTINCT FROM ev.verification_payload->>'review_record_receipt_id'
    OR coalesce(decision_rid,'') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 d WHERE d.receipt_id=decision_rid::uuid
    AND d.verification_state='VERIFIED' AND d.verified_at IS NOT NULL AND d.capability_code='INDEPENDENT_ASSURANCE'
    AND d.receipt_kind='REVIEW_DECISION' AND d.execution_id=ev.execution_id AND d.subject_type=ev.subject_type
    AND d.subject_ref=ev.subject_ref AND d.subject_sha256=ev.subject_sha256 AND d.source_head_sha=ev.source_head_sha
    AND d.receipt_payload->>'verdict'='PASS' AND d.verification_payload->>'producer_execution_id'=q.source_execution_id
    AND d.verification_payload->>'reviewer_execution_id'=p_reviewer)
  THEN RETURN false; END IF;
  -- All cases must have an actual persisted strict PASS, bound to RAW and bundle.
  RETURN NOT EXISTS(SELECT 1 FROM jsonb_array_elements(b#>'{bundle,cases}') c
    WHERE NOT EXISTS (SELECT 1 FROM public.lf_test_judge_results j WHERE j.test_run_id=(c->>'test_run_id')::uuid
      AND j.created_by_execution_id=p_reviewer AND j.verdict='PASS' AND j.metadata->>'recorder'='lf_record_test_judge_result_v1'
      AND j.judge_type IN ('QUALITY_PACK','INDEPENDENT_HOLDOUT','INDEPENDENT_REVIEW')
      AND j.metadata->>'reviewer_execution_id'=p_reviewer
      AND nullif(btrim(coalesce(j.rationale_summary,'')),'') IS NOT NULL
      AND EXISTS (SELECT 1 FROM public.lf_operation_execution re WHERE re.execution_id=p_reviewer
        AND j.observed_at>=re.started_at AND j.observed_at<=re.completed_at)
      AND j.evidence_payload->>'profile_bundle_sha256'=b->>'bundle_sha256' AND j.evidence_payload->>'raw_sha256'=c->>'raw_sha256'
      AND j.evidence_payload->'llm_identity'=c->'llm_identity')
    OR EXISTS (SELECT 1 FROM public.lf_test_judge_results j WHERE j.test_run_id=(c->>'test_run_id')::uuid
      AND j.created_by_execution_id=p_reviewer AND j.verdict IS DISTINCT FROM 'PASS'));
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_qualification_review_ready_v1(uuid,text,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

-- Exact source-bound patch; preserve OPERATION and STRATEGY branches and all
-- existing generic suite/judge materialization and rollback checks.
DO $patch$
DECLARE d text:=pg_get_functiondef('public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)'::regprocedure);
  anchor constant text:=$old$  else
    return jsonb_build_object('result','BLOCKED','code','QUAL_REVIEW_SUBJECT_TYPE_UNSUPPORTED','subject_type',q.subject_type);
  end if;$old$;
  replacement constant text:=$new$  elsif q.subject_type='PERFIL' then
    LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases,public.lf_test_suite_runs,public.lf_test_runs,public.lf_test_judge_results IN SHARE ROW EXCLUSIVE MODE;
    if private.lf_profile_qualification_review_ready_v1(p_qualification_id,p_reviewer_execution_id,p_review_ref,'PRE') is not true then
      return jsonb_build_object('result','BLOCKED','code','PROFILE_QUALIFICATION_REVIEW_NOT_READY');
    end if;
    v_current_revision := public.lf_profile_qualification_subject_v1(q.source_execution_id)->>'revision_sha256';
  else
    return jsonb_build_object('result','BLOCKED','code','QUAL_REVIEW_SUBJECT_TYPE_UNSUPPORTED','subject_type',q.subject_type);
  end if;$new$;
BEGIN
  IF (length(d)-length(replace(d,anchor,'')))<>length(anchor) THEN RAISE EXCEPTION 'PROFILE_FINALIZER_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,anchor,replacement);
END $patch$;

-- Guard only the new PERFIL subject. Legacy subjects retain existing paths.
-- Keep the immutable source binding; direct service_role DML cannot qualify.
CREATE FUNCTION private.lf_profile_qualification_effect_guard_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private' AS $fn$
DECLARE train_id text; s jsonb;
BEGIN
  IF TG_OP='DELETE' THEN
    IF OLD.subject_type='PERFIL' THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_DELETE_FORBIDDEN'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP='UPDATE' THEN
    IF OLD.subject_type='PERFIL' AND NEW.subject_type<>'PERFIL' THEN
      RAISE EXCEPTION 'PROFILE_QUALIFICATION_SUBJECT_TYPE_IMMUTABLE'; END IF;
  END IF;
  IF NEW.subject_type<>'PERFIL' THEN RETURN NEW; END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.lifecycle_state_code<>'QUAL_QUALIFYING' OR NEW.qualified_at IS NOT NULL
      OR coalesce(cardinality(NEW.suite_run_ids),0)=0 THEN
      RAISE EXCEPTION 'PROFILE_QUALIFICATION_INSERT_MUST_STAGE'; END IF;
    train_id:=NEW.qualification_input->>'train_execution_id';
    IF private.lf_profile_qualification_train_ok_v1(train_id) IS NOT TRUE THEN
      RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_TRAIN_REQUIRED'; END IF;
    s:=public.lf_profile_qualification_subject_v1(NEW.source_execution_id);
    IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR s->>'subject_code' IS DISTINCT FROM NEW.subject_code
      OR s->>'revision_sha256' IS DISTINCT FROM NEW.revision_sha256 OR s->'binding' IS DISTINCT FROM NEW.qualification_input->'binding'
      OR public.lf_required_test_suite_fingerprint_v1('PERFIL',NEW.subject_code) IS DISTINCT FROM NEW.suite_set_fingerprint
    THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_BINDING_INVALID'; END IF;
    RETURN NEW;
  END IF;
  IF OLD.subject_type IS DISTINCT FROM NEW.subject_type OR OLD.subject_code IS DISTINCT FROM NEW.subject_code
    OR OLD.source_execution_id IS DISTINCT FROM NEW.source_execution_id OR OLD.revision_sha256 IS DISTINCT FROM NEW.revision_sha256
    OR OLD.qualification_input->'binding' IS DISTINCT FROM NEW.qualification_input->'binding'
    OR OLD.suite_set_fingerprint IS DISTINCT FROM NEW.suite_set_fingerprint OR OLD.suite_run_ids IS DISTINCT FROM NEW.suite_run_ids
    OR OLD.created_by_execution_id IS DISTINCT FROM NEW.created_by_execution_id
    OR OLD.qualification_authority IS DISTINCT FROM NEW.qualification_authority
  THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_IMMUTABLE_BINDING'; END IF;
  IF NEW.lifecycle_state_code='QUAL_QUALIFIED' THEN
    IF OLD.lifecycle_state_code<>'QUAL_QUALIFYING' OR NEW.qualified_at IS NULL
      OR NEW.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'
      OR NEW.updated_by_execution_id IS DISTINCT FROM NEW.independent_review_ref->>'assessor_execution_id'
      OR private.lf_profile_qualification_review_ready_v1(NEW.qualification_id,NEW.updated_by_execution_id,NEW.independent_review_ref,'POST') IS NOT TRUE
    THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_FINALIZER_PROOF_REQUIRED'; END IF;
    RETURN NEW;
  END IF;
  -- Non-PASS states remain auditable. They cannot mutate immutable scope,
  -- and must be recorded by a separately scoped Train migration.
  IF private.lf_profile_qualification_train_ok_v1(NEW.qualification_input->>'train_execution_id') IS NOT TRUE THEN
    RAISE EXCEPTION 'PROFILE_QUALIFICATION_STATE_TRAIN_REQUIRED'; END IF;
  IF NEW.lifecycle_state_code IS DISTINCT FROM OLD.lifecycle_state_code AND NOT EXISTS(
    SELECT 1 FROM lf_ops.estados_transiciones x WHERE x.entity_type='QUALIFICATION_LIFECYCLE'
    AND x.from_state_code=OLD.lifecycle_state_code AND x.to_state_code=NEW.lifecycle_state_code AND x.status='VIGENTE')
  THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_TRANSITION_NOT_ALLOWED'; END IF;
  RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_qualification_effect_guard_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER lf_profile_qualification_effect_guard_v1
BEFORE INSERT OR UPDATE OR DELETE ON public.lf_qualification_receipts
FOR EACH ROW EXECUTE FUNCTION private.lf_profile_qualification_effect_guard_v1();
-- Explicit writer for staged receipts; callable only from a profile-specific
-- Train migration. Existing suites/runs must already be real and verified.
CREATE FUNCTION private.lf_profile_qualification_stage_v1(p_creation_id text,p_suite_ids uuid[],p_train_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE s jsonb; q public.lf_qualification_receipts%rowtype; id uuid; rev text; fp text; b jsonb; st text; n integer;
BEGIN
  IF private.lf_profile_qualification_train_ok_v1(p_train_id) IS NOT TRUE THEN
    RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_TRAIN_REQUIRED'; END IF;
  s:=public.lf_profile_qualification_subject_v1(p_creation_id);
  IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR coalesce(cardinality(p_suite_ids),0)=0 THEN
    RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_INPUT_INVALID'; END IF;
  rev:=s->>'revision_sha256'; fp:=public.lf_required_test_suite_fingerprint_v1('PERFIL',s->>'subject_code');
  PERFORM pg_advisory_xact_lock(hashtextextended('PROFILE_QUALIFICATION:'||(s->>'subject_code'),0));
  SELECT count(*) INTO n FROM public.lf_qualification_receipts WHERE subject_type='PERFIL' AND subject_code=s->>'subject_code'
    AND revision_sha256=rev AND invalidated_at IS NULL AND lifecycle_state_code IN ('QUAL_QUALIFYING','QUAL_QUALIFIED');
  IF n>1 THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_DUPLICATE'; END IF;
  SELECT * INTO q FROM public.lf_qualification_receipts WHERE subject_type='PERFIL' AND subject_code=s->>'subject_code'
    AND revision_sha256=rev AND invalidated_at IS NULL AND lifecycle_state_code IN ('QUAL_QUALIFYING','QUAL_QUALIFIED');
  IF FOUND THEN
    IF q.lifecycle_state_code<>'QUAL_QUALIFYING' OR q.source_execution_id IS DISTINCT FROM p_creation_id
      OR q.suite_set_fingerprint IS DISTINCT FROM fp OR q.suite_run_ids IS DISTINCT FROM p_suite_ids THEN
      RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_CONFLICT'; END IF;
    b:=public.lf_profile_qualification_bundle_v1(q.qualification_id,'PRE');
    IF b->>'status' IS DISTINCT FROM 'READY_FOR_REVIEW' THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_READBACK_FAILED'; END IF;
    RETURN b||jsonb_build_object('qualification_id',q.qualification_id,'replay',true);
  END IF;
  st:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',
    public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE'),'START_QUALIFICATION');
  IF st IS DISTINCT FROM 'QUAL_QUALIFYING' THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_LIFECYCLE_DRIFT'; END IF;
  INSERT INTO public.lf_qualification_receipts(subject_type,subject_code,subject_ref,revision_sha256,lifecycle_state_code,
    suite_set_fingerprint,suite_run_ids,qualification_authority,qualification_input,source_execution_id,created_by_execution_id,updated_by_execution_id)
  VALUES ('PERFIL',s->>'subject_code','supabase://public/lf_operation_execution/'||p_creation_id,rev,st,fp,p_suite_ids,
    'LF_PROFILE_CREATION_QUALIFICATION_V1',jsonb_build_object('creation_execution_id',p_creation_id,
    'revision_sha256',rev,'binding',s->'binding','train_execution_id',p_train_id),p_creation_id,p_train_id,p_train_id)
  RETURNING qualification_id INTO id;
  b:=public.lf_profile_qualification_bundle_v1(id,'PRE');
  IF b->>'status' IS DISTINCT FROM 'READY_FOR_REVIEW' THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_STAGE_READBACK_FAILED:%',b->>'code'; END IF;
  RETURN b||jsonb_build_object('qualification_id',id,'replay',false);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_qualification_stage_v1(text,uuid[],text) FROM PUBLIC,anon,authenticated,service_role;
-- L2 assumed COMPLETED; the actual CREACION_PERFIL_LF recorder closes the
-- documentary phase in CONTROLLED_READ_ONLY_PASS (completed_at is often null).
-- Do not update legacy rows or fabricate completion. Re-read the canonical close
-- step and no-close gate, using only the real terminal documentary status.
DO $documentary_close_patch$
DECLARE d text:=pg_get_functiondef('public.lf_profile_qualification_subject_v1(text)'::regprocedure);
  a constant text:=$old$OR e.status<>'COMPLETED' OR e.completed_at IS NULL$old$;
  b constant text:=$new$OR e.status IS DISTINCT FROM 'CONTROLLED_READ_ONLY_PASS'
     OR e.manifest->>'closure_allowed' IS DISTINCT FROM 'true'
     OR e.manifest->>'blocked_from_closure' IS DISTINCT FROM 'false'
     OR e.manifest#>>'{no_close_gate,verdict}' IS DISTINCT FROM 'PASS_CLEAN'
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps z
       JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=e.operation_code
         AND j.step_id=z.step_id AND j.status='ACTIVE_ENFORCEMENT'
         AND z.status=j.clean_result_value
       WHERE z.execution_id=e.execution_id AND z.step_id='close')$new$;
BEGIN
  IF (length(d)-length(replace(d,a,'')))<>length(a) THEN RAISE EXCEPTION 'PROFILE_DOCUMENTARY_CLOSE_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,a,b);
END $documentary_close_patch$;
-- Bind L2 readback to current suite/RAW/judge proof and closed Train.
DO $current_patch$
DECLARE d text:=pg_get_functiondef('public.lf_profile_creation_integral_readback_v1(text,text)'::regprocedure);
  a constant text:=$old$OR q.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'$old$;
  b constant text:=$new$OR q.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'
     OR private.lf_profile_qualification_review_ready_v1(q.qualification_id,q.updated_by_execution_id,q.independent_review_ref,'CURRENT') IS NOT TRUE$new$;
BEGIN
  IF (length(d)-length(replace(d,a,'')))<>length(a) THEN RAISE EXCEPTION 'PROFILE_CURRENT_READBACK_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,a,b);
END $current_patch$;
-- Replacement is atomic with the guarded finalizer and its consumer. This is
-- a candidate; do not publish until the actual PG17 replay and producer gates pass.
ALTER TABLE public.lf_qualification_receipts
  DROP CONSTRAINT lf_qualification_receipts_profile_prequalification_v1_check;
COMMIT;
