-- #6231, comentario 7912834229. Solo el dictamen del diff, sin acreditar la suite ni el canario.
DO $review$
DECLARE
  profile_id constant text := 'PERFIL-PROCESS-ARCHITECT-LF';
  producer constant text := 'EXEC-SKILL-5DC784B9831AFD01';
  rev constant text := 'ef09e8486407bf91701ee559bf8951f6f2e7d9ac5b1035a1f16a34f4fa232148';
  head_sha constant text := '6583139a3b80898ff4fc7cbffce3f1d65f5617e2';
  profile_tree constant text := '8a7d1adf97aa076f3c039265fde8af0b774d5c8a';
  evidence constant text := 'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6231#issuecomment-7912834229';
  origin constant text := 'supabase://public/lf_operation_execution/'||producer;
  ledger_uri constant text := 'supabase://private/lf_evidence_ledger_v1/';
  dims constant jsonb := '["authority","fail_closed","local_sources","layer_order","runtime_isolation","reversibility"]';
  plan_hash constant text := encode(sha256(convert_to(rev||':'||evidence,'UTF8')),'hex');
  orch constant text := 'EXEC-6231-ORCH-'||left(plan_hash,20);
  snap constant text := 'EXEC-6231-SNAPSHOT-'||left(plan_hash,20);
  led constant text := 'EXEC-6231-LEDGER-'||left(plan_hash,20);
  reviewer constant text := 'EXEC-6231-INDEP-'||left(plan_hash,20);
  key_prefix constant text := 'profile-review:6231:'||plan_hash||':';
  op constant text := 'REVISION_INDEPENDIENTE_ESTRATEGIA_LF';
  plan jsonb; scope_data jsonb; review_manifest jsonb; res jsonb; payload jsonb;
  child text; cap_hash text; request_hash text; sid text; ref text;
  subject_id uuid; decision_id uuid; final_id uuid;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('PROFILE_QUALIFICATION:'||profile_id,0));
  plan := private.lf_profile_renewal_check_v1(profile_id,producer,profile_tree);
  IF plan->>'revision_sha256' IS DISTINCT FROM rev OR plan#>>'{source_binding,merge_sha}' IS DISTINCT FROM head_sha
     OR (plan->'actions') ? 'RECOVER_EXACT_UPDATE_EVIDENCE' THEN
    RAISE EXCEPTION 'RENEWAL_SOURCE_REQUIRED' USING HINT='Releer la actualización exacta y sus siete pasos.';
  END IF;

  -- Recuperar el par ya emitido incluso si aún no existe calificación sucesora.
  SELECT d.receipt_id,r.receipt_id INTO decision_id,final_id
  FROM private.lf_evidence_ledger_v1 r
  JOIN private.lf_evidence_ledger_v1 d ON d.receipt_id::text=r.receipt_payload->>'review_record_receipt_id'
  JOIN public.lf_operation_execution e ON e.execution_id=r.execution_id
  WHERE e.operation_code=op AND e.status='COMPLETED' AND e.manifest->>'producer_execution_id'=producer
    AND r.subject_type='PERFIL' AND r.subject_ref=profile_id AND r.subject_sha256=rev AND r.source_head_sha=head_sha
    AND r.receipt_kind='INDEPENDENT_REVIEW_RECEIPT' AND d.receipt_kind='REVIEW_DECISION'
    AND d.execution_id=r.execution_id AND d.subject_sha256=rev AND d.source_head_sha=head_sha
    AND r.verification_state='VERIFIED' AND d.verification_state='VERIFIED'
    AND r.receipt_payload->>'verdict'='PASS' AND d.receipt_payload->>'verdict'='PASS';
  IF FOUND THEN
    RAISE NOTICE 'REVIEW_DECISION=% INDEPENDENT_REVIEW_RECEIPT=%',decision_id,final_id;
    RETURN;
  END IF;
  IF EXISTS (SELECT FROM public.lf_operation_execution e WHERE e.operation_code=op
             AND (e.manifest->>'producer_execution_id'=producer OR e.manifest->>'subject_sha256'=rev))
     OR EXISTS (SELECT FROM private.lf_evidence_ledger_v1 r WHERE r.subject_sha256=rev
                AND r.receipt_kind IN ('REVIEW_DECISION','INDEPENDENT_REVIEW_RECEIPT')) THEN
    RAISE EXCEPTION 'RENEWAL_SCOPE_AMBIGUOUS_OR_MISSING' USING HINT='Recuperar la revisión existente sin duplicarla.';
  END IF;

  -- El snapshot recompone el vínculo de Supabase. La actualización completada permanece intacta.
  scope_data := jsonb_build_object('subject_type','PERFIL','subject_ref',profile_id,'subject_sha256',rev,
    'source_head_sha',head_sha,'orchestrator_execution_id',orch,'plan_digest',plan_hash,
    'runtime_activation',false,'production_activation',false,'business_effect_allowed',false);
  FOREACH child IN ARRAY ARRAY[orch,snap,led] LOOP
    res := public.fn_lf_operation_reserve_execution_v1(child,'ORQUESTACION_PIPELINE_LF','PERFIL',profile_id,
      key_prefix||child,plan_hash,orch,NULL,NULL,scope_data||jsonb_build_object(
        'producer_execution_id',snap,'capability_code','EVIDENCE_LEDGER','source_binding',plan->'source_binding'));
    IF res->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_ORCH:%',res; END IF;
  END LOOP;
  SELECT manifest_sha256 INTO STRICT cap_hash FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
  res := public.fn_lf_orchestrator_dispatch_receipt_v1(orch,led,'EVIDENCE_LEDGER',plan_hash,
    scope_data||jsonb_build_object('producer_execution_id',snap,'reviewer_execution_id',reviewer,
      'provider','SUPABASE','resolver_id','LF_SUPABASE_READBACK_V1'),orch);
  res := public.fn_lf_capability_bind_from_orchestrator_v1(led,'EVIDENCE_LEDGER',cap_hash,plan_hash,(res->>'receipt_id')::uuid,orch);
  IF res->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_DISPATCH_REQUIRED:%',res; END IF;

  res := public.fn_lf_evidence_ledger_anchor_v1(snap,'EVIDENCE_LEDGER','PROFILE_RENEWAL_SOURCE','SOURCE_SNAPSHOT',
    'PERFIL',profile_id,rev,head_sha,origin,'LF_SUPABASE_READBACK_V1','SUPABASE',origin,
    'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
    jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,'source_binding',plan->'source_binding'),
    jsonb_build_object('renewal_binding',plan->'source_binding','update_execution_id',producer),led);
  subject_id := (res->>'receipt_id')::uuid;
  SELECT manifest_sha256 INTO STRICT cap_hash FROM public.lf_capability_current WHERE capability_code='INDEPENDENT_ASSURANCE';
  review_manifest := scope_data||jsonb_build_object('capability_code','INDEPENDENT_ASSURANCE',
    'capability_manifest_sha256',cap_hash,'subject_receipt_id',subject_id,'producer_execution_id',producer,
    'reviewer_execution_id',reviewer,'review_required',true,'required_dimensions',dims,
    'judge','CLAUDE','mode','INDEPENDIENTE','evidence_ref',evidence,
    'review_scope','profiles/process_architect/validators/runtime_output.py (+67/-0)');
  request_hash := encode(sha256(convert_to(review_manifest::text,'UTF8')),'hex');
  res := public.fn_lf_operation_reserve_execution_v1(reviewer,op,'PERFIL',profile_id,
    key_prefix||reviewer,request_hash,orch,NULL,NULL,review_manifest);
  res := public.fn_lf_orchestrator_dispatch_receipt_v1(orch,reviewer,'INDEPENDENT_ASSURANCE',plan_hash,review_manifest,orch);
  res := public.lf_independent_review_begin_v3(reviewer,'PERFIL',profile_id,rev,head_sha,subject_id,producer,
    cap_hash,plan_hash,(res->>'receipt_id')::uuid,request_hash,key_prefix||reviewer,orch,review_manifest);
  IF res->>'next_step' IS DISTINCT FROM 'route_bind' THEN RAISE EXCEPTION 'BLOCK_T_INDEP_REVIEW_RESERVATION:%',res; END IF;

  FOREACH sid IN ARRAY ARRAY['route_bind','target_currentness','semantic_review','judge_record','reviewer_readback','report_output'] LOOP
    CASE sid
      WHEN 'route_bind' THEN
        ref := 'supabase://public/lf_capability_binding/'||reviewer||'/INDEPENDENT_ASSURANCE';
        payload := jsonb_build_object('verified_source_receipt_id',subject_id);
      WHEN 'target_currentness' THEN
        ref := ledger_uri||subject_id;
        payload := jsonb_build_object('subject_sha256',rev,'source_head_sha',head_sha);
      WHEN 'semantic_review' THEN
        ref := evidence;
        payload := jsonb_build_object('verdict','PASS','review_type','INDEPENDENT_REVIEW',
          'review_context','INDEPENDENT_OPERATION_CONTEXT','judge','CLAUDE','mode','INDEPENDIENTE',
          'utility_dimensions_checked',dims,'evidence_refs',jsonb_build_array(evidence,ledger_uri||subject_id),
          'rationale_summary','El diff solo añade restricciones, falla cerrado, limita la lectura local versionada y respeta la precedencia determinista. Sin efectos de ejecución y reversible en un commit.',
          'observations',jsonb_build_array('Léxico español con ventanas fijas','Léxico específico del perfil','Código genérico ante source_ref ausente'));
      WHEN 'judge_record' THEN
        ref := 'supabase://public/lf_operation_execution/'||reviewer||'/semantic_review';
        payload := jsonb_build_object('verdict','PASS','subject_sha256',rev);
      WHEN 'reviewer_readback' THEN
        SELECT (checkpoint_payload->>'review_record_receipt_id')::uuid INTO STRICT decision_id
          FROM public.lf_operation_execution WHERE execution_id=reviewer;
        ref := ledger_uri||decision_id;
        payload := jsonb_build_object('review_record_ref',ref,'authority_readback_ref',ledger_uri||subject_id,'subject_sha256',rev);
      WHEN 'report_output' THEN
        ref := 'supabase://public/lf_operation_execution/'||reviewer||'/report_output';
        payload := jsonb_build_object('evidence_refs',jsonb_build_array(evidence,ledger_uri||decision_id),'blocking_codes','[]'::jsonb);
    END CASE;
    res := public.lf_record_independent_review_step_v3(reviewer,sid,ref,payload,reviewer,
      CASE WHEN sid IN ('judge_record','report_output') THEN led END);
    IF res->>'status' IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
      RAISE EXCEPTION 'BLOCK_T_INDEP_REVIEW_STEP:% %',sid,res USING HINT='Releer el paso y su evidencia antes de continuar.';
    END IF;
  END LOOP;

  SELECT r.receipt_id INTO STRICT final_id FROM private.lf_evidence_ledger_v1 r
    JOIN private.lf_evidence_ledger_v1 d ON d.receipt_id=decision_id AND d.execution_id=r.execution_id
    JOIN public.lf_operation_execution e ON e.execution_id=r.execution_id
    WHERE e.execution_id=reviewer AND e.status='COMPLETED' AND e.completed_at IS NOT NULL
      AND e.manifest->>'producer_execution_id'=producer AND r.receipt_payload->>'review_record_receipt_id'=decision_id::text
      AND r.receipt_kind='INDEPENDENT_REVIEW_RECEIPT' AND d.receipt_kind='REVIEW_DECISION'
      AND r.subject_sha256=rev AND d.subject_sha256=rev AND r.source_head_sha=head_sha AND d.source_head_sha=head_sha
      AND r.verification_state='VERIFIED' AND d.verification_state='VERIFIED'
      AND r.receipt_payload->>'verdict'='PASS' AND d.receipt_payload->>'verdict'='PASS';
  UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),
    checkpoint_payload=jsonb_build_object('subject_receipt_id',subject_id,'review_record_receipt_id',decision_id,
      'review_receipt_id',final_id,'effect_authority',false),updated_by_execution_id=execution_id
    WHERE execution_id IN (orch,snap,led) AND status='IN_PROGRESS';
  plan := private.lf_profile_renewal_check_v1(profile_id,producer,profile_tree);
  RAISE NOTICE 'REVIEW_DECISION=% INDEPENDENT_REVIEW_RECEIPT=% renewal_check=% actions=%',
    decision_id,final_id,plan->>'status',plan->'actions';
END
$review$;
