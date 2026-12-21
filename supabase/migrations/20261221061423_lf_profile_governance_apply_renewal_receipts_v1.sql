-- Owner-only Train phases. No profile data changes at installation.
DO $pre$
DECLARE tr text;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution
 WHERE target_code ~ '^[0-9]{14}_lf_profile_governance_apply_renewal_receipts_v1$'
 AND private.lf_profile_support_train_v1(execution_id,'GOVERNANCE');
 IF (SELECT encode(extensions.digest(convert_to(prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc
 WHERE oid='private.lf_profile_qualification_effect_guard_v1()'::regprocedure)
 IS DISTINCT FROM '0c9a5c741ca17a1e8767bfb1de4e94d096807c3cf9dbe075398aa4ab109a3038'
 OR (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.lf_qualification_receipts'::regclass
 AND conname='lf_qualification_receipts_profile_binding_v1_check') IS DISTINCT FROM $original$CHECK (((subject_type <> 'PERFIL'::text) OR (((subject_code ~ '^PERFIL-[A-Z0-9]+(-[A-Z0-9]+)*$'::text) AND (qualification_authority = 'LF_PROFILE_CREATION_QUALIFICATION_V1'::text) AND (NULLIF(btrim(source_execution_id), ''::text) IS NOT NULL) AND (jsonb_typeof(qualification_input) = 'object'::text) AND ((qualification_input ->> 'creation_execution_id'::text) = source_execution_id) AND ((qualification_input ->> 'revision_sha256'::text) = revision_sha256) AND (jsonb_typeof((qualification_input -> 'binding'::text)) = 'object'::text) AND ((qualification_input #>> '{binding,profile_code}'::text[]) = subject_code)) IS TRUE)))$original$
 THEN RAISE EXCEPTION 'RENEWAL_PREDECESSOR_DRIFT' USING HINT='Compare production guard and binding before retrying.'; END IF;
END $pre$;

CREATE FUNCTION private.lf_profile_renewal_scope_v1(p_code text,p_update text,p_tree text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $scope$
DECLARE plan jsonb; s jsonb; d text; h text; review_id uuid; base public.lf_qualification_receipts%rowtype;
BEGIN
 plan:=private.lf_profile_renewal_check_v1(p_code,p_update,p_tree);
 s:=plan->'source_binding'; d:=plan->>'revision_sha256'; h:=s->>'merge_sha';
 IF d IS NULL OR plan->'actions' ? 'RECOVER_EXACT_UPDATE_EVIDENCE'
 THEN RAISE EXCEPTION 'RENEWAL_SOURCE_REQUIRED' USING HINT='Read the current update and its seven receipts.'; END IF;
 SELECT b.* INTO STRICT base FROM public.lf_activos a JOIN public.lf_qualification_receipts b
 ON b.qualification_id::text=coalesce(a.metadata#>>'{integral_renewal,plan,qualification_id}',a.metadata#>>'{integral_creation,qualification_id}')
 WHERE a.codigo_activo=p_code AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL
 AND b.subject_type='PERFIL' AND b.subject_code=p_code AND b.lifecycle_state_code='QUAL_QUALIFIED'
 AND b.invalidated_at IS NULL AND b.qualified_at IS NOT NULL AND cardinality(b.suite_run_ids)>0
 AND b.suite_set_fingerprint=public.lf_required_test_suite_fingerprint_v1('PERFIL',p_code) FOR SHARE OF b,a;
 SELECT r.receipt_id INTO STRICT review_id FROM private.lf_evidence_ledger_v1 r
 JOIN public.lf_operation_execution j ON j.execution_id=r.execution_id
 JOIN private.lf_evidence_ledger_v1 prior ON prior.receipt_id::text=r.receipt_payload->>'review_record_receipt_id'
 WHERE r.capability_code='INDEPENDENT_ASSURANCE' AND r.receipt_kind='INDEPENDENT_REVIEW_RECEIPT'
 AND r.subject_type='PERFIL' AND r.subject_ref=p_code AND r.subject_sha256=d AND r.source_head_sha=h
 AND r.verification_state='VERIFIED' AND r.verified_at IS NOT NULL AND r.receipt_payload->>'verdict'='PASS'
 AND prior.receipt_kind='REVIEW_DECISION' AND prior.verification_state='VERIFIED'
 AND prior.execution_id=r.execution_id AND prior.subject_sha256=d AND prior.source_head_sha=h
 AND prior.receipt_payload->>'verdict'='PASS' AND j.execution_id<>p_update
 AND j.operation_code='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' AND j.status='COMPLETED'
 AND j.completed_at IS NOT NULL AND j.manifest->>'producer_execution_id'=p_update

 AND prior.verified_at IS NOT NULL AND prior.subject_ref=p_code AND prior.subject_type='PERFIL'
 AND r.receipt_payload->'evidence_refs' @> jsonb_build_array(
 'lf://renewal/'||d||'/reuse/'||base.qualification_id::text,
 'lf://renewal/'||d||'/affected/pass/'||(s->>'proof_sha256'),
 'lf://renewal/'||d||'/canary/pass')
 AND NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 other
 WHERE other.subject_sha256=d AND other.subject_ref=p_code AND other.receipt_kind='REVIEW_DECISION'
 AND other.verification_state='VERIFIED' AND other.receipt_payload->>'verdict' IS DISTINCT FROM 'PASS');
 RETURN plan||jsonb_build_object('base_id',base.qualification_id,'verified_review',review_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RAISE EXCEPTION 'RENEWAL_SCOPE_AMBIGUOUS_OR_MISSING' USING HINT='Verify the current suite, one independent decision, affected checks and isolated canary.';
END $scope$;
REVOKE ALL ON FUNCTION private.lf_profile_renewal_scope_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE public.lf_qualification_receipts DROP CONSTRAINT lf_qualification_receipts_profile_binding_v1_check,
 ADD CONSTRAINT lf_qualification_receipts_profile_binding_v1_check CHECK ((((subject_type <> 'PERFIL'::text) OR (((subject_code ~ '^PERFIL-[A-Z0-9]+(-[A-Z0-9]+)*$'::text) AND (qualification_authority = 'LF_PROFILE_CREATION_QUALIFICATION_V1'::text) AND (NULLIF(btrim(source_execution_id), ''::text) IS NOT NULL) AND (jsonb_typeof(qualification_input) = 'object'::text) AND ((qualification_input ->> 'creation_execution_id'::text) = source_execution_id) AND ((qualification_input ->> 'revision_sha256'::text) = revision_sha256) AND (jsonb_typeof((qualification_input -> 'binding'::text)) = 'object'::text) AND ((qualification_input #>> '{binding,profile_code}'::text[]) = subject_code)) IS TRUE)))
 OR ((subject_type='PERFIL' AND qualification_authority='LF_PROFILE_RENEWAL_QUALIFICATION_V1'
 AND qualification_input#>>'{source_binding,profile_code}'=subject_code
 AND qualification_input#>>'{source_binding,update_execution_id}'=source_execution_id
 AND qualification_input->>'revision_sha256'=revision_sha256) IS TRUE));

CREATE OR REPLACE FUNCTION private.lf_profile_qualification_effect_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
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
  IF NEW.qualification_authority='LF_PROFILE_RENEWAL_QUALIFICATION_V1'
     AND (TG_OP='INSERT' OR NEW.lifecycle_state_code IN ('QUAL_QUALIFYING','QUAL_QUALIFIED')) THEN
    train_id:=NEW.qualification_input->>'train_execution_id';
    IF private.lf_profile_support_train_v1(train_id,'QUALIFICATION') IS NOT TRUE
    OR NEW.created_by_execution_id IS DISTINCT FROM train_id OR NEW.updated_by_execution_id IS DISTINCT FROM train_id
    OR NEW.invalidated_at IS NOT NULL THEN RAISE EXCEPTION 'RENEWAL_TRAIN_REQUIRED' USING HINT='Use the qualification phase of Train.'; END IF;
    s:=private.lf_profile_renewal_scope_v1(NEW.subject_code,NEW.source_execution_id,NEW.qualification_input#>>'{source_binding,tree_sha}');
    IF s->'source_binding' IS DISTINCT FROM NEW.qualification_input->'source_binding'
    OR s->>'revision_sha256' IS DISTINCT FROM NEW.revision_sha256
    OR s->>'verified_review' IS DISTINCT FROM NEW.independent_review_ref->>'review_receipt_id'
    OR s->>'base_id' IS DISTINCT FROM NEW.qualification_input->>'base_id'
    OR NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts b WHERE b.qualification_id::text=s->>'base_id'
       AND b.suite_run_ids=NEW.suite_run_ids AND b.suite_set_fingerprint=NEW.suite_set_fingerprint)
    OR (NEW.qualified_at IS NOT NULL) IS DISTINCT FROM (NEW.lifecycle_state_code='QUAL_QUALIFIED')
    THEN RAISE EXCEPTION 'RENEWAL_SCOPE_CHANGED' USING HINT='Refresh verified scope and retain only applicable suites.'; END IF;
    IF TG_OP='INSERT' THEN
      IF NEW.lifecycle_state_code IS DISTINCT FROM public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE')
      THEN RAISE EXCEPTION 'RENEWAL_STAGE_REQUIRED' USING HINT='Stage the successor before qualification.'; END IF;
    ELSIF (to_jsonb(NEW)-ARRAY['lifecycle_state_code','qualified_at','updated_at']) IS DISTINCT FROM
          (to_jsonb(OLD)-ARRAY['lifecycle_state_code','qualified_at','updated_at'])
      OR NOT EXISTS(SELECT 1 FROM lf_ops.estados_transiciones x WHERE x.entity_type='QUALIFICATION_LIFECYCLE'
       AND x.from_state_code=OLD.lifecycle_state_code AND x.to_state_code=NEW.lifecycle_state_code
       AND x.action_code IN ('START_QUALIFICATION','PASS_QUALIFICATION') AND x.status='VIGENTE')
    THEN RAISE EXCEPTION 'RENEWAL_TRANSITION_INVALID' USING HINT='Use START then PASS with immutable evidence.'; END IF;
    RETURN NEW;
  END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.lifecycle_state_code IS DISTINCT FROM public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE') OR NEW.qualified_at IS NOT NULL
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
    OR OLD.qualification_input IS DISTINCT FROM NEW.qualification_input
    OR OLD.suite_set_fingerprint IS DISTINCT FROM NEW.suite_set_fingerprint OR OLD.suite_run_ids IS DISTINCT FROM NEW.suite_run_ids
    OR OLD.created_by_execution_id IS DISTINCT FROM NEW.created_by_execution_id
    OR OLD.qualification_authority IS DISTINCT FROM NEW.qualification_authority
  THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_IMMUTABLE_BINDING'; END IF;
  IF NEW.lifecycle_state_code='QUAL_QUALIFIED' THEN
    IF OLD.lifecycle_state_code<>'QUAL_QUALIFYING' OR NEW.qualified_at IS NULL
      OR NEW.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_profile_native_finalize_v1'
      OR NEW.updated_by_execution_id IS DISTINCT FROM NEW.independent_review_ref->>'writer_execution_id'
      OR private.lf_profile_qualification_review_ready_v1(NEW.qualification_id,NEW.updated_by_execution_id,NEW.independent_review_ref,'POST') IS NOT TRUE
    THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_FINALIZER_PROOF_REQUIRED'; END IF;
    RETURN NEW;
  END IF;
  -- Non-PASS states remain auditable. They cannot mutate immutable scope,
  -- and must be recorded by a separately scoped Train migration.
  IF private.lf_profile_support_train_v1(NEW.updated_by_execution_id,'QUALIFICATION') IS NOT TRUE THEN
    RAISE EXCEPTION 'PROFILE_QUALIFICATION_STATE_TRAIN_REQUIRED'; END IF;
  IF NEW.lifecycle_state_code IS DISTINCT FROM OLD.lifecycle_state_code AND NOT EXISTS(
    SELECT 1 FROM lf_ops.estados_transiciones x WHERE x.entity_type='QUALIFICATION_LIFECYCLE'
    AND x.from_state_code=OLD.lifecycle_state_code AND x.to_state_code=NEW.lifecycle_state_code AND x.status='VIGENTE')
  THEN RAISE EXCEPTION 'PROFILE_QUALIFICATION_TRANSITION_NOT_ALLOWED'; END IF;
  RETURN NEW;
END $function$
;

CREATE FUNCTION private.lf_profile_renewal_emit_v1(v_code text,p_update text,p_tree text,v_train text,p_phase text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $emit$
DECLARE v_creation text; plan jsonb; s jsonb; qid uuid; action text; next_state text;
 v_spec jsonb; v_head text; v_canary uuid; v_auth uuid; v_num bigint;
 v_kind text; v_key text; v_cap text; v_child_cap text; v_child text; v_authority_ref text; v_provider_ref text;
 v_entry jsonb; v_payload jsonb; v_digest text; v_plan text;
 v_orch text; v_prod text; v_led text; v_scope jsonb; v_env jsonb; v_result jsonb; v_dispatch jsonb; v_cap_sha text; v_rid uuid;
BEGIN
 IF p_phase NOT IN ('QUALIFICATION','EVIDENCE') OR private.lf_profile_support_train_v1(v_train,p_phase) IS NOT TRUE
 THEN RAISE EXCEPTION 'RENEWAL_PHASE_REQUIRED' USING HINT='Use a matching active Train reservation.'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('PROFILE_QUALIFICATION:'||v_code,0));
 plan:=private.lf_profile_renewal_check_v1(v_code,p_update,p_tree);
 IF plan->>'status'='READY' THEN RETURN plan; END IF;
 plan:=private.lf_profile_renewal_scope_v1(v_code,p_update,p_tree);
 s:=plan->'source_binding'; v_creation:=s->>'creation_execution_id'; v_head:=s->>'merge_sha';
 qid:=(plan->>'qualification_id')::uuid;
 IF qid IS NULL AND p_phase='QUALIFICATION' THEN
   INSERT INTO public.lf_qualification_receipts(subject_type,subject_code,subject_ref,revision_sha256,
    lifecycle_state_code,suite_set_fingerprint,suite_run_ids,qualification_authority,qualification_input,
    source_execution_id,created_by_execution_id,updated_by_execution_id,independent_review_ref)
   SELECT 'PERFIL',v_code,'supabase://public/lf_operation_execution/'||p_update,plan->>'revision_sha256',
    public.lf_lifecycle_initial_state_v1('QUALIFICATION_LIFECYCLE'),b.suite_set_fingerprint,b.suite_run_ids,
    'LF_PROFILE_RENEWAL_QUALIFICATION_V1',jsonb_build_object('train_execution_id',v_train,'source_binding',s,
    'revision_sha256',plan->>'revision_sha256','base_id',b.qualification_id),p_update,v_train,v_train,
    jsonb_build_object('review_receipt_id',plan->>'verified_review')
   FROM public.lf_qualification_receipts b WHERE b.qualification_id::text=plan->>'base_id'
   RETURNING qualification_id INTO STRICT qid;
   FOREACH action IN ARRAY ARRAY['START_QUALIFICATION','PASS_QUALIFICATION'] LOOP
     SELECT x.to_state_code INTO STRICT next_state FROM lf_ops.estados_transiciones x
     JOIN public.lf_qualification_receipts b ON b.lifecycle_state_code=x.from_state_code
     WHERE b.qualification_id=qid AND x.entity_type='QUALIFICATION_LIFECYCLE'
      AND x.action_code=action AND x.status='VIGENTE';
     UPDATE public.lf_qualification_receipts SET lifecycle_state_code=next_state,
       qualified_at=CASE WHEN action='PASS_QUALIFICATION' THEN clock_timestamp() END WHERE qualification_id=qid;
   END LOOP;
   plan:=private.lf_profile_renewal_scope_v1(v_code,p_update,p_tree);
 END IF;
 IF qid IS NULL OR plan->>'qualification_id' IS DISTINCT FROM qid::text
 OR plan->>'review_receipt_id' IS DISTINCT FROM plan->>'verified_review'
 THEN RAISE EXCEPTION 'RENEWAL_QUALIFICATION_REQUIRED' USING HINT='Read back the successor and independent receipt before evidence.'; END IF;
 IF p_phase='QUALIFICATION' THEN RETURN plan||jsonb_build_object('status','QUALIFIED'); END IF;
 v_spec:=public.lf_lifecycle_transition_spec_v1('PROFILE_LIFECYCLE','PROFILE_CANDIDATE','FORMALIZE_PROFILE');
 SELECT d.decision_number INTO v_num FROM public.lf_decisiones_gov d
 WHERE d.estado_normalizado='VIGENTE' AND d.raw_payload->'renewal_binding'=s
 AND d.raw_payload->>'decision'='APPROVE' AND d.raw_payload->>'permission_code'=v_spec->>'required_permission_code'
 AND nullif(btrim(d.raw_payload->>'owner_ref'),'') IS NOT NULL
 ORDER BY d.decision_number DESC LIMIT 1 FOR SHARE;
 IF v_num IS NULL THEN RAISE EXCEPTION 'RENEWAL_AUTHORITY_REQUIRED' USING HINT='Register the owner authorization for this binding through governance.'; END IF;
 v_canary:=(plan->>'canary_receipt_id')::uuid;
 v_plan:=encode(extensions.digest(convert_to(jsonb_build_array(s,qid,plan->>'verified_review',v_num)::text,'UTF8'),'sha256'),'hex');
 v_orch:='EXEC-PROFILE-ADMISSION-ORCH-'||left(v_plan,24);
 v_result:=public.fn_lf_operation_reserve_execution_v1(v_orch,'ORQUESTACION_PIPELINE_LF','PERFIL',v_code,'profile-admission:orch:'||v_plan,v_plan,v_orch,NULL,NULL,
 jsonb_build_object('creation_execution_id',v_creation,'plan_digest',v_plan,'effect_authority',false));
 IF v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_ORCH:%',v_result; END IF;
 FOREACH v_kind IN ARRAY ARRAY['PROFILE_ADMISSION_CANARY','PROFILE_FORMALIZATION_AUTHORIZATION'] LOOP
   IF v_kind='PROFILE_ADMISSION_CANARY' THEN
     IF v_canary IS NOT NULL THEN CONTINUE; END IF;
     v_key:='profile_canary_binding'; v_cap:='CONSUMER_ADMISSION';
     v_authority_ref:='supabase://private/lf_evidence_ledger_v1/'||(plan->>'verified_review');
     v_payload:=jsonb_build_object('verdict','PASS','review_receipt_id',plan->>'verified_review');
   ELSE
     v_key:='profile_formalization_binding'; v_cap:='AUTHORITY_READBACK';
     v_authority_ref:='supabase://public/lf_decisiones_gov/'||v_num::text;
     v_payload:=jsonb_build_object('decision','APPROVE','qualification_id',qid,'review_receipt_id',plan->>'verified_review',
       'canary_receipt_id',v_canary,'decision_number',v_num);
   END IF;
   v_payload:=v_payload||jsonb_build_object('creation_execution_id',v_creation,v_key,s,'renewal_binding',s,'effect_authority',false);
   v_prod:='EXEC-PROFILE-ADMISSION-PROD-'||v_cap||'-'||left(v_plan,24);
   v_led:='EXEC-PROFILE-ADMISSION-LEDGER-'||v_cap||'-'||left(v_plan,24);
   v_result:=public.fn_lf_operation_reserve_execution_v1(v_prod,'ORQUESTACION_PIPELINE_LF','PERFIL',v_code,'profile-admission:producer:'||v_cap||':'||v_plan,v_plan,v_orch,NULL,NULL,
     jsonb_build_object('orchestrator_execution_id',v_orch,'plan_digest',v_plan,'capability_code',v_cap,'creation_execution_id',v_creation,'native_material',v_payload,'effect_authority',false));
   IF v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_PRODUCER:%',v_result; END IF;
   SELECT e.manifest->'native_material' INTO STRICT v_entry FROM public.lf_operation_execution e WHERE e.execution_id=v_prod;
   IF v_entry IS DISTINCT FROM v_payload THEN RAISE EXCEPTION 'PROFILE_ADMISSION_MATERIAL_READBACK'; END IF;
   v_digest:=encode(extensions.digest(convert_to((v_entry->v_key)::text,'UTF8'),'sha256'),'hex');
   v_provider_ref:='supabase://public/lf_operation_execution/'||v_prod||'/manifest/native_material';
   v_env:=jsonb_build_object('schema_version','LF_PROFILE_NATIVE_PRODUCER_ENVELOPE_V1','receipt_kind',v_kind,'creation_execution_id',v_creation,
    'subject_ref',v_code,'source_head_sha',v_head,'subject_sha256',v_digest,'authority_ref',v_authority_ref,
    'resolver_id','LF_SUPABASE_READBACK_V1','provider','SUPABASE','provider_ref',v_provider_ref,'verification_method','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST',
    'verification_payload',jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,'provider_result_sha256',
      encode(extensions.digest(convert_to(v_entry::text,'UTF8'),'sha256'),'hex'),'provider_result_ref',v_provider_ref)
      ||CASE WHEN v_kind='PROFILE_FORMALIZATION_AUTHORIZATION' THEN jsonb_build_object('authorized_permission_code',v_spec->>'required_permission_code','authorized_decision_number',v_num::text) ELSE '{}'::jsonb END,
    'receipt_payload',v_entry);
   UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('profile_evidence',v_env),updated_by_execution_id=v_prod WHERE execution_id=v_prod;
   v_result:=public.fn_lf_operation_reserve_execution_v1(v_led,'ORQUESTACION_PIPELINE_LF','PERFIL',v_code,'profile-admission:ledger:'||v_cap||':'||v_plan,v_plan,v_orch,NULL,NULL,
    jsonb_build_object('orchestrator_execution_id',v_orch,'plan_digest',v_plan,'capability_code','EVIDENCE_LEDGER','creation_execution_id',v_creation,'effect_authority',false));
   IF v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_LEDGER:%',v_result; END IF;
   v_scope:=private.lf_profile_evidence_scope_v1(v_creation,v_prod,v_cap,v_kind,v_code,v_digest,v_head);
   FOREACH v_child IN ARRAY ARRAY[v_prod,v_led] LOOP
     v_child_cap:=CASE WHEN v_child=v_prod THEN v_cap ELSE 'EVIDENCE_LEDGER' END;
     SELECT cc.manifest_sha256 INTO STRICT v_cap_sha FROM public.lf_capability_current cc WHERE cc.capability_code=v_child_cap;
     v_dispatch:=public.fn_lf_orchestrator_dispatch_receipt_v1(v_orch,v_child,v_child_cap,v_plan,v_scope,v_orch);
     IF v_dispatch->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_DISPATCH:%',v_dispatch; END IF;
     v_result:=public.fn_lf_capability_bind_from_orchestrator_v1(v_child,v_child_cap,v_cap_sha,v_plan,(v_dispatch->>'receipt_id')::uuid,v_child);
     IF v_result->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_BIND:%',v_result; END IF;
   END LOOP;
   v_result:=private.lf_profile_evidence_anchor_native_v1(v_prod,v_led,v_train);
   v_rid:=(v_result->>'receipt_id')::uuid;
   IF v_rid IS NULL OR v_result->>'verification_state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_ANCHOR:%',v_result; END IF;
   UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),checkpoint_payload=jsonb_build_object('receipt_id',v_rid,'effect_authority',false),updated_by_execution_id=execution_id
   WHERE execution_id IN(v_prod,v_led) AND status='IN_PROGRESS';
   IF private.lf_profile_evidence_bound_v1(v_rid,v_creation,v_cap,v_kind,v_code,v_digest,v_head) IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_ADMISSION_RECEIPT_READBACK:%',v_rid; END IF;
   IF v_kind='PROFILE_ADMISSION_CANARY' THEN v_canary:=v_rid; ELSE v_auth:=v_rid; END IF;
 END LOOP;

 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),checkpoint_payload=jsonb_build_object('canary_receipt_id',v_canary,'authority_receipt_id',v_auth,'effect_authority',false),updated_by_execution_id=v_orch WHERE execution_id=v_orch;

 plan:=private.lf_profile_renewal_check_v1(v_code,p_update,p_tree);
 IF plan->>'status' IS DISTINCT FROM 'READY' OR plan->>'authority_receipt_id' IS DISTINCT FROM v_auth::text
 THEN RAISE EXCEPTION 'RENEWAL_READBACK_FAILED' USING HINT='Compare all three scoped receipts before formalization.'; END IF;
 RETURN plan;
END $emit$;
REVOKE ALL ON FUNCTION private.lf_profile_renewal_emit_v1(text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
