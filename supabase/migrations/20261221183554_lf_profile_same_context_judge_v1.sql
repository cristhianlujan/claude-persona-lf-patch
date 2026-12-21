BEGIN;
DO $predecessors$
DECLARE drift text[];
BEGIN
 SELECT array_agg(sig ORDER BY sig) INTO drift FROM (VALUES
   ('private.lf_profile_renewal_check_v1(text,text,text)','09363ff4e2fa104e400f3c12de79e8d16837dc807a603bd25138aa4f0ede3390'),
   ('private.lf_profile_renewal_scope_v1(text,text,text)','71969a0027a9c5b01e4360f6560371cd47eab86eda404f025f71edc3e55f0d73'),
   ('private.lf_profile_renewal_emit_v1(text,text,text,text,text)','cee5d3b219ddb0276c6e646a6866335ffb919e3b15ecbfa878ab46e8a3d3ad50'),
   ('public.lf_profile_execution_canonical_read_judge_v1(text)','6c17a01551d2b60c4c8d84d8afeeb9c55302d41ffd7a93ba774482745c6f75eb'),
   ('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)','ac0afa2a07ae664139ade82ca3706c2e4be7dcb21827dbb3808187f988cd2a16'),
   ('public.lf_ig_native_chat_receipt_append_v1(text,text,jsonb,text)','44ec67e1ea74512f9e2354d0aa6320c76b77ddda6df2dd01f74bf78059d30488'),
   ('public.lf_profile_step70_clean_eval_context_verify_v1(text,jsonb)','062e0453738aeeb85bcb46da185177297459a0bac819049774773d8fc7623c2c'),
   ('public.lf_profile_native_bridge_record_semantic_v1(text,jsonb,text,text)','50795b723eab67556670c41c2219f89c1ef3b76ec7440ef366d1f8b0a24aab8c'),
   ('public.lf_profile_native_bridge_record_report_v1(text,text,text)','052d9c0e8be8d7607ffc7799ffdb47f143bfab7df8c1bff7d2be4b3b07288494'),
   ('public.lf_profile_execution_terminal_authority_receipt_v1(text)','0d8eaa7c59674b9d93e263da29040a590c3de849f03aa25810602f3bef88d6c0'),
   ('public.lf_profile_semantic_independence_readback_v1(text)','6c2ca2d37d09dd3294b26e8a6f7d521c0a53bcf0d1ebeaf0e1b0605371a47834'),
   ('public.lf_profile_native_bridge_record_output_v1(text,jsonb,jsonb,text,text,text)','6192077d28bdfec74ca783f0d8807f5f40a08ca6617e2eb248fc79e8c85578fe'),
   ('public.lf_profile_step70_separate_call_preflight_v1(text,jsonb)','8351d9466b8e6f3e30ea936da9931d0d90ed0bba951fb35a74a8c06b7ad63cd2'),
   ('private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)','fc3d795b225d28856c558e899e9df847ffc902db53eba4fd80a0f377ff9e5e42'),
   ('public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','a3c3f03bee2375b26cb20fcc410efcfdf01160b3489ed8936519b32757597bf8')
 ) live(sig,h) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(sig)
 WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM h;
 IF drift IS NOT NULL THEN RAISE EXCEPTION 'PROFILE_JUDGE_PREDECESSOR_DRIFT:%',drift
 USING HINT='Read current function bodies and replay all changed contracts before retrying.'; END IF;
END $predecessors$;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-JUDGE-20261221",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness · orden del dueño 21/12/2026",
    "pr": "#6109",
    "codigo": "HARNESS-OWNER-DECISION-DATE-001",
    "titulo": "Origen de la fecha de autorización",
    "patron": "OWNER_DECISION_DATE_DRIFT",
    "descripcion": "owner_decision tomó el 21/12 al retomar C2a.",
    "causa_raiz": "Se confundió la instrucción de Dirección con la aprobación del dueño.",
    "prevencion": "Registrar la fecha y la referencia de la decisión original del dueño. Conservar por separado la reanudación.",
    "validacion": "Comparar owner_decision con la tarjeta original sin inventar la hora.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7920695732",
    "evidencia": "Tarjeta Aprobar C2a del 2026-12-18. Train 50858477305, siete escaladas resueltas. La instrucción del 2026-12-21 fue posterior."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-JUDGE-20261221",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CONTRATO",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "Harness · orden del dueño 21/12/2026",
    "pr": "#6311",
    "codigo": "PROFILE-JUDGE-SAME-CONTEXT-001",
    "titulo": "El juez es el procedimiento vigente en el mismo contexto",
    "patron": "PROFILE_JUDGE_CONTEXT_DRIFT",
    "descripcion": "El paso 70 degradaba un dictamen V3 válido y la renovación solicitaba otro recibo.",
    "causa_raiz": "Se confundió procedencia de la revisión con validez de la evidencia.",
    "prevencion": "Juez = procedimiento existente, mismo contexto; nunca proponer juez independiente. Conservar G05, evidencia vinculada, rúbrica y autorización de efectos.",
    "validacion": "Verificar el PASS del procedimiento con reviewer_is_producer=true y model_call_count=0. Rechazar otro contexto, evidencia alterada o controles fallidos.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6311",
    "evidencia": "EXEC-PROFILE-GATE2-1062AE840F5CE20EC3EF92F2, pasos 70 y 80. Orden del dueño del 21/12/2026."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_profile_same_context_judge_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   IF code0='PROFILE-JUDGE-SAME-CONTEXT-001' THEN item:=item||jsonb_build_object('pr','#'||(SELECT manifest->>'pr' FROM public.lf_operation_execution WHERE execution_id=tr)); END IF;
   expected:='NEW_ERROR';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
-- Supersede conflicting guidance only. Keep incident evidence and historical receipts intact.
UPDATE public.lf_error_knowledge k SET prevencion=replace(k.prevencion,f.old_text,f.new_text)
FROM (VALUES
 ('S26-INDEPENDENT-REVIEW-CALL-BINDING-GAP-001','For independent semantic reviews','For same-context semantic reviews'),
 ('PROFILE-SEMANTIC-CLOSURE-OVERCLAIM-001','Keep independent semantic review as the acceptance boundary.','Require the existing same-context semantic procedure for acceptance.'),
 ('LF-PROMO-INDEPENDENT-JUDGE-OWNER-20261114-001','juez separado','juicio en el mismo contexto'),
 ('LF-PROMO-SCREEN-CRITERION-MISPLACED-20261114-001','paso70 juez independiente','paso 70 con juez del mismo contexto'),
 ('LF-ROUTER-ACT0001-TYPED-TARGET-AUTHORITY-BYPASS-20261017-003','Require independent semantic','Require same-context semantic review'),
 ('LF-PE10-C5-REVIEW-LEDGER-PROOF-MISSING-20261021-001','final INDEPENDENT_REVIEW_RECEIPT','bound same-context semantic receipt'),
 ('GOV-EXTERNAL-API-JOB-POLICY-001','independent judge + inference','semantic procedure and inference')
) f(code,old_text,new_text)
WHERE k.codigo=f.code AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND strpos(k.prevencion,f.old_text)>0;
UPDATE public.lf_error_knowledge SET prevencion='Ejecutar el procedimiento semántico del mismo contexto. Vincular evidencia, versión y hash, registrar el dictamen y verificar su lectura antes de continuar.'
WHERE codigo='LF-PE10-C5-SEMANTIC-REVIEW-WAS-PENDING-20261021-001' AND prevencion LIKE '%distinct review context%';

CREATE OR REPLACE FUNCTION private.lf_profile_renewal_check_v1(p_code text, p_update text, p_tree text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE
 a public.lf_activos%rowtype; e public.lf_operation_execution%rowtype;
 q public.lf_qualification_receipts%rowtype; h text; s jsonb; d text;
 missing text[]:=ARRAY[]::text[]; review_id text; auth_id uuid; canary_id uuid;
BEGIN
 SELECT * INTO a FROM public.lf_activos WHERE codigo_activo=p_code
   AND tipo_activo='PERFIL' AND archived_at IS NULL;
 IF NOT FOUND OR a.metadata->>'last_update_execution_id' IS DISTINCT FROM p_update
   OR a.metadata#>>'{integral_creation,qualification_id}' IS NULL
   OR coalesce(p_tree,'') !~ '^[a-f0-9]{40}$'
 THEN RETURN jsonb_build_object('status','BLOCKED','actions',jsonb_build_array('RESOLVE_CURRENT_UPDATE_AND_QUALIFIED_SOURCE')); END IF;
 h:=a.metadata->>'last_governed_merge_sha';
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_update
   AND target_code=p_code AND operation_code='ACTUALIZACION_PERFIL_LF' AND target_type='PERFIL'
   AND status='COMPLETED' AND completed_at IS NOT NULL;
 IF NOT FOUND OR coalesce(h,'') !~ '^[a-f0-9]{40}$'
 THEN RETURN jsonb_build_object('status','BLOCKED','actions',jsonb_build_array('RECOVER_COMPLETED_GOVERNED_UPDATE')); END IF;
 SELECT jsonb_object_agg(z.step_id,z.evidence_payload) INTO s
 FROM public.lf_operation_execution_steps z
 JOIN public.lf_operation_step_judge_bindings j ON j.step_id=z.step_id
  AND j.operation_code=e.operation_code AND j.status='ACTIVE_ENFORCEMENT' AND j.clean_result_value=z.status
 WHERE z.execution_id=p_update;
 IF (s ?& ARRAY['github_readback','deterministic_validation','semantic_judge','regression_after',
    'post_merge_reconcile','close','report_output']) IS NOT TRUE
 OR s#>>'{post_merge_reconcile,merge_sha}' IS DISTINCT FROM h
 OR s#>>'{post_merge_reconcile,entrypoint_sha}' IS DISTINCT FROM a.metadata->>'entrypoint_sha'
 OR s#>>'{post_merge_reconcile,manifest_sha}' IS DISTINCT FROM a.metadata->>'manifest_sha'
 OR s#>>'{deterministic_validation,proof,technical_validation}' IS DISTINCT FROM 'PASS'
 OR coalesce(s#>>'{deterministic_validation,proof,proof_sha256}','') !~ '^[0-9a-f]{64}$'
 THEN missing:=array_append(missing,'RECOVER_EXACT_UPDATE_EVIDENCE'); END IF;
 s:=jsonb_build_object('profile_code',p_code,'update_execution_id',p_update,
   'creation_execution_id',a.metadata#>>'{integral_creation,creation_execution_id}',
   'merge_sha',h,'tree_sha',p_tree,'entrypoint_sha',a.metadata->>'entrypoint_sha',
   'manifest_sha',a.metadata->>'manifest_sha','proof_sha256',s#>>'{deterministic_validation,proof,proof_sha256}');
 d:=encode(extensions.digest(convert_to(s::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO q FROM public.lf_qualification_receipts
 WHERE subject_type='PERFIL' AND subject_code=p_code AND revision_sha256=d
 AND source_execution_id=p_update AND lifecycle_state_code='QUAL_QUALIFIED'
 AND qualified_at IS NOT NULL AND invalidated_at IS NULL
 AND qualification_input->'source_binding'=s;
 IF NOT FOUND THEN missing:=array_append(missing,'QUALIFY_AFFECTED_DEPENDENCIES'); END IF;
 -- Bind the actual recorded judge step to the exact revision. Retain identifiers
 -- already sealed in a completed qualification solely for historical readback.
 SELECT 'sha256:'||encode(sha256(convert_to(jsonb_build_array(d,z.execution_id,z.step_id,
     z.evidence_ref,z.evidence_payload)::text,'UTF8')),'hex') INTO review_id
 FROM public.lf_operation_execution_steps z
 JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code
 AND b.step_id=z.step_id AND b.status='ACTIVE_ENFORCEMENT' AND b.clean_result_value=z.status
 WHERE z.execution_id=p_update AND z.step_id='semantic_judge'
 AND nullif(btrim(z.evidence_ref),'') IS NOT NULL
 AND z.evidence_payload->>'recorded_by_rpc'='lf_record_profile_operation_step_v1'
 AND z.evidence_payload->>'derived_result'=z.status
 AND z.evidence_payload->>'mini_judge_result'=z.status
 AND z.evidence_payload->>'mini_judge_code'=z.evidence_payload->>'derived_by_judge'
 AND (z.evidence_payload->'independent'='false'::jsonb OR
     (z.evidence_payload->>'review_mode'='SAME_CONTEXT_NON_INDEPENDENT'
      AND z.evidence_payload->'independence_claimed'='false'::jsonb))
 AND z.evidence_payload->>'semantic_judge_result' IN ('PASS_SELF_REVIEW_NOT_INDEPENDENT','PASS_REVIEWED_CURRENT_CONTEXT','PASS')
 AND z.evidence_payload->'blocking_codes'='[]'::jsonb AND z.evidence_payload->'blocking_findings'='[]'::jsonb
 AND NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 other
 WHERE other.subject_sha256=d AND other.subject_ref=p_code AND other.receipt_kind='REVIEW_DECISION'
 AND other.verification_state='VERIFIED' AND other.receipt_payload->>'verdict' IS DISTINCT FROM 'PASS');
 IF review_id IS NOT NULL AND q.qualification_id IS NOT NULL THEN
   IF q.independent_review_ref->>'review_mode'='SAME_CONTEXT_NON_INDEPENDENT' THEN
     IF q.independent_review_ref->>'review_receipt_id' IS DISTINCT FROM review_id THEN review_id:=NULL; END IF;
   ELSIF q.qualification_authority='LF_PROFILE_RENEWAL_QUALIFICATION_V1'
     AND q.independent_review_ref->>'review_receipt_id' ~ '^[0-9a-f-]{36}$' THEN
     review_id:=q.independent_review_ref->>'review_receipt_id';
   ELSE review_id:=NULL; END IF;
 END IF;
 IF review_id IS NULL THEN missing:=array_append(missing,'RECOVER_BOUND_SEMANTIC_JUDGE_STEP'); END IF;
 SELECT v.receipt_id INTO canary_id FROM private.lf_evidence_ledger_v1 v
 WHERE v.receipt_payload->'renewal_binding'=s AND v.receipt_payload->>'verdict'='PASS'
 AND private.lf_profile_evidence_bound_v1(v.receipt_id,s->>'creation_execution_id',
 'CONSUMER_ADMISSION','PROFILE_ADMISSION_CANARY',p_code,d,h);
 IF canary_id IS NULL THEN missing:=array_append(missing,'VERIFY_REVISION_CANARY'); END IF;
 SELECT v.receipt_id INTO auth_id FROM private.lf_evidence_ledger_v1 v
 WHERE v.receipt_payload->'renewal_binding'=s AND v.receipt_payload->>'decision'='APPROVE'
 AND v.receipt_payload->>'qualification_id'=q.qualification_id::text
 AND v.receipt_payload->>'review_receipt_id'=review_id::text
 AND v.receipt_payload->>'canary_receipt_id'=canary_id::text
 AND private.lf_profile_evidence_bound_v1(v.receipt_id,s->>'creation_execution_id',
 'AUTHORITY_READBACK','PROFILE_FORMALIZATION_AUTHORIZATION',p_code,d,h);
 IF auth_id IS NULL THEN missing:=array_append(missing,'OBTAIN_RENEWAL_AUTHORIZATION'); END IF;
 RETURN jsonb_build_object('status',CASE WHEN cardinality(missing)=0 THEN 'READY' ELSE 'BLOCKED' END,
 'actions',missing,'source_binding',s,'revision_sha256',d,'qualification_id',q.qualification_id,
 'review_receipt_id',review_id,'canary_receipt_id',canary_id,'authority_receipt_id',auth_id);
END $function$;

CREATE OR REPLACE FUNCTION private.lf_profile_renewal_scope_v1(p_code text, p_update text, p_tree text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE plan jsonb; s jsonb; d text; h text; review_id text; base public.lf_qualification_receipts%rowtype;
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
 -- Reuse is scoped to the current suite. A clean judge cannot stand in for the
 -- affected checks and isolated canary required before emitting new receipts.
 IF NOT EXISTS (
   SELECT 1 FROM public.lf_operation_execution_steps z
   WHERE z.execution_id=p_update AND z.step_id='regression_after'
     AND z.status='STEP_PASS_WITH_EVIDENCE'
     AND z.evidence_payload->'blocking_codes'='[]'::jsonb
     AND z.evidence_payload->'blocking_findings'='[]'::jsonb
     AND nullif(btrim(z.evidence_ref),'') IS NOT NULL
     AND (z.evidence_payload->>'holdout_result') LIKE 'PASS%'
     AND (z.evidence_payload->>'adversarial_result') LIKE 'PASS%')
 THEN RAISE EXCEPTION 'RENEWAL_SCOPE_AMBIGUOUS_OR_MISSING'
   USING HINT='Recover the affected regression, holdout and adversarial evidence of this update.'; END IF;
 review_id:=plan->>'review_receipt_id';
 IF review_id IS NULL THEN RAISE EXCEPTION 'RENEWAL_SCOPE_AMBIGUOUS_OR_MISSING'
 USING HINT='Recover the clean semantic_judge receipt for the exact update.'; END IF;
 RETURN plan||jsonb_build_object('base_id',base.qualification_id,'verified_review',review_id);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
 RAISE EXCEPTION 'RENEWAL_SCOPE_AMBIGUOUS_OR_MISSING' USING HINT='Verify the current suite, the current-context judge, affected checks and isolated canary.';
END $function$;

CREATE OR REPLACE FUNCTION private.lf_profile_renewal_emit_v1(v_code text, p_update text, p_tree text, v_train text, p_phase text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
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
    jsonb_build_object('review_mode','SAME_CONTEXT_NON_INDEPENDENT','independence_claimed',false,'review_receipt_id',plan->>'verified_review')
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
 THEN RAISE EXCEPTION 'RENEWAL_QUALIFICATION_REQUIRED' USING HINT='Read back the successor and bound judge receipt before evidence.'; END IF;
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
     -- The revision digest exists only after merge. Read the bound proof from
     -- the same execution or its verified post-merge evidence, never a new judge.
     IF NOT EXISTS (SELECT 1 FROM (
        SELECT z.evidence_payload AS payload FROM public.lf_operation_execution_steps z
        JOIN public.lf_operation_step_judge_bindings b ON b.operation_code='ACTUALIZACION_PERFIL_LF'
          AND b.step_id=z.step_id AND b.status='ACTIVE_ENFORCEMENT' AND b.clean_result_value=z.status
        WHERE z.execution_id=p_update AND z.step_id IN ('semantic_judge','regression_after','post_merge_reconcile','close','report_output')
        UNION ALL
        SELECT v.receipt_payload FROM private.lf_evidence_ledger_v1 v
        WHERE v.execution_id=p_update AND v.subject_type='PERFIL' AND v.subject_ref=v_code
          AND v.subject_sha256=plan->>'revision_sha256' AND v.source_head_sha=v_head
          AND v.verification_state='VERIFIED' AND v.verified_at IS NOT NULL AND v.receipt_payload->>'verdict'='PASS'
     ) evidence WHERE (evidence.payload->'evidence_refs') @> jsonb_build_array(
         'lf://renewal/'||(plan->>'revision_sha256')||'/reuse/'||(plan->>'base_id'),
         'lf://renewal/'||(plan->>'revision_sha256')||'/affected/pass/'||(s->>'proof_sha256'),
         'lf://renewal/'||(plan->>'revision_sha256')||'/canary/pass'))
     THEN RAISE EXCEPTION 'RENEWAL_SCOPE_AMBIGUOUS_OR_MISSING' USING HINT='Supply the verified revision canary via the existing evidence route before formalization.'; END IF;
     v_key:='profile_canary_binding'; v_cap:='CONSUMER_ADMISSION';
     v_authority_ref:='supabase://public/lf_operation_execution_steps/'||p_update||'/semantic_judge';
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
END $function$;

CREATE OR REPLACE FUNCTION public.lf_profile_execution_canonical_read_judge_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_input public.lf_operation_execution_steps%rowtype;
  v_context public.lf_operation_execution_steps%rowtype;
  v_execute public.lf_operation_execution_steps%rowtype;
  v_validate public.lf_operation_execution_steps%rowtype;
  v_handoff jsonb;
  v_handoff_validation jsonb;
  v_profile_slug text;
  v_pc jsonb;
  v_out jsonb;
  v_direct_rules jsonb;
  v_blockers jsonb;
  v_assumptions jsonb;
  v_direct_ref text;
  v_effective_ref text;
  v_subject text;
  v_direct_count integer;
  v_effective_count integer;
  v_candidate_digest text;
  v_scope_digest text;
  v_out_text text;
  v_hard jsonb:='[]'::jsonb;
  v_body jsonb;
  v_family_gate jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'verdict','BLOCKED_DETERMINISTIC_CANONICAL_READ',
      'blocking_codes',jsonb_build_array('CANONICAL_READ_EXECUTION_ID_REQUIRED'),
      'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
      'producer_independence_proven',false,'review_mode','CURRENT_CONTEXT_REVIEW',
      'model_call_count',0
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_EXECUTION_AUTHORITY_INVALID');
  ELSE
    v_handoff:=e.manifest->'router_profile_handoff';

    IF e.operation_code<>'EJECUCION_PERFIL_LF'
       OR e.target_type<>'PERFIL'
       OR e.status NOT IN ('IN_PROGRESS','COMPLETED')
       OR e.manifest->>'executor_mode'<>'GPT_NATIVE'
       OR e.manifest->>'executor_provider'<>'OPENAI_CHATGPT_NATIVE'
       OR coalesce((e.manifest->>'read_only')::boolean,false) IS NOT TRUE
       OR coalesce((e.manifest->>'no_write')::boolean,false) IS NOT TRUE
       OR e.manifest#>>'{router_profile_handoff,channel}'<>'PRODUCTO'
       OR e.manifest#>>'{router_profile_handoff,business}'<>'LF'
       OR e.manifest#>>'{router_profile_handoff,semantic_request,router_action_binding,profile_task_intent}'
            <>'READ_PRODUCT_DEFINITION'
       OR e.manifest#>>'{router_profile_handoff,semantic_request,router_action_binding,input_governance_requirement}'
            <>'NOT_REQUIRED_CANONICAL_READ'
    THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_EXECUTION_AUTHORITY_INVALID');
    END IF;

    v_handoff_validation:=public.lf_router_profile_execution_handoff_validate_v1(
      v_handoff,
      v_handoff->>'literal_request',
      e.target_code
    );

    IF coalesce((v_handoff_validation->>'valid')::boolean,false) IS NOT TRUE
       OR v_handoff->>'profile_code' IS DISTINCT FROM e.target_code THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_PROFILE_HANDOFF_INVALID');
    END IF;

    SELECT a.metadata->>'profile_slug'
      INTO v_profile_slug
    FROM public.lf_activos a
    WHERE a.codigo_activo=e.target_code
      AND a.tipo_activo='PERFIL'
      AND a.archived_at IS NULL
    LIMIT 1;

    IF nullif(v_profile_slug,'') IS NULL THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_PROFILE_REGISTRY_UNRESOLVED');
    END IF;
  END IF;

  SELECT * INTO v_input
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='input_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_input.step_id IS NULL
     OR v_input.evidence_payload#>>'{input_governance,status}'<>'NOT_REQUIRED'
     OR v_input.evidence_payload#>>'{input_governance,decision}'<>'SKIP'
     OR v_input.evidence_payload#>>'{input_governance,profile_task_intent}'<>'READ_PRODUCT_DEFINITION'
     OR v_input.evidence_payload#>>'{input_governance,input_governance_requirement}'<>'NOT_REQUIRED_CANONICAL_READ'
     OR coalesce((v_input.evidence_payload#>>'{input_governance,continuation_allowed}')::boolean,false) IS NOT TRUE
     OR coalesce((v_input.evidence_payload#>>'{input_governance,router_reentry_required}')::boolean,true) IS TRUE
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_INPUT_GOVERNANCE_INVALID');
  END IF;

  v_scope_digest:=v_input.evidence_payload->>'scope_authority_packet_sha256';
  IF coalesce(v_scope_digest,'') !~ '^sha256:[0-9a-f]{64}$' THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_SCOPE_DIGEST_INVALID');
  END IF;

  SELECT * INTO v_context
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='context_admission'
    AND status='STEP_PASS_WITH_EVIDENCE';

  v_pc:=v_context.evidence_payload#>'{context_capsule,channel_context,product_context}';
  IF v_context.step_id IS NULL
     OR jsonb_typeof(v_pc)<>'object'
     OR v_pc->>'schema_version'<>'LF_PRODUCT_CANONICAL_RULE_READ_V1'
     OR nullif(v_pc->>'subject_ref','') IS NULL
     OR nullif(v_pc->>'direct_rules_ref','') IS NULL
     OR nullif(v_pc->>'effective_rules_ref','') IS NULL
     OR coalesce(v_pc->>'direct_rule_count','') !~ '^[0-9]+$'
     OR coalesce(v_pc->>'effective_rule_count','') !~ '^[0-9]+$'
     OR jsonb_typeof(v_pc->'direct_rules')<>'array'
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_CONTEXT_INVALID');
  ELSE
    v_subject:=v_pc->>'subject_ref';
    v_direct_ref:=v_pc->>'direct_rules_ref';
    v_effective_ref:=v_pc->>'effective_rules_ref';
    v_direct_count:=(v_pc->>'direct_rule_count')::integer;
    v_effective_count:=(v_pc->>'effective_rule_count')::integer;
    v_direct_rules:=v_pc->'direct_rules';

    IF v_direct_count<=0
       OR v_effective_count<v_direct_count
       OR jsonb_array_length(v_direct_rules)<>v_direct_count
       OR EXISTS(
         SELECT 1
         FROM jsonb_array_elements(v_direct_rules) r(value)
         WHERE jsonb_typeof(r.value)<>'array'
           OR jsonb_array_length(r.value)<>3
           OR EXISTS(
             SELECT 1
             FROM jsonb_array_elements(r.value) f(value)
             WHERE jsonb_typeof(f.value)<>'string'
               OR nullif(btrim(f.value#>>'{}'),'') IS NULL
           )
       )
    THEN
      v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_RULE_PROJECTION_INVALID');
    END IF;
  END IF;

  SELECT * INTO v_execute
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='execute_profile'
    AND status='STEP_PASS_WITH_EVIDENCE';

  SELECT * INTO v_validate
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='output_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';

  v_out:=v_execute.evidence_payload->'profile_output';
  v_candidate_digest:=v_execute.evidence_payload->>'candidate_digest';
  -- LF family reuse V1-V5: content finding, not a transport hard-block.
  v_family_gate:=public.lf_input_family_claims_gate_for_run_v1(p_execution_id,v_out);
  IF v_family_gate->>'status'='RETURN_TO_WORKER' THEN
    RETURN jsonb_build_object('status','RETURN_TO_WORKER',
      'verdict','FAMILY_REUSE_CONTENT_REPAIR_REQUIRED',
      'continuation_allowed',true,'automatic_rule_creation',false,
      'next_action','REPAIR_NATIVE_PROFILE_OUTPUT_SAME_RUN',
      'family_reuse_gate',v_family_gate);
  END IF;

  IF v_execute.step_id IS NULL
     OR jsonb_typeof(v_out)<>'object'
     OR coalesce(v_candidate_digest,'') !~ '^sha256:[0-9a-f]{64}$'
     OR v_candidate_digest IS DISTINCT FROM
        'sha256:'||encode(
          extensions.digest(convert_to(v_out::text,'UTF8'),'sha256'),'hex'
        )
     OR (
       nullif(v_out->>'worker','') IS NOT NULL
       AND nullif(v_profile_slug,'') IS NOT NULL
       AND v_out->>'worker' IS DISTINCT FROM v_profile_slug
     )
     OR (
       nullif(v_out->>'self_verdict','') IS NOT NULL
       AND v_out->>'self_verdict'<>'PASS'
     )
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_PRODUCER_OUTPUT_INVALID');
  END IF;

  IF v_validate.step_id IS NULL
     OR v_validate.evidence_payload->>'output_contract_result'<>'PASS'
     OR coalesce((v_validate.evidence_payload#>>'{deterministic_validation,valid}')::boolean,false) IS NOT TRUE
     OR v_validate.evidence_payload#>>'{deterministic_validation,status}'<>'PASS'
     OR v_validate.evidence_payload->>'raw_output_sha256'
          IS DISTINCT FROM substr(v_candidate_digest,8)
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_OUTPUT_VALIDATOR_NOT_PASS');
  END IF;

  v_out_text:=coalesce(v_out::text,'');

  -- Capability-level semantic binding: the producer schema may vary by profile,
  -- but the canonical subject, both authoritative refs and both server-derived
  -- counts must be represented in the validated candidate.
  IF nullif(v_subject,'') IS NULL
     OR nullif(v_direct_ref,'') IS NULL
     OR nullif(v_effective_ref,'') IS NULL
     OR position(v_subject in v_out_text)=0
     OR position(v_direct_ref in v_out_text)=0
     OR position(v_effective_ref in v_out_text)=0
     OR position(v_direct_count::text in v_out_text)=0
     OR position(v_effective_count::text in v_out_text)=0
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_MATERIAL_CLAIMS_NOT_DERIVED');
  END IF;

  v_blockers:=v_out#>'{deliverable_created,blockers}';
  v_assumptions:=v_out#>'{deliverable_created,open_assumptions}';

  IF (v_blockers IS NOT NULL AND (
        jsonb_typeof(v_blockers)<>'array'
        OR jsonb_array_length(v_blockers)<>0
      ))
     OR (v_assumptions IS NOT NULL AND (
        jsonb_typeof(v_assumptions)<>'array'
        OR jsonb_array_length(v_assumptions)<>0
      ))
  THEN
    v_hard:=v_hard||jsonb_build_array('CANONICAL_READ_UNRESOLVED_BLOCKER_OR_ASSUMPTION');
  END IF;

  IF jsonb_array_length(v_hard)>0 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'verdict','BLOCKED_DETERMINISTIC_CANONICAL_READ',
      'validator_status',case
        when v_validate.evidence_payload#>>'{deterministic_validation,status}'='PASS'
          then 'PASS' else 'BLOCKED' end,
      'producer_independence_proven',false,'review_mode','CURRENT_CONTEXT_REVIEW',
      'model_call_count',0,
      'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
      'candidate_sha256',case
        when coalesce(v_candidate_digest,'') ~ '^sha256:[0-9a-f]{64}$'
          then substr(v_candidate_digest,8) else null end,
      'scope_packet_sha256',case
        when coalesce(v_scope_digest,'') ~ '^sha256:[0-9a-f]{64}$'
          then substr(v_scope_digest,8) else null end,
      'blocking_codes',v_hard,
      'unsupported_claims','[]'::jsonb,
      'result',jsonb_build_object(
        'verdict','BLOCKED_DETERMINISTIC_CANONICAL_READ',
        'candidate_sha256',case
          when coalesce(v_candidate_digest,'') ~ '^sha256:[0-9a-f]{64}$'
            then substr(v_candidate_digest,8) else null end,
        'scope_packet_sha256',case
          when coalesce(v_scope_digest,'') ~ '^sha256:[0-9a-f]{64}$'
            then substr(v_scope_digest,8) else null end,
        'unsupported_claims','[]'::jsonb,
        'blocking_codes',v_hard
      )
    );
  END IF;

  v_body:=jsonb_build_object(
    'status','PASS',
    'verdict','PASS_REVIEWED_CURRENT_CONTEXT',
    'validator_status','PASS',
    'producer_independence_proven',false,'review_mode','CURRENT_CONTEXT_REVIEW',
    'model_call_count',0,
    'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
    'candidate_sha256',substr(v_candidate_digest,8),
    'scope_packet_sha256',substr(v_scope_digest,8),
    'unsupported_claims','[]'::jsonb,
    'deterministic_readback',jsonb_build_object(
      'profile_task_intent','READ_PRODUCT_DEFINITION',
      'input_governance_requirement','NOT_REQUIRED_CANONICAL_READ',
      'product_context_schema','LF_PRODUCT_CANONICAL_RULE_READ_V1',
      'subject_ref',v_subject,
      'direct_rule_count',v_direct_count,
      'effective_rule_count',v_effective_count,
      'direct_rules_ref',v_direct_ref,
      'effective_rules_ref',v_effective_ref,
      'output_validator','PASS',
      'no_write',true
    ),
    'result',jsonb_build_object(
      'verdict','PASS_REVIEWED_CURRENT_CONTEXT',
      'judge_mode','DETERMINISTIC_CANONICAL_READ_V1',
      'candidate_sha256',substr(v_candidate_digest,8),
      'scope_packet_sha256',substr(v_scope_digest,8),
      'unsupported_claims','[]'::jsonb,
      'blocking_codes','[]'::jsonb
    )
  );
  RETURN v_body;
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_execution_trust_validation_v2(p_execution_id text, p_step_id text, p_evidence_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  base jsonb;
  e public.lf_operation_execution%rowtype;
  input_step public.lf_operation_execution_steps%rowtype;
  execute_step public.lf_operation_execution_steps%rowtype;
  semantic_step public.lf_operation_execution_steps%rowtype;
  input_binding public.lf_operation_step_judge_bindings%rowtype;
  execute_binding public.lf_operation_step_judge_bindings%rowtype;
  semantic_binding public.lf_operation_step_judge_bindings%rowtype;
  packet jsonb;
  packet_body jsonb;
  expected_digest text;
  scope_digest text;
  candidate_digest text;
  semantic_result jsonb;
  canonical_read_judge jsonb;
  v_j18_receipt jsonb; v_j18_refs jsonb;
  hard jsonb := '[]'::jsonb;
begin
  base:=public.lf_profile_execution_trust_validation_v1(
    p_execution_id,p_step_id,p_evidence_payload
  );
  if coalesce((base->>'valid')::boolean,false) is not true then
    return base;
  end if;

  select * into e
  from public.lf_operation_execution
  where execution_id=p_execution_id;
  if not found then
    return jsonb_build_object(
      'valid',false,'code','PROFILE_EXECUTION_V2_BINDING_INVALID',
      'details',jsonb_build_object('execution_id',p_execution_id),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  if p_step_id='input_validate' then
    packet:=p_evidence_payload->'scope_authority_packet';
    scope_digest:=p_evidence_payload->>'scope_authority_packet_sha256';
    if jsonb_typeof(packet)<>'object'
       or coalesce(packet->>'packet_version','')<>'LF_SCOPE_AUTHORITY_PACKET_V1'
       or packet->>'execution_id' is distinct from p_execution_id
       or packet->>'subject_ref' is distinct from
          'supabase://public.lf_operation_execution/'||p_execution_id||'#manifest'
       or packet->>'canonicalization_rule' is distinct from
          'POSTGRES_JSONB_TEXT_UTF8_SHA256_V1'
       or jsonb_typeof(packet->'authorized_requirements')<>'array'
       or jsonb_array_length(packet->'authorized_requirements')=0
       or jsonb_typeof(packet->'constraints')<>'array'
       or jsonb_typeof(packet->'forbidden_changes')<>'array'
       or coalesce(scope_digest,'') !~ '^sha256:[0-9a-f]{64}$'
    then
      hard:=hard||jsonb_build_array('scope_authority_packet_shape_invalid');
    else
      packet_body:=packet-'sha256';
      expected_digest:='sha256:'||
        encode(extensions.digest(convert_to(packet_body::text,'UTF8'),'sha256'),'hex');
      if scope_digest is distinct from expected_digest
         or packet->>'sha256' is distinct from expected_digest then
        hard:=hard||jsonb_build_array('scope_authority_packet_digest_mismatch');
      end if;
    end if;

  elsif p_step_id='semantic_judge' then
    select * into input_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='input_validate'
      and status='ACTIVE_ENFORCEMENT';
    select * into input_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='input_validate';

    select * into execute_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='execute_profile'
      and status='ACTIVE_ENFORCEMENT';
    select * into execute_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='execute_profile';

    if input_step.step_id is null
       or input_step.status<>input_binding.clean_result_value then
      hard:=hard||jsonb_build_array('input_validate_predecessor_not_clean');
    end if;
    if execute_step.step_id is null
       or execute_step.status<>execute_binding.clean_result_value then
      hard:=hard||jsonb_build_array('execute_profile_predecessor_not_clean');
    end if;

    scope_digest:=input_step.evidence_payload->>'scope_authority_packet_sha256';
    candidate_digest:=execute_step.evidence_payload->>'candidate_digest';
    semantic_result:=p_evidence_payload->'semantic_judge_result';
    if semantic_result->>'judge_mode'='DETERMINISTIC_CANONICAL_READ_V1' then
      canonical_read_judge:=public.lf_profile_execution_canonical_read_judge_v1(p_execution_id);
    end if;

    if jsonb_typeof(semantic_result)<>'object'
       or semantic_result->>'status' is distinct from 'PASS'
       or semantic_result->>'validator_status' is distinct from 'PASS'
       or (
         (
           semantic_result->>'judge_mode'='DETERMINISTIC_CANONICAL_READ_V1'
           and canonical_read_judge->>'status'='PASS'
           and semantic_result is not distinct from canonical_read_judge
         )
         or (
           semantic_result->>'verdict'='PASS_REVIEWED_CURRENT_CONTEXT'
           and semantic_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
           and semantic_result->>'reviewer_is_producer'='true'
           and semantic_result->'model_call_count'='0'::jsonb
           and coalesce((semantic_result->>'producer_independence_proven')::boolean,true) is false
           and semantic_result#>>'{judge_v3_evidence,candidate_sha256}'=semantic_result->>'candidate_sha256'
           and semantic_result#>>'{judge_v3_evidence,scope_packet_sha256}'=semantic_result->>'scope_packet_sha256'
           and semantic_result#>'{judge_v3_evidence,unsupported_claims}'='[]'::jsonb
           and semantic_result#>'{judge_v3_evidence,blocking_codes}'='[]'::jsonb
           and jsonb_typeof(semantic_result#>'{judge_v3_evidence,source_refs}')='array'
           and semantic_result#>'{judge_v3_evidence,source_refs}'<>'[]'::jsonb
           and jsonb_typeof(semantic_result#>'{judge_v3_evidence,resolved_context_refs}')='array'
           and semantic_result#>'{judge_v3_evidence,resolved_context_refs}'<>'[]'::jsonb
           and semantic_result#>>'{judge_v3_evidence,verdict}'='PASS_REVIEWED_CURRENT_CONTEXT'
           and semantic_result#>>'{judge_v3_evidence,review_mode}'='CURRENT_CONTEXT_REVIEW'
           and semantic_result#>>'{judge_v3_evidence,reviewer_is_producer}'='true'
           and semantic_result#>>'{judge_v3_evidence,producer_independence_proven}'='false'
           and semantic_result#>>'{judge_v3_evidence,model_call_count}'='0'
           and semantic_result#>>'{judge_v3_evidence,router_direct_consistency}'='NOT_TESTED'
           and semantic_result#>>'{judge_v3_evidence,decision_checks,router_direct_consistency,result}'='not_applicable'
           and semantic_result#>>'{judge_v3_evidence,decision_checks,router_direct_consistency,applicability}'='ROUTER_ONLY'
           and semantic_result#>>'{judge_v3_evidence,counterfactual_result}'='PASS'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,context_resolution_valid,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,evidence_supported,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,decision_resolves_objective,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,authority_resolution_valid,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,constraints_preserved,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,claims_authorized,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,materiality_handled_correctly,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,tradeoff_defensible,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,acceptance_detects_wrong_implementation,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,handoff_implementation_ready,result}'='true'
             and semantic_result#>>'{judge_v3_evidence,decision_checks,counterfactual_trajectory,result}'='true'
         )
         or (
           semantic_result->>'verdict'='PASS_TRAIN_EVIDENCE_AUTOMATICO'
           and semantic_result->>'review_mode'='TRAIN_EVIDENCE_AUTOMATICO'
           and semantic_result IS NOT DISTINCT FROM public.lf_ig_step70_functional_train_auto_v1(p_execution_id)
         )
       ) is not true
       or coalesce(candidate_digest,'') !~ '^sha256:[0-9a-f]{64}$'
       or coalesce(scope_digest,'') !~ '^sha256:[0-9a-f]{64}$'
       or 'sha256:'||coalesce(semantic_result->>'candidate_sha256','')
          is distinct from candidate_digest
       or 'sha256:'||coalesce(semantic_result->>'scope_packet_sha256','')
          is distinct from scope_digest
       or jsonb_typeof(semantic_result->'result') is distinct from 'object'
       or semantic_result#>>'{result,verdict}'
          is distinct from semantic_result->>'verdict'
       or semantic_result#>>'{result,candidate_sha256}'
          is distinct from semantic_result->>'candidate_sha256'
       or semantic_result#>>'{result,scope_packet_sha256}'
          is distinct from semantic_result->>'scope_packet_sha256'
       or jsonb_typeof(p_evidence_payload->'unsupported_claims')<>'array'
       or jsonb_array_length(p_evidence_payload->'unsupported_claims')<>0
       or jsonb_typeof(semantic_result#>'{result,unsupported_claims}') is distinct from 'array'
       or jsonb_array_length(semantic_result#>'{result,unsupported_claims}')<>0
       or jsonb_typeof(semantic_result#>'{result,blocking_codes}') is distinct from 'array'
       or jsonb_array_length(semantic_result#>'{result,blocking_codes}')<>0
    then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;

  elsif p_step_id='report_output' then
    select * into semantic_binding
    from public.lf_operation_step_judge_bindings
    where operation_code='EJECUCION_PERFIL_LF'
      and step_id='semantic_judge'
      and status='ACTIVE_ENFORCEMENT';
    select * into semantic_step
    from public.lf_operation_execution_steps
    where execution_id=p_execution_id and step_id='semantic_judge';

    if semantic_step.step_id is null
       or semantic_step.status<>semantic_binding.clean_result_value then
      hard:=hard||jsonb_build_array('semantic_judge_predecessor_not_clean');
    end if;

    if p_evidence_payload->>'result' is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,verdict}'
       or p_evidence_payload->>'profile_code' is distinct from e.target_code
       or p_evidence_payload->>'execution_id' is distinct from p_execution_id
       or coalesce((p_evidence_payload->>'no_write_performed')::boolean,false) is not true
       or p_evidence_payload->>'candidate_sha256'
          is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
       or p_evidence_payload->>'scope_packet_sha256'
          is distinct from semantic_step.evidence_payload#>>'{semantic_judge_result,scope_packet_sha256}'
    then
      hard:=hard||jsonb_build_array('report_output_semantic_binding_invalid');
    end if;
  end if;

  -- This is the exact LF J18 repair pilot, not a generic read-only diagnosis.
  -- It has no automatic write. Completion requires the existing Train readback.
  IF e.target_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND public.lf_j18_scope_requested_v1(e.manifest->'router_profile_handoff') AND p_step_id IN ('execute_profile','report_output') THEN
    IF p_step_id='execute_profile' THEN v_j18_refs:=public.lf_j18_effect_refs_from_profile_output_v1(p_execution_id,p_evidence_payload->'profile_output');
    ELSE
      SELECT public.lf_j18_effect_refs_from_profile_output_v1(p_execution_id,s.evidence_payload->'profile_output') INTO v_j18_refs FROM public.lf_operation_execution_steps s
      WHERE s.execution_id=p_execution_id AND s.step_id='execute_profile' AND s.status='STEP_PASS_WITH_EVIDENCE';
    END IF;
    IF jsonb_typeof(v_j18_refs) IS DISTINCT FROM 'object' OR nullif(btrim(coalesce(v_j18_refs->>'skill_run_id','')),'') IS NULL OR nullif(btrim(coalesce(v_j18_refs->>'train_execution_id','')),'') IS NULL THEN
      RETURN jsonb_build_object('valid',false,'code','J18_GOVERNED_EFFECT_PENDING','details',jsonb_build_object('step_id',p_step_id,'next_action','CONTINUE_EXISTING_TRAIN_AND_READBACK'), 'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
    END IF;
    v_j18_receipt:=public.lf_j18_train_effect_readback_v1(p_execution_id,v_j18_refs->>'skill_run_id',v_j18_refs->>'train_execution_id');
    IF v_j18_receipt->>'status' IS DISTINCT FROM 'EFFECT_READBACK_VERIFIED' OR v_j18_receipt->'effect_verified' IS DISTINCT FROM 'true'::jsonb THEN
      RETURN jsonb_build_object('valid',false,'code',coalesce(v_j18_receipt->>'code','J18_GOVERNED_EFFECT_PENDING'),'details',jsonb_build_object('step_id',p_step_id,'effect_verified',false),'server_assertions','[]'::jsonb,'server_hard_fails',jsonb_build_array('server_validation_failed'));
    END IF;
  END IF;
  if jsonb_array_length(hard)>0 then
    return jsonb_build_object(
      'valid',false,
      'code','PROFILE_EXECUTION_SERVER_VALIDATION_V2_FAILED',
      'details',jsonb_build_object('step_id',p_step_id,'hard_fails',hard),
      'server_assertions','[]'::jsonb,
      'server_hard_fails',jsonb_build_array('server_validation_failed')
    );
  end if;

  return jsonb_build_object(
    'valid',true,
    'code','PROFILE_EXECUTION_SERVER_VALIDATED_V2',
    'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id)||CASE WHEN v_j18_receipt IS NOT NULL THEN jsonb_build_object('j18_effect_readback',v_j18_receipt) ELSE '{}'::jsonb END,
    'server_assertions',jsonb_build_array('server_validated'),
    'server_hard_fails','[]'::jsonb
  );
end
$function$;

CREATE OR REPLACE FUNCTION public.lf_ig_native_chat_receipt_append_v1(p_execution_id text, p_kind text, p_event jsonb, p_writer_receipt_ref text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 s40 public.lf_operation_execution_steps%ROWTYPE;
 s50 public.lf_operation_execution_steps%ROWTYPE;
 s60 public.lf_operation_execution_steps%ROWTYPE;
 r public.lf_ig_native_chat_receipt_v1%ROWTYPE;
 existing public.lf_ig_native_chat_receipt_v1%ROWTYPE;
 n integer:=0;
 wanted integer;
 tip text:=repeat('0',64);
 calc text;
 nonce_value text;
 candidate text;
 scope_hash text;
 bundle_hash text;
 source_schema text;
 source_eval text;
 req jsonb;
 producer jsonb;
 prev_kind text;
 writer_sha text;
 raw_sha text;
 chain_sha text;
 raw_text_value text;
 event_final jsonb;
 event_readback jsonb;
BEGIN
 -- Only the official service_role RPC can invoke this function (GRANT below).
 IF coalesce(p_execution_id,'') !~ '^EXEC-[A-Za-z0-9_-]{8,}$'
   OR p_kind IS NULL OR p_kind NOT IN ('REQUEST','EXECUTOR','JUDGE')
   OR jsonb_typeof(p_event) IS DISTINCT FROM 'object'
   OR nullif(btrim(coalesce(p_writer_receipt_ref,'')),'') IS NULL
 THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_INPUT_DRIFT'); END IF;

 -- All provenance and chain linkage are server-owned. Never trust caller hashes/nonce.
 IF p_event ?| ARRAY[
   'stage','execution_id','nonce','candidate_sha256','scope_packet_sha256',
   'frozen_bundle_sha256','seq','raw_text','raw_sha256','prev_sha256',
   'chain_sha256','writer_receipt_sha256','writer_receipt_ref','recorded_at'
 ] THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_CALLER_PROVENANCE_DRIFT'); END IF;

 -- Serializes all issues and replays on this SAME governed RUN.
 SELECT * INTO e FROM public.lf_operation_execution
 WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND OR e.status<>'IN_PROGRESS'
   OR e.operation_code<>'EJECUCION_PERFIL_LF'
   OR e.target_type<>'PERFIL'
   OR e.target_code<>'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
   OR e.manifest->>'executor_mode'<>'GPT_NATIVE'
   OR e.manifest->>'executor_provider'<>'OPENAI_CHATGPT_NATIVE'
   OR e.manifest->>'governed_repair_write'<>'true'
   OR e.manifest->>'no_promotion'<>'true'
   OR e.manifest ? 'queue_request_id'
   OR nullif(e.manifest->>'runtime_target','') IS NOT NULL
 THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_RUN_AUTHORITY_DRIFT'); END IF;

 SELECT * INTO s40 FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='input_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT * INTO s50 FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='execute_profile'
    AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT * INTO s60 FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='output_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';
 IF s40.step_id IS NULL OR s50.step_id IS NULL OR s60.step_id IS NULL
 OR s60.evidence_payload#>>'{deterministic_validation,status}' IS DISTINCT FROM 'PASS'
 OR s60.evidence_payload->>'output_contract_result' IS DISTINCT FROM 'PASS'
 THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_UPSTREAM_NOT_PASS_DRIFT'); END IF;

 candidate:=s50.evidence_payload->>'raw_output_sha256';
 scope_hash:=replace(coalesce(s40.evidence_payload->>'scope_authority_packet_sha256',''),
     'sha256:','');
 source_schema:=s50.evidence_payload#>>'{profile_output,profile_pack_id}';
 source_eval:=s60.evidence_payload#>>'{deterministic_validation,source_bound_validation,schema}';
 IF coalesce(candidate,'') !~ '^[0-9a-f]{64}$'
 OR coalesce(scope_hash,'') !~ '^[0-9a-f]{64}$'
 OR s50.evidence_ref IS NULL OR s50.evidence_ref=''
 OR s50.evidence_payload->'profile_output' IS NULL
 OR encode(extensions.digest(
       convert_to((s50.evidence_payload->'profile_output')::text,'UTF8'),
       'sha256'),'hex') IS DISTINCT FROM candidate
 OR s60.evidence_payload->>'raw_output_sha256' IS DISTINCT FROM candidate
 OR nullif(source_schema,'') IS NULL
 OR nullif(source_eval,'') IS NULL
 THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_SOURCE_SHA_DRIFT'); END IF;

 bundle_hash:=encode(extensions.digest(convert_to(
    'LF_STEP70_FROZEN_BUNDLE_V1|'||candidate||'|'||scope_hash||'|'||s50.evidence_ref,
    'UTF8'),'sha256'),'hex');

 -- Read and verify the complete existing chain before ANY replay or append.
 FOR r IN SELECT * FROM public.lf_ig_native_chat_receipt_v1
  WHERE execution_id=p_execution_id ORDER BY seq LOOP
   n:=n+1;
   IF n>3 OR r.seq<>n
    OR r.kind<>(CASE n WHEN 1 THEN 'REQUEST' WHEN 2 THEN 'EXECUTOR' WHEN 3 THEN 'JUDGE' END)
   THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','LF_NATIVE_CHAT_WRITER_SEQUENCE_DRIFT'); END IF;
   IF encode(extensions.digest(convert_to(r.raw_text,'UTF8'),'sha256'),'hex')
       IS DISTINCT FROM r.raw_sha256
    OR r.prev_sha256 IS DISTINCT FROM tip
    OR encode(extensions.digest(convert_to(
        r.writer_receipt_ref||'|'||r.raw_sha256,'UTF8'),'sha256'),'hex')
          IS DISTINCT FROM r.writer_receipt_sha256
   THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','LF_NATIVE_CHAT_WRITER_RAW_OR_WRITER_SHA_DRIFT'); END IF;
   calc:=encode(extensions.digest(convert_to(
     'LF_NATIVE_CHAT_EVENT_V1|'||r.execution_id||'|'||r.seq::text||'|'||
      r.kind||'|'||r.raw_sha256||'|'||r.prev_sha256||'|'||
      r.writer_receipt_sha256,'UTF8'),'sha256'),'hex');
   IF calc IS DISTINCT FROM r.chain_sha256
   THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','LF_NATIVE_CHAT_WRITER_CHAIN_DRIFT'); END IF;
   event_readback:=r.raw_text::jsonb;
   IF jsonb_typeof(event_readback) IS DISTINCT FROM 'object'
     OR event_readback->>'stage' IS DISTINCT FROM r.kind
     OR event_readback->>'execution_id' IS DISTINCT FROM p_execution_id
     OR event_readback->>'candidate_sha256' IS DISTINCT FROM candidate
     OR event_readback->>'scope_packet_sha256' IS DISTINCT FROM scope_hash
     OR event_readback->>'frozen_bundle_sha256' IS DISTINCT FROM bundle_hash
     OR coalesce(event_readback->>'nonce','')=''
     OR (nonce_value IS NOT NULL
          AND event_readback->>'nonce' IS DISTINCT FROM nonce_value)
   THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','LF_NATIVE_CHAT_WRITER_CONTEXT_BINDING_DRIFT'); END IF;
   IF n=1 THEN
     req:=event_readback;
     nonce_value:=event_readback->>'nonce';
   ELSIF n=2 THEN producer:=event_readback;
   END IF;
   tip:=r.chain_sha256;
 END LOOP;

 wanted:=CASE p_kind WHEN 'REQUEST' THEN 1 WHEN 'EXECUTOR' THEN 2 ELSE 3 END;
 -- Replay is accepted ONLY for the exact previously recorded caller event and
 -- the same evidence ref. REQUEST server nonce is removed before comparison.
 IF n>=wanted THEN
   SELECT * INTO existing FROM public.lf_ig_native_chat_receipt_v1
    WHERE execution_id=p_execution_id AND seq=wanted;
   IF existing.kind IS DISTINCT FROM p_kind
    OR (existing.raw_text::jsonb - ARRAY[
       'stage','execution_id','candidate_sha256','scope_packet_sha256',
       'frozen_bundle_sha256','nonce']::text[]) IS DISTINCT FROM p_event
   THEN RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_REPLAY_DRIFT'); END IF;
   RETURN jsonb_build_object('status','ALREADY_RECORDED',
       'execution_id',p_execution_id,'kind',p_kind,'seq',wanted,
       'nonce',nonce_value,'candidate_sha256',candidate,
       'scope_packet_sha256',scope_hash,'frozen_bundle_sha256',bundle_hash,
       'raw_sha256',existing.raw_sha256,'chain_sha256',existing.chain_sha256,
       'writer_receipt_ref',existing.writer_receipt_ref);
 END IF;
 IF n<>wanted-1 THEN
   RETURN jsonb_build_object('status','BLOCKED',
       'blocking_code','LF_NATIVE_CHAT_WRITER_SEQUENCE_DRIFT',
       'recorded_event_count',n,'requested_kind',p_kind);
 END IF;
 IF wanted=1 THEN
   nonce_value:=encode(extensions.gen_random_bytes(24),'hex');
   IF coalesce(nonce_value,'') !~ '^[0-9a-f]{48}$' THEN
      RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code','LF_NATIVE_CHAT_WRITER_NONCE_ISSUANCE_DRIFT'); END IF;
 ELSIF wanted=2 THEN
   IF nullif(btrim(coalesce(p_event->>'executor_context_ref','')),'') IS NULL
      OR p_event->>'producer_schema_id' IS DISTINCT FROM source_schema
      OR p_event->>'producer_eval_id' IS DISTINCT FROM source_eval
      OR p_event->>'producer_profile_id' IS DISTINCT FROM e.target_code
   THEN RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','LF_NATIVE_CHAT_WRITER_PRODUCER_CONFIG_DRIFT'); END IF;
 ELSIF wanted=3 THEN
   IF producer IS NULL OR nullif(btrim(coalesce(producer->>'executor_context_ref','')),'') IS NULL
      OR nullif(btrim(coalesce(p_event->>'reviewer_context_ref','')),'') IS NULL
      OR p_event->>'reviewer_context_ref'
          IS DISTINCT FROM producer->>'executor_context_ref'
      OR p_event->>'reviewer_schema_id'
          IS DISTINCT FROM 'LF_STEP70_SAME_LLM_REVIEW_OUTPUT_V1'
      OR p_event->>'reviewer_schema_id'
          IS NOT DISTINCT FROM producer->>'producer_schema_id'
      OR p_event->>'reviewer_eval_id'
          IS DISTINCT FROM 'LF_STEP70_SAME_LLM_SEMANTIC_EVAL_V1'
      OR p_event->>'reviewer_eval_id'
          IS NOT DISTINCT FROM producer->>'producer_eval_id'
      OR nullif(btrim(coalesce(p_event->>'reviewer_profile_id','')),'') IS NULL
      OR p_event->>'reviewer_profile_id'
          IS DISTINCT FROM producer->>'producer_profile_id'
      OR p_event->>'review_mode'
          IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
      OR p_event->>'reviewer_context_cleared' IS DISTINCT FROM 'false'
      OR (p_event->>'eval_status' IS DISTINCT FROM 'PASS'
       AND p_event->>'eval_status' IS DISTINCT FROM 'FAIL')
      OR jsonb_typeof(p_event->'review_payload') IS DISTINCT FROM 'object'
      OR p_event#>>'{review_payload,review_mode}'
          IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
      OR p_event#>>'{review_payload,candidate_sha256}' IS DISTINCT FROM candidate
      OR p_event#>>'{review_payload,scope_packet_sha256}' IS DISTINCT FROM scope_hash
      OR p_event#>>'{review_payload,reviewer_context_ref}'
          IS DISTINCT FROM p_event->>'reviewer_context_ref'
   THEN RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','LF_NATIVE_CHAT_WRITER_JUDGE_CONTEXT_DRIFT'); END IF;
 END IF;

 event_final:=p_event||jsonb_build_object(
   'stage',p_kind,'execution_id',p_execution_id,'nonce',nonce_value,
   'candidate_sha256',candidate,'scope_packet_sha256',scope_hash,
   'frozen_bundle_sha256',bundle_hash);
 raw_text_value:=event_final::text;
 raw_sha:=encode(extensions.digest(convert_to(raw_text_value,'UTF8'),'sha256'),'hex');
 writer_sha:=encode(extensions.digest(
   convert_to(p_writer_receipt_ref||'|'||raw_sha,'UTF8'),'sha256'),'hex');
 chain_sha:=encode(extensions.digest(convert_to(
     'LF_NATIVE_CHAT_EVENT_V1|'||p_execution_id||'|'||wanted::text||'|'||
     p_kind||'|'||raw_sha||'|'||tip||'|'||writer_sha,'UTF8'),'sha256'),'hex');
 INSERT INTO public.lf_ig_native_chat_receipt_v1(
   execution_id,seq,kind,raw_text,raw_sha256,prev_sha256,chain_sha256,
   writer_receipt_ref,writer_receipt_sha256)
 VALUES(p_execution_id,wanted,p_kind,raw_text_value,raw_sha,tip,chain_sha,
        p_writer_receipt_ref,writer_sha);
 RETURN jsonb_build_object('status','RECEIPT_APPENDED',
    'execution_id',p_execution_id,'kind',p_kind,'seq',wanted,
    'nonce',nonce_value,'candidate_sha256',candidate,
    'scope_packet_sha256',scope_hash,'frozen_bundle_sha256',bundle_hash,
    'raw_sha256',raw_sha,'chain_sha256',chain_sha,
    'writer_receipt_ref',p_writer_receipt_ref);
EXCEPTION WHEN invalid_text_representation THEN
  RETURN jsonb_build_object('status','BLOCKED',
    'blocking_code','LF_NATIVE_CHAT_WRITER_RAW_JSON_DRIFT');
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_step70_clean_eval_context_verify_v1(p_execution_id text, p_semantic_judge_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 r record;
 j jsonb;
 v50 public.lf_operation_execution_steps%ROWTYPE;
 v40 public.lf_operation_execution_steps%ROWTYPE;
 v60 public.lf_operation_execution_steps%ROWTYPE;
 n int:=0; tip text:=repeat('0',64); link_hash text;
 candidate text; scope_hash text; nonce_value text;
 expected_bundle text; bundle_hash text; producer_ctx text;
 producer_schema text; producer_eval text; producer_profile text;
 reviewer_ctx text; reviewer_schema text; reviewer_eval text;
 reviewer_profile text; receipt_ref text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.status<>'IN_PROGRESS' OR e.operation_code<>'EJECUCION_PERFIL_LF'
    OR e.target_type IS DISTINCT FROM 'PERFIL'
    OR p_semantic_judge_result->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
    OR p_semantic_judge_result->>'verdict' IS DISTINCT FROM 'PASS_REVIEWED_CURRENT_CONTEXT'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_SCOPE_INVALID'); END IF;
 SELECT * INTO v40 FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='input_validate' AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT * INTO v50 FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='execute_profile' AND status='STEP_PASS_WITH_EVIDENCE';
 SELECT * INTO v60 FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='output_validate' AND status='STEP_PASS_WITH_EVIDENCE';
 IF v40.step_id IS NULL OR v50.step_id IS NULL OR v60.step_id IS NULL
   OR v60.evidence_payload#>>'{deterministic_validation,status}' IS DISTINCT FROM 'PASS'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_UPSTREAM_NOT_CLEAN'); END IF;
 candidate:=v50.evidence_payload->>'raw_output_sha256';
 scope_hash:=replace(v40.evidence_payload->>'scope_authority_packet_sha256','sha256:','');
 IF coalesce(candidate,'') !~ '^[0-9a-f]{64}$' OR coalesce(scope_hash,'') !~ '^[0-9a-f]{64}$'
  OR p_semantic_judge_result->>'candidate_sha256' IS DISTINCT FROM candidate
  OR p_semantic_judge_result->>'scope_packet_sha256' IS DISTINCT FROM scope_hash
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_SOURCE_SHA_DRIFT'); END IF;
 IF public.lf_profile_execution_trust_validation_v2(p_execution_id,'semantic_judge',
   jsonb_build_object('semantic_judge_result',p_semantic_judge_result,'unsupported_claims','[]'::jsonb,
      'semantic_review_receipt_ref',v50.evidence_ref))->>'valid' IS DISTINCT FROM 'true'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS'); END IF;
 expected_bundle:=encode(extensions.digest(convert_to(
    'LF_STEP70_FROZEN_BUNDLE_V1|'||candidate||'|'||scope_hash||'|'||v50.evidence_ref,
    'UTF8'),'sha256'),'hex');
 FOR r IN SELECT * FROM public.lf_ig_native_chat_receipt_v1
    WHERE execution_id=p_execution_id ORDER BY seq LOOP
   n:=n+1;
   IF n>3 OR r.seq<>n OR r.kind<>(CASE n WHEN 1 THEN 'REQUEST' WHEN 2 THEN 'EXECUTOR' WHEN 3 THEN 'JUDGE' END)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_SEQUENCE_DRIFT'); END IF;
   IF encode(extensions.digest(convert_to(r.raw_text,'UTF8'),'sha256'),'hex')<>r.raw_sha256
      OR r.prev_sha256<>tip
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_RAW_SHA_DRIFT'); END IF;
   link_hash:=encode(extensions.digest(convert_to(
     'LF_NATIVE_CHAT_EVENT_V1|'||r.execution_id||'|'||r.seq::text||'|'||
     r.kind||'|'||r.raw_sha256||'|'||r.prev_sha256||'|'||
     r.writer_receipt_sha256,'UTF8'),'sha256'),'hex');
   IF link_hash<>r.chain_sha256 OR r.recorded_at<e.created_at
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_CHAIN_DRIFT'); END IF;
   j:=r.raw_text::jsonb;
   IF jsonb_typeof(j)<>'object' OR j->>'stage' IS DISTINCT FROM r.kind
      OR j->>'execution_id' IS DISTINCT FROM p_execution_id
      OR j->>'candidate_sha256' IS DISTINCT FROM candidate
      OR j->>'scope_packet_sha256' IS DISTINCT FROM scope_hash
      OR j->>'frozen_bundle_sha256' IS DISTINCT FROM expected_bundle
      OR coalesce(j->>'nonce','')=''
      OR (nonce_value IS NOT NULL AND j->>'nonce' IS DISTINCT FROM nonce_value)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_BINDING_DRIFT'); END IF;
   IF n=1 THEN
     nonce_value:=j->>'nonce';bundle_hash:=j->>'frozen_bundle_sha256';
   ELSIF n=2 THEN
     producer_ctx:=nullif(j->>'executor_context_ref','');
     producer_schema:=nullif(j->>'producer_schema_id','');
     producer_eval:=nullif(j->>'producer_eval_id','');
     producer_profile:=nullif(j->>'producer_profile_id','');
     IF producer_ctx IS NULL OR producer_schema IS NULL OR producer_eval IS NULL
        OR producer_profile IS NULL OR r.recorded_at<v50.created_at
     THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_PRODUCER_CONFIG_MISSING'); END IF;
   ELSIF n=3 THEN
     reviewer_ctx:=nullif(j->>'reviewer_context_ref','');
     reviewer_schema:=nullif(j->>'reviewer_schema_id','');
     reviewer_eval:=nullif(j->>'reviewer_eval_id','');
     reviewer_profile:=nullif(j->>'reviewer_profile_id','');
     receipt_ref:=r.writer_receipt_ref;
     IF reviewer_ctx IS NULL OR reviewer_ctx IS DISTINCT FROM producer_ctx OR reviewer_schema IS NULL
        OR reviewer_schema<>'LF_STEP70_SAME_LLM_REVIEW_OUTPUT_V1'
        OR reviewer_schema=producer_schema
        OR reviewer_eval<>'LF_STEP70_SAME_LLM_SEMANTIC_EVAL_V1'
        OR reviewer_eval=producer_eval
        OR reviewer_profile IS NULL OR reviewer_profile IS DISTINCT FROM producer_profile
        OR j->>'review_mode' IS DISTINCT FROM 'CURRENT_CONTEXT_REVIEW'
        OR j->>'eval_status' IS DISTINCT FROM 'PASS'
        OR j->>'reviewer_context_cleared' IS DISTINCT FROM 'false'
        OR j->'review_payload' IS DISTINCT FROM p_semantic_judge_result->'judge_v3_evidence'
        OR r.recorded_at<=v50.created_at
     THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_JUDGE_CONTEXT_DRIFT'); END IF;
   END IF;
   tip:=r.chain_sha256;
 END LOOP;
 IF n=0 THEN
   RETURN jsonb_build_object('status','CLEAN_CONTEXT_EVAL_VERIFIED','execution_id',p_execution_id,
     'review_mode','SAME_CONTEXT_NON_INDEPENDENT','candidate_sha256',candidate,
     'scope_packet_sha256',scope_hash,'bundle_sha256',expected_bundle,'effect_authority',true);
 END IF;
 IF n<>3 THEN RETURN jsonb_build_object('status','BLOCKED',
   'blocking_code','LF_STEP70_CLEAN_CONTEXT_RECEIPT_NOT_VERIFIED'); END IF;
 RETURN jsonb_build_object('status','CLEAN_CONTEXT_EVAL_VERIFIED',
   'execution_id',p_execution_id,'candidate_sha256',candidate,
   'scope_packet_sha256',scope_hash,'bundle_sha256',bundle_hash,
   'context_receipt_ref',receipt_ref,'reviewer_context_ref',reviewer_ctx,
   'producer_context_ref',producer_ctx,'judge_schema_id',reviewer_schema,
   'judge_eval_id',reviewer_eval,'chain_tip_sha256',tip,
   'review_mode','SAME_CONTEXT_NON_INDEPENDENT','effect_authority',true);
EXCEPTION WHEN invalid_text_representation THEN RETURN jsonb_build_object(
 'status','BLOCKED','blocking_code','LF_STEP70_CLEAN_CONTEXT_RAW_JSON_INVALID');
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_record_semantic_v1(p_execution_id text, p_semantic_judge_result jsonb, p_evidence_ref text, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_actor text;
  v_existing text;
  v_family_judge jsonb;
  v_step jsonb;
  v_clean integer;
  v_verified_native jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL
     OR jsonb_typeof(p_semantic_judge_result)<>'object'
     OR nullif(btrim(coalesce(p_evidence_ref,'')),'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_INPUT_INVALID'
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
     OR e.status<>'IN_PROGRESS'
     OR NOT COALESCE(
       (e.manifest->>'executor_mode'='GPT_NATIVE'
        AND e.manifest->>'executor_provider'='OPENAI_CHATGPT_NATIVE')
       OR
       (e.manifest->>'executor_mode'='CLAUDE_NATIVE'
        AND e.manifest->>'executor_provider'='ANTHROPIC_CLAUDE_NATIVE'),
       false
     )
     OR e.manifest ? 'queue_request_id'
     OR nullif(e.manifest->>'runtime_target','') IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_EXECUTION_INVALID'
    );
  END IF;

  IF p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW' THEN
    v_verified_native:=public.lf_profile_step70_clean_eval_context_verify_v1(p_execution_id,p_semantic_judge_result);
    IF v_verified_native->>'status' IS DISTINCT FROM 'CLEAN_CONTEXT_EVAL_VERIFIED' THEN
      RETURN v_verified_native||jsonb_build_object('action','Recover steps 40/50/60 and the bound V3 procedure receipt for this run.');
    END IF;
  END IF;
  IF p_semantic_judge_result->>'status' IS DISTINCT FROM 'PASS'
     OR p_semantic_judge_result->>'validator_status' IS DISTINCT FROM 'PASS'
     OR (
       (p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
        AND v_verified_native->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED') OR (
         p_semantic_judge_result->>'verdict'='PASS_TRAIN_EVIDENCE_AUTOMATICO'
         AND p_semantic_judge_result->>'review_mode'='TRAIN_EVIDENCE_AUTOMATICO'
         AND e.target_code='PERFIL-PRODUCT-DIRECTOR-LF'
         AND e.manifest->>'read_only'='true'
         AND e.manifest->>'no_write'='true'
         AND p_semantic_judge_result IS NOT DISTINCT FROM
              public.lf_ig_step70_functional_train_auto_v1(p_execution_id)
       )
     ) IS NOT TRUE
     OR jsonb_typeof(p_semantic_judge_result#>'{result,unsupported_claims}')<>'array'
     OR jsonb_array_length(p_semantic_judge_result#>'{result,unsupported_claims}')<>0
     OR jsonb_typeof(p_semantic_judge_result#>'{result,blocking_codes}')<>'array'
     OR jsonb_array_length(p_semantic_judge_result#>'{result,blocking_codes}')<>0 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS'
    );
  END IF;


  -- V3 remains the authority for provenance; this specialist
  -- validates each claimed family/source equivalence and transferability.
  v_family_judge:=public.lf_input_family_semantic_transfer_eval_for_run_v1(
    p_execution_id,p_semantic_judge_result#>'{result,family_reuse_evaluation}');
  IF v_family_judge->>'status'='RETURN_TO_WORKER' THEN
    RETURN jsonb_build_object('status','RETURN_TO_WORKER',
      'code','FAMILY_REUSE_SEMANTIC_REVIEW_REQUIRED',
      'continuation_allowed',true,'family_reuse_evaluation',v_family_judge,
      'next_action','REVIEW_TRANSFERABILITY_AND_RESUME_SAME_RUN');
  END IF;
  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='semantic_judge';

  IF v_existing IS NULL OR v_existing IN ('BLOCKED_STEP_NOT_CLEAN', 'RETURN_TO_ROUTER') THEN
    -- Reuse the canonical recorder retry path, retaining attempt_history on the same RUN.
    v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);

    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'semantic_judge',
      p_evidence_ref,
      jsonb_build_object(
        'semantic_judge_result',p_semantic_judge_result,
        'family_reuse_evaluation',v_family_judge,
        'unsupported_claims','[]'::jsonb,
        'semantic_review_receipt_ref',p_evidence_ref,
        'judge_mode',case when p_semantic_judge_result->>'review_mode'='CURRENT_CONTEXT_REVIEW'
          then 'SAME_CONTEXT_NON_INDEPENDENT' else 'TRAIN_EVIDENCE_AUTOMATICO' end,
        'effect_authority',true,'content_findings','[]'::jsonb
      ),
      v_actor
    );

    IF coalesce(v_step->>'status',v_step->>'step_status')
       IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_RECORD_REJECTED',
        'recorder_result',v_step
      );
    END IF;

  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_EXISTING_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT count(*) INTO v_clean
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_clean<>10 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_SEMANTIC_POST_STEP_COUNT',
      'clean_step_count',v_clean,
      'expected_clean_step_count',10
    );
  END IF;

  RETURN jsonb_build_object(
    'status','SEMANTIC_JUDGE_RECORDED',
    'execution_id',p_execution_id,
    'profile_code',e.target_code,
    'clean_step_count',v_clean,
    'last_completed_step','semantic_judge',
    'next_step','report_output',
    'next_action','RECORD_EXISTING_REPORT_OUTPUT'
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_record_report_v1(p_execution_id text, p_evidence_ref text, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_semantic public.lf_operation_execution_steps%rowtype;
  v_input jsonb;
  v_profile_output jsonb;
  v_report_findings jsonb;
  v_existing text;
  v_actor text;
  v_candidate text;
  v_scope text;
  v_semantic_receipt text;
  v_step jsonb;
  v_clean integer;
  v_terminal jsonb;
  v_attached jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL
     OR nullif(btrim(coalesce(p_evidence_ref,'')),'') IS NULL THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_NATIVE_REPORT_INPUT_INVALID');
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
     OR e.status NOT IN ('IN_PROGRESS','COMPLETED')
     OR NOT COALESCE(
       (e.manifest->>'executor_mode'='GPT_NATIVE'
        AND e.manifest->>'executor_provider'='OPENAI_CHATGPT_NATIVE')
       OR
       (e.manifest->>'executor_mode'='CLAUDE_NATIVE'
        AND e.manifest->>'executor_provider'='ANTHROPIC_CLAUDE_NATIVE'),
       false
     )
     OR e.manifest ? 'queue_request_id'
     OR nullif(e.manifest->>'runtime_target','') IS NOT NULL THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_NATIVE_REPORT_EXECUTION_INVALID');
  END IF;

  SELECT * INTO v_semantic
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='semantic_judge'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_semantic.step_id IS NULL THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_NATIVE_REPORT_SEMANTIC_NOT_CLEAN');
  END IF;

  -- Read canonical evidence only. A security BLOCKED is never relabeled READY.
  SELECT evidence_payload INTO v_input
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='input_validate'
    AND status='STEP_PASS_WITH_EVIDENCE';
  IF v_input#>>'{input_governance,status}'='BLOCKED'
     AND coalesce(v_input->>'analysis_scope','') NOT IN ('READ_ONLY_WITH_IG_FINDINGS','GOVERNED_REPAIR') THEN
    RETURN jsonb_build_object('status','BLOCKED',
      'blocking_code','BLOCK_REPORT_IG_FINDINGS_WRITE_SCOPE');
  END IF;
  IF v_input->>'analysis_scope'='READ_ONLY_WITH_IG_FINDINGS'
     AND jsonb_typeof(v_input->'input_governance_findings')='array'
     AND jsonb_array_length(v_input->'input_governance_findings')>0
     AND EXISTS (SELECT 1 FROM jsonb_array_elements(
            coalesce(v_input->'skill_execution_receipts','[]'::jsonb)) r
        WHERE r.value->>'skill_code'='INPUT_GOVERNANCE_CONTEXT_PACK'
          AND jsonb_typeof(r.value->'result')='object') THEN
    IF NOT (
       (e.manifest->>'read_only'='true'
        AND e.manifest->>'no_write'='true'
        AND e.manifest->>'automatic_impact'='false'
        AND e.manifest->>'governed_repair_write'='false'
        AND v_input#>>'{input_governance,status}'='BLOCKED'
        AND v_input->>'ig_security_clearance'='false'
        AND jsonb_typeof(v_input#>'{input_governance,governance_result}')='object')
       OR public.lf_profile_srcr_same_context_candidate_scope_v1(p_execution_id)
    )
    THEN
      RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','BLOCK_REPORT_IG_FINDINGS_SCOPE_OR_SOURCE_INVALID');
    END IF;
    SELECT evidence_payload->'profile_output' INTO v_profile_output
    FROM public.lf_operation_execution_steps
    WHERE execution_id=p_execution_id AND step_id='execute_profile'
      AND status='STEP_PASS_WITH_EVIDENCE';
    IF jsonb_typeof(v_profile_output)<>'object' THEN
      RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','BLOCK_REPORT_PROFILE_DECISION_SOURCE_MISSING');
    END IF;
    v_report_findings:=jsonb_build_object(
      'analysis_scope','READ_ONLY_WITH_IG_FINDINGS',
      'security_state',CASE WHEN v_input#>>'{input_governance,status}'='BLOCKED' THEN 'BLOCKED' ELSE 'FINDINGS_NOT_CLEARED' END,
      'security_clearance',false,
      'input_step_ref','supabase://public.lf_operation_execution_steps/'||p_execution_id||'/input_validate',
      'input_governance',v_input->'input_governance',
      'profile_decision_observed',public.lf_profile_ig_open_work_resolution_for_output_v2(e.target_code,v_profile_output),
      'report_status',CASE WHEN v_input#>>'{input_governance,status}'='BLOCKED' THEN 'FINDINGS_REPORTED_NOT_RESOLVED' ELSE 'CANDIDATE_REVIEWED_NO_EFFECT_APPROVAL' END,
      'mutation_authorized',false,
      'promotion_authorized',false);
  END IF;

  v_candidate:=v_semantic.evidence_payload#>>'{semantic_judge_result,candidate_sha256}';
  v_scope:=v_semantic.evidence_payload#>>'{semantic_judge_result,scope_packet_sha256}';
  v_semantic_receipt:=coalesce(v_semantic.evidence_payload->>'semantic_review_receipt_ref',v_semantic.evidence_payload->>'independent_semantic_receipt_ref');

  IF coalesce(v_candidate,'') !~ '^[0-9a-f]{64}$'
     OR coalesce(v_scope,'') !~ '^[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_NATIVE_REPORT_SEMANTIC_BINDING_INVALID');
  END IF;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='report_output';

  IF v_existing IS NULL THEN
    IF e.status<>'IN_PROGRESS' THEN
      RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PROFILE_NATIVE_REPORT_EXECUTION_ALREADY_CLOSED_WITHOUT_REPORT');
    END IF;
    v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'report_output',
      p_evidence_ref,
      jsonb_build_object(
        'family_source_receipts',public.lf_input_family_catalog_receipts_for_run_v1(p_execution_id),
        'family_source_receipt_schema','LF_FAMILY_SOURCE_RECEIPTS_BY_REFERENCE_V1',
        'result',v_semantic.evidence_payload#>>'{semantic_judge_result,verdict}',
        'execution_id',p_execution_id,
        'profile_code',e.target_code,
        'no_write_performed',true,
        'candidate_sha256',v_candidate,
        'scope_packet_sha256',v_scope,
        'semantic_review_receipt_ref',v_semantic_receipt,
        'judge_mode',v_semantic.evidence_payload->>'judge_mode',
        'effect_authority',v_semantic.evidence_payload->'effect_authority',
        'content_findings',coalesce(v_semantic.evidence_payload->'content_findings','[]'::jsonb),
        'next_gate','RETURN_TO_ROUTER'
      ) || CASE WHEN v_report_findings IS NOT NULL
           THEN jsonb_build_object('ig_findings',v_report_findings,
                                   'ig_findings_reported',true)
           ELSE '{}'::jsonb END,
      v_actor
    );
    IF coalesce(v_step->>'status',v_step->>'step_status') IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_NATIVE_REPORT_RECORD_REJECTED',
        'recorder_result',v_step
      );
    END IF;
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_REPORT_EXISTING_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT count(*) INTO v_clean
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND status='STEP_PASS_WITH_EVIDENCE';

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF v_clean<>11 OR e.status<>'COMPLETED' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_REPORT_COMPLETION_NOT_CLEAN',
      'clean_step_count',v_clean,
      'execution_status',e.status
    );
  END IF;

  v_terminal:=public.lf_profile_execution_terminal_authority_receipt_v1(p_execution_id);
  IF v_terminal->>'status' IS DISTINCT FROM 'READY' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_REPORT_TERMINAL_RECEIPT_NOT_READY',
      'terminal_result',v_terminal
    );
  END IF;

  -- Attach the terminal route after the canonical 11/11 clean step and
  -- terminal receipt are proven. Reuse the existing idempotent CAS writer.
  v_attached:=public.lf_profile_execution_attach_terminal_authority_receipt_v1(
    p_execution_id,p_execution_id
  );
  IF v_attached->>'result' NOT IN (
    'TERMINAL_AUTHORITY_RECEIPT_ATTACHED',
    'TERMINAL_AUTHORITY_RECEIPT_ALREADY_ATTACHED'
  )
  OR v_attached->>'terminal_authority_receipt_sha256' IS DISTINCT FROM
     v_terminal->>'terminal_authority_receipt_sha256'
  OR jsonb_typeof(v_attached->'post_profile_route')<>'object'
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','PD_EXECUTOR_TERMINAL_ROUTER_RETURN_NOT_ATTACHED',
      'attach_result',v_attached
    );
  END IF;
  RETURN jsonb_build_object(
    'status','PROFILE_EXECUTION_COMPLETED',
    'execution_id',p_execution_id,
    'profile_code',e.target_code,
    'clean_step_count',v_clean,
    'last_completed_step','report_output',
    'execution_status',e.status,
    'terminal_authority_receipt_sha256',v_terminal->>'terminal_authority_receipt_sha256',
    'post_profile_route',v_attached->'post_profile_route',
    'next_action',v_attached->>'next_action',
    'next_gate',CASE WHEN v_attached->>'next_action'='REENTER_ROUTER_STAGE1'
                  THEN 'ACT-0001_STAGE1' ELSE 'RETURN_TO_ROUTER' END
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_execution_terminal_authority_receipt_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  j record;
  v_steps jsonb;
  v_step_count int;
  v_router jsonb;
  v_router_kind text;
  v_scope jsonb;
  v_source jsonb;
  v_context jsonb;
  v_execute jsonb;
  v_output jsonb;
  v_semantic jsonb;
  v_report jsonb;
  v_literal text;
  v_body jsonb;
  v_sha text;
  v_queue_request_id text;
  v_executor_mode text;
  v_executor_provider text;
  v_transport_kind text;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_INPUT_INVALID'
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_EXECUTION_INVALID'
    );
  END IF;

  IF e.status<>'COMPLETED' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_EXECUTION_NOT_COMPLETED',
      'canonical_status',e.status
    );
  END IF;

  SELECT required_steps,required_steps_pass,fail_count,blocked_count,judge_result
    INTO j
  FROM public.v_lf_operation_execution_judge
  WHERE execution_id=p_execution_id;

  IF j IS NULL
     OR j.judge_result IS DISTINCT FROM 'PASS'
     OR j.required_steps IS DISTINCT FROM 11
     OR j.required_steps_pass IS DISTINCT FROM j.required_steps
     OR coalesce(j.fail_count,0)<>0
     OR coalesce(j.blocked_count,0)<>0
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_JUDGE_NOT_CLEAN',
      'judge_result',coalesce(j.judge_result,'MISSING'),
      'required_steps',j.required_steps,
      'required_steps_pass',j.required_steps_pass,
      'fail_count',j.fail_count,
      'blocked_count',j.blocked_count
    );
  END IF;

  SELECT count(*),
         jsonb_object_agg(
           s.step_id,
           jsonb_build_object(
             'status',s.status,
             'evidence_ref',s.evidence_ref,
             'evidence_payload',s.evidence_payload
           )
           ORDER BY os.step_order
         )
    INTO v_step_count,v_steps
  FROM public.lf_operation_execution_steps s
  JOIN public.lf_operation_steps os
    ON os.operation_code='EJECUCION_PERFIL_LF'
   AND os.step_id=s.step_id
   AND os.active
  WHERE s.execution_id=p_execution_id
    AND s.status='STEP_PASS_WITH_EVIDENCE';

  IF v_step_count<>11 OR jsonb_typeof(v_steps)<>'object' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_STEP_SET_INCOMPLETE',
      'clean_steps',v_step_count
    );
  END IF;

  v_router:=coalesce(
    v_steps#>'{router,evidence_payload,router_authorization_receipt}',
    v_steps#>'{router,evidence_payload,router_result}'
  );

  IF v_steps#>'{router,evidence_payload,router_authorization_receipt}' IS NOT NULL THEN
    v_router_kind:='CARRIED_AUTHORIZATION_RECEIPT';
  ELSE
    v_router_kind:='LEGACY_ROUTER_RESULT';
  END IF;

  v_scope:=v_steps#>'{input_validate,evidence_payload,scope_authority_packet}';
  v_source:=v_steps#>'{profile_source_read,evidence_payload}';
  v_context:=v_steps#>'{context_admission,evidence_payload}';
  v_execute:=v_steps#>'{execute_profile,evidence_payload}';
  v_output:=v_steps#>'{output_validate,evidence_payload}';
  v_semantic:=v_steps#>'{semantic_judge,evidence_payload}';
  v_report:=v_steps#>'{report_output,evidence_payload}';
  v_literal:=v_scope#>>'{authorized_requirements,0,statement}';

  IF jsonb_typeof(v_router)<>'object'
     OR (
       v_router_kind='CARRIED_AUTHORIZATION_RECEIPT'
       AND (
         v_router->>'schema_version' IS DISTINCT FROM 'LF_ROUTER_PROFILE_AUTHORIZATION_RECEIPT_V1'
         OR v_router->>'router' IS DISTINCT FROM 'ACT-0001'
         OR v_router->>'profile_code' IS DISTINCT FROM e.target_code
         OR v_router->>'action_code' IS DISTINCT FROM 'PROFILE_EXECUTION'
         OR v_router->>'operation_code' IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
         OR v_router->'profile_execution_allowed' IS DISTINCT FROM 'true'::jsonb
         OR v_router->'router_reentry_before_execution' IS DISTINCT FROM 'false'::jsonb
       )
     )
     OR v_router_kind='LEGACY_ROUTER_RESULT'
     OR jsonb_typeof(v_scope)<>'object'
     OR v_scope->>'packet_version' IS DISTINCT FROM 'LF_SCOPE_AUTHORITY_PACKET_V1'
     OR coalesce(v_scope->>'sha256','') !~ '^sha256:[0-9a-f]{64}$'
     OR jsonb_typeof(v_source)<>'object'
     OR coalesce(v_source->>'profile_source_digest','') !~ '^sha256:[0-9a-f]{64}$'
     OR jsonb_typeof(v_context)<>'object'
     OR coalesce(v_context->>'context_receipt_digest','') !~ '^sha256:[0-9a-f]{64}$'
     OR jsonb_typeof(v_execute)<>'object'
     OR jsonb_typeof(v_execute->'profile_output')<>'object'
     OR jsonb_typeof(v_output)<>'object'
     OR jsonb_typeof(v_semantic)<>'object'
     OR v_semantic#>>'{semantic_judge_result,status}' IS DISTINCT FROM 'PASS'
     OR jsonb_typeof(v_report)<>'object'
     OR coalesce(v_semantic#>>'{semantic_judge_result,verdict}','') NOT IN ('PASS_REVIEWED_CURRENT_CONTEXT','PASS_TRAIN_EVIDENCE_AUTOMATICO')
     OR v_report->>'result' IS DISTINCT FROM v_semantic#>>'{semantic_judge_result,verdict}'
     OR nullif(v_literal,'') IS NULL
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_AUTHORITY_CHAIN_INCOMPLETE',
      'router_authority_kind',v_router_kind
    );
  END IF;

  v_queue_request_id:=nullif(btrim(coalesce(e.manifest->>'queue_request_id','')),'');
  v_executor_mode:=upper(nullif(btrim(coalesce(e.manifest->>'executor_mode','')),''));
  v_executor_provider:=nullif(btrim(coalesce(e.manifest->>'executor_provider','')),'');

  IF v_executor_mode IS NULL AND v_queue_request_id IS NOT NULL THEN
    v_executor_mode:='REMOTE_API';
  END IF;

  IF v_executor_mode IS NULL
     OR v_executor_mode NOT IN ('GPT_NATIVE','CLAUDE_NATIVE','REMOTE_API') THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_EXECUTOR_MODE_INVALID',
      'executor_mode',v_executor_mode
    );
  END IF;

  IF v_executor_mode='REMOTE_API' THEN
    IF v_queue_request_id IS NULL THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'code','PROFILE_TERMINAL_RECEIPT_TRANSPORT_BINDING_INVALID',
        'executor_mode',v_executor_mode,
        'reason','QUEUE_REQUEST_ID_REQUIRED_FOR_REMOTE_API'
      );
    END IF;
    v_transport_kind:='REMOTE_API_QUEUE';

  ELSIF v_executor_mode='GPT_NATIVE' THEN
    IF v_queue_request_id IS NOT NULL
       OR v_executor_provider IS DISTINCT FROM 'OPENAI_CHATGPT_NATIVE'
       OR nullif(btrim(coalesce(e.manifest->>'runtime_target','')),'') IS NOT NULL
    THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'code','PROFILE_TERMINAL_RECEIPT_TRANSPORT_BINDING_INVALID',
        'executor_mode',v_executor_mode,
        'reason','GPT_NATIVE_REQUIRES_NATIVE_PROVIDER_AND_NO_REMOTE_QUEUE'
      );
    END IF;
    v_transport_kind:='NATIVE_CURRENT_CONTEXT';

  ELSIF v_executor_mode='CLAUDE_NATIVE' THEN
    IF v_queue_request_id IS NOT NULL
       OR v_executor_provider IS DISTINCT FROM 'ANTHROPIC_CLAUDE_NATIVE'
       OR nullif(btrim(coalesce(e.manifest->>'runtime_target','')),'') IS NOT NULL
    THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'code','PROFILE_TERMINAL_RECEIPT_TRANSPORT_BINDING_INVALID',
        'executor_mode',v_executor_mode,
        'reason','CLAUDE_NATIVE_REQUIRES_NATIVE_PROVIDER_AND_NO_REMOTE_QUEUE'
      );
    END IF;
    v_transport_kind:='NATIVE_CURRENT_CONTEXT';
  END IF;

  IF e.manifest->>'input_sha256' IS NULL
     OR v_scope->>'execution_id' IS DISTINCT FROM p_execution_id
     OR v_report->>'execution_id' IS DISTINCT FROM p_execution_id
     OR v_report->>'profile_code' IS DISTINCT FROM e.target_code
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'code','PROFILE_TERMINAL_RECEIPT_IDENTITY_MISMATCH'
    );
  END IF;

  v_body:=jsonb_build_object(
    'schema_version','LF_PROFILE_RUNTIME_TERMINAL_AUTHORITY_RECEIPT_V1',
    'queue_request_id',v_queue_request_id,
    'canonical_execution_id',e.execution_id,
    'operation_code',e.operation_code,
    'profile_code',e.target_code,
    'executor_mode',v_executor_mode,
    'execution_transport',v_transport_kind,
    'executor_provider',v_executor_provider,
    'input_literal',v_literal,
    'input_literal_sha256',e.manifest->>'input_sha256',
    'router_authority_kind',v_router_kind,
    'router_authority_receipt',v_router,
    'scope_authority_packet',v_scope,
    'scope_authority_packet_sha256',
      v_steps#>>'{input_validate,evidence_payload,scope_authority_packet_sha256}',
    'profile_source_receipt',v_source,
    'context_receipt',jsonb_build_object(
      'ref',v_context->>'context_receipt_ref',
      'digest',v_context->>'context_receipt_digest',
      'server_validated',v_context->'server_validated'
    ),
    'raw_output_receipt',jsonb_build_object(
      'profile_output_sha256','sha256:'||encode(
        extensions.digest(
          convert_to((v_execute->'profile_output')::text,'UTF8'),
          'sha256'
        ),
        'hex'
      ),
      'execute_evidence_ref',v_steps#>>'{execute_profile,evidence_ref}'
    ),
    'validator_receipt',jsonb_build_object(
      'output_contract_result',v_output->>'output_contract_result',
      'deterministic_validation',v_output->'deterministic_validation',
      'evidence_ref',v_steps#>>'{output_validate,evidence_ref}'
    ),
    'semantic_judge_receipt',v_semantic,
    'report_output_receipt',v_report,
    'canonical_judge_readback',jsonb_build_object(
      'required_steps',j.required_steps,
      'required_steps_pass',j.required_steps_pass,
      'fail_count',j.fail_count,
      'blocked_count',j.blocked_count,
      'judge_result',j.judge_result
    ),
    'source_refs',jsonb_build_array(
      v_steps#>>'{router,evidence_ref}',
      v_steps#>>'{input_validate,evidence_ref}',
      v_steps#>>'{profile_source_read,evidence_ref}',
      v_steps#>>'{context_admission,evidence_ref}',
      v_steps#>>'{execute_profile,evidence_ref}',
      v_steps#>>'{output_validate,evidence_ref}',
      v_steps#>>'{semantic_judge,evidence_ref}',
      v_steps#>>'{report_output,evidence_ref}'
    ),
    'authority_rule','ROUTER_AND_OPERATION_EVIDENCE_ONLY_NO_SPECIALIST_EFFECT_AUTHORITY'
  );

  v_sha:='sha256:'||encode(
    extensions.digest(convert_to(v_body::text,'UTF8'),'sha256'),
    'hex'
  );

  RETURN jsonb_build_object(
    'status','READY',
    'terminal_authority_receipt',
      v_body||jsonb_build_object('sha256',v_sha),
    'terminal_authority_receipt_sha256',v_sha
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_semantic_independence_readback_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE;
 s70 public.lf_operation_execution_steps%ROWTYPE;
 s80 public.lf_operation_execution_steps%ROWTYPE;
 v_sha70 text;v_sha80 text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO s70 FROM public.lf_operation_execution_steps
 WHERE execution_id=p_execution_id AND step_id='semantic_judge';
 SELECT * INTO s80 FROM public.lf_operation_execution_steps
 WHERE execution_id=p_execution_id AND step_id='report_output';
 IF e.execution_id IS NULL OR e.operation_code<>'EJECUCION_PERFIL_LF'
 OR s70.step_id IS NULL OR s80.step_id IS NULL THEN
  RETURN jsonb_build_object('status','BLOCKED','code','JUDGE_SOURCE_UNREADABLE');END IF;
 v_sha70:=encode(extensions.digest(convert_to(s70.evidence_payload::text,'UTF8'),'sha256'),'hex');
 v_sha80:=encode(extensions.digest(convert_to(s80.evidence_payload::text,'UTF8'),'sha256'),'hex');
 RETURN jsonb_build_object('status','SOURCE_ONLY','execution_id',p_execution_id,
   'judge_review_mode',s70.evidence_payload#>>'{semantic_judge_result,review_mode}',
   'step70_sha256',v_sha70,'step80_sha256',v_sha80,'original_run_status',e.status,
   'canonical_step70_80_unchanged',true,'effect_authority',
   s70.status='STEP_PASS_WITH_EVIDENCE' AND s80.status='STEP_PASS_WITH_EVIDENCE'
   AND coalesce(s70.evidence_payload->>'effect_authority','false')='true'
   AND coalesce(s80.evidence_payload->>'effect_authority','false')='true');
END $function$;

CREATE OR REPLACE FUNCTION public.lf_profile_native_bridge_record_output_v1(p_execution_id text, p_profile_output jsonb, p_validation jsonb, p_raw_evidence_ref text, p_validator_evidence_ref text, p_actor_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  e public.lf_operation_execution%rowtype;
  v_actor text;
  v_context public.lf_operation_execution_steps%rowtype;
  v_baseline public.lf_operation_execution_steps%rowtype;
  v_source public.lf_operation_execution_steps%rowtype;
  v_existing text;
  v_candidate_digest text;
  v_raw_sha text;
  v_step jsonb;
  v_clean integer;
  v_source_refs jsonb;
  v_family_gate jsonb;
  v_step50_effect jsonb;
BEGIN
  IF nullif(btrim(coalesce(p_execution_id,'')),'') IS NULL
     OR jsonb_typeof(p_profile_output)<>'object'
     OR jsonb_typeof(p_validation)<>'object'
     OR coalesce((p_validation->>'valid')::boolean,false) IS NOT TRUE
     OR (
       jsonb_typeof(p_validation->'blocking_codes')='array'
       AND jsonb_array_length(p_validation->'blocking_codes')<>0
     )
     OR nullif(btrim(coalesce(p_raw_evidence_ref,'')),'') IS NULL
     OR nullif(btrim(coalesce(p_validator_evidence_ref,'')),'') IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_OUTPUT_INPUT_INVALID'
    );
  END IF;

  SELECT * INTO e
  FROM public.lf_operation_execution
  WHERE execution_id=p_execution_id;

  IF NOT FOUND
     OR e.operation_code<>'EJECUCION_PERFIL_LF'
     OR e.target_type<>'PERFIL'
     OR e.status<>'IN_PROGRESS'
     OR NOT COALESCE(
       (e.manifest->>'executor_mode'='GPT_NATIVE'
        AND e.manifest->>'executor_provider'='OPENAI_CHATGPT_NATIVE')
       OR (e.manifest->>'executor_mode'='CLAUDE_NATIVE'
        AND e.manifest->>'executor_provider'='ANTHROPIC_CLAUDE_NATIVE'),
       false)
     OR e.manifest ? 'queue_request_id'
     OR nullif(e.manifest->>'runtime_target','') IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_OUTPUT_EXECUTION_INVALID'
    );
  END IF;

  v_family_gate:=public.lf_input_family_claims_gate_for_run_v1(p_execution_id,p_profile_output);
  IF v_family_gate->>'status'='RETURN_TO_WORKER' THEN
    RETURN jsonb_build_object('status','RETURN_TO_WORKER',
      'code','FAMILY_REUSE_V1_V5_CONTENT_FINDINGS',
      'continuation_allowed',true,'automatic_rule_creation',false,
      'next_action','REPAIR_NATIVE_PROFILE_OUTPUT_SAME_RUN',
      'family_reuse_gate',v_family_gate);
  END IF;
  IF jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id))>0 THEN
    IF jsonb_typeof(public.lf_profile_ig_open_work_resolution_for_output_v2(e.target_code,p_profile_output))<>'array'
       OR jsonb_array_length(public.lf_profile_ig_open_work_resolution_for_output_v2(e.target_code,p_profile_output))
          <> jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id))
    THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_IG_OPEN_WORK_RESOLUTION_REQUIRED',
        'expected_open_work',public.lf_profile_ig_open_work_v1(p_execution_id),
        'required_output_field',public.lf_profile_ig_open_work_output_field_v2(e.target_code,p_profile_output)
      );
    END IF;

    IF (
      SELECT count(DISTINCT r->>'family_code')
      FROM jsonb_array_elements(public.lf_profile_ig_open_work_resolution_for_output_v2(e.target_code,p_profile_output)) r
    ) <> jsonb_array_length(public.lf_profile_ig_open_work_v1(p_execution_id))
    OR EXISTS(
      SELECT 1
      FROM jsonb_array_elements(public.lf_profile_ig_open_work_v1(p_execution_id)) w
      WHERE NOT EXISTS(
        SELECT 1
        FROM jsonb_array_elements(public.lf_profile_ig_open_work_resolution_for_output_v2(e.target_code,p_profile_output)) r
        WHERE r->>'family_code'=w->>'family_code'
      )
    )
    OR EXISTS(
      SELECT 1
      FROM jsonb_array_elements(public.lf_profile_ig_open_work_resolution_for_output_v2(e.target_code,p_profile_output)) r
      WHERE NOT EXISTS(
        SELECT 1
        FROM jsonb_array_elements(public.lf_profile_ig_open_work_v1(p_execution_id)) w
        WHERE w->>'family_code'=r->>'family_code'
      )
      OR r->>'status' NOT IN (
        'RESUELTA','NO_CORRESPONDE','DEPENDENCIA','DECISIÓN_REQUERIDA'
      )
      OR nullif(btrim(coalesce(r->>'reason','')),'') IS NULL
      OR (
        r->>'status'='RESUELTA'
        AND (
          jsonb_typeof(r->'evidence_refs')<>'array'
          OR jsonb_array_length(r->'evidence_refs')=0
        )
      )
      OR (
        r->>'status' IN ('DEPENDENCIA','DECISIÓN_REQUERIDA')
        AND nullif(btrim(coalesce(r->>'next_action','')),'') IS NULL
      )
    )
    THEN
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_PROFILE_IG_OPEN_WORK_RESOLUTION_INVALID',
        'expected_open_work',public.lf_profile_ig_open_work_v1(p_execution_id)
      );
    END IF;
  END IF;

  SELECT * INTO v_context
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='context_admission'
    AND status='STEP_PASS_WITH_EVIDENCE';

  SELECT * INTO v_baseline
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='research_baseline_freeze'
    AND status='STEP_PASS_WITH_EVIDENCE';

  SELECT * INTO v_source
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='profile_source_read'
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_context.step_id IS NULL
     OR v_baseline.step_id IS NULL
     OR v_source.step_id IS NULL THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_OUTPUT_PREDECESSOR_NOT_CLEAN'
    );
  END IF;

  v_step50_effect:=public.lf_profile_step50_rule_effect_guard_v1(p_execution_id,p_profile_output);
  IF v_step50_effect->>'status'='BLOCKED' THEN
    RETURN jsonb_build_object('status','BLOCKED',
      'blocking_code',v_step50_effect->>'code',
      'step','execute_profile','step50_recorded',false);
  END IF;
  v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
  v_candidate_digest:='sha256:'||encode(
    extensions.digest(convert_to(p_profile_output::text,'UTF8'),'sha256'),
    'hex'
  );
  v_raw_sha=substr(v_candidate_digest,8);
  v_source_refs:=jsonb_build_array(
    v_source.evidence_payload->>'profile_source_ref',
    v_context.evidence_payload->>'context_receipt_ref'
  );

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='execute_profile';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'execute_profile',
      p_raw_evidence_ref,
      jsonb_build_object(
        'context_receipt_digest',v_context.evidence_payload->>'context_receipt_digest',
        'context_receipt_ref',v_context.evidence_payload->>'context_receipt_ref',
        'context_transport',jsonb_build_object(
          'profile_source_mode','JIT_BY_REF',
          'jit_resolver_ref','supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY',
          'jit_only',true,
          'policy_payloads',false,
          'full_ekb_entries',false,
          'full_readmes',false,
          'full_prefetch_count',0,
          'hydrated_refs','[]'::jsonb
        ),
        'profile_output',p_profile_output,
        'step50_effect_verification',v_step50_effect,
        'family_reuse_gate',v_family_gate,
        'candidate_digest',v_candidate_digest,
        'raw_output_sha256',v_raw_sha,
        'research_baseline_digest',
          v_baseline.evidence_payload#>>'{research_baseline_binding,baseline_digest}',
        'research_baseline_ref',v_baseline.evidence_payload->>'baseline_receipt_ref',
        'source_refs',v_source_refs
      ),
      v_actor
    );
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_EXECUTE_PROFILE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id AND step_id='output_validate';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'output_validate',
      p_validator_evidence_ref,
      jsonb_build_object(
        'output_contract_result','PASS',
        'deterministic_validation',
          p_validation||jsonb_build_object(
            'status','PASS',
            'candidate_digest',v_candidate_digest
          ),
        'raw_output_sha256',v_raw_sha
      ),
      v_actor
    );
  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_OUTPUT_VALIDATE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;

  SELECT count(*) INTO v_clean
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND status='STEP_PASS_WITH_EVIDENCE';

  IF v_clean<>9 THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_POST_MODEL_STEP_COUNT',
      'clean_step_count',v_clean,
      'expected_clean_step_count',9
    );
  END IF;

  RETURN jsonb_build_object(
    'status','NATIVE_PRODUCER_VALIDATED',
    'execution_id',p_execution_id,
    'profile_code',e.target_code,
    'candidate_digest',v_candidate_digest,
    'raw_output_sha256',v_raw_sha,
    'clean_step_count',v_clean,
    'next_step','semantic_judge',
    'next_action','RUN_SEMANTIC_JUDGE',
    'semantic_judge_required',true,'review_mode','CURRENT_CONTEXT_REVIEW',
    'producer_may_self_authorize',false,
    'terminal_authority_ready',false,
    'router_reentry_required',false
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_step70_separate_call_preflight_v1(p_execution_id text, p_call_receipt jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
 RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_CURRENT_CONTEXT_REQUIRED',
   'action','Use semantic_judge on the same execution with CURRENT_CONTEXT_REVIEW and the bound V3 evidence.',
   'execution_id',p_execution_id,'effect_authority',false);
END $function$;

GRANT lf_governance_owner_v3 TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
CREATE OR REPLACE FUNCTION private.fn_lf_typed_evidence_payload_valid_v3(p_schema text, p_payload jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private', 'extensions'
AS $function$
declare
  r private.lf_typed_evidence_schema_registry_v3%rowtype;
begin
  select * into r from private.lf_typed_evidence_schema_registry_v3 where schema_version=p_schema and active;
  if not found or jsonb_typeof(p_payload)<>'object' or not (p_payload ?& r.required_keys) then return false; end if;
  case p_schema
    when 'architecture-baseline/v1' then return jsonb_typeof(p_payload->'blocked')='number' and jsonb_typeof(p_payload->'not_validated')='number' and jsonb_typeof(p_payload->'pass_with_evidence')='number' and private.fn_lf_try_timestamptz(p_payload->>'frozen_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-gate-test/v1' then return jsonb_typeof(p_payload->'all_confirmed')='boolean' and jsonb_typeof(p_payload->'probe_persistence')='boolean' and jsonb_typeof(p_payload->'positive_control_count')='number' and jsonb_typeof(p_payload->'negative_rejection_count')='number';
    when 'architecture-program/v2' then return jsonb_typeof(p_payload->'gate_tests')='object' and jsonb_typeof(p_payload->'capabilities')='object' and jsonb_typeof(p_payload->'stored_status')='object' and jsonb_typeof(p_payload->'effective_status')='object' and private.fn_lf_try_timestamptz(p_payload->>'completed_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-reconciliation/v2' then return jsonb_typeof(p_payload->'artifact_count')='number' and jsonb_typeof(p_payload->'closure_ready')='boolean' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'skill_code','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'context-budget/v1' then return jsonb_typeof(p_payload->'estimated_tokens')='number' and p_payload->>'context_status' in ('GREEN','YELLOW','RED') and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'dependency-auto-reopen/v2' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'root_artifact_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'reopened_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'event-type-contract-governance/v1' then return p_payload->>'decision'='APPROVED' and jsonb_typeof(p_payload->'request_id')='number' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'proposed_contract_sha256','') ~ '^[0-9a-f]{64}$' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'gate-test-run/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'probe_preimage')='object' and p_payload->'probe_preimage'<>'{}'::jsonb and jsonb_typeof(p_payload->'expected_outcome')='object' and jsonb_typeof(p_payload->'observed_outcome')='object' and jsonb_typeof(p_payload->'persisted_effects')='object' and jsonb_typeof(p_payload->'passed')='boolean' and coalesce(p_payload->>'probe_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'persisted_effects_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'evidence_payload_sha256','') ~ '^[0-9a-f]{64}$' and p_payload->>'writer_authentication'='GITHUB_OIDC_HMAC_NONCE_V7'
      and coalesce(p_payload->>'writer_signature_sha256','') ~ '^[0-9a-f]{64}$'
      and coalesce(p_payload->>'writer_nonce_sha256','') ~ '^[0-9a-f]{64}$'
      and private.fn_lf_try_timestamptz(p_payload->>'writer_proof_expires_at') is not null;
    when 'github-reconciliation/v2' then return jsonb_typeof(p_payload->'results')='array' and jsonb_typeof(p_payload->'result_count')='number' and p_payload->>'connector_mode'='CONNECTOR_LIVE_READBACK' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'repository','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'legacy-reaudit/v2' then return jsonb_typeof(p_payload->'legacy_event_id')='number' and nullif(p_payload->>'classification','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'test-evidence/v2' then return jsonb_typeof(p_payload->'row_id')='number' and jsonb_typeof(p_payload->'test_no')='number' and jsonb_typeof(p_payload->'actual')='object' and jsonb_typeof(p_payload->'expected')='object' and jsonb_typeof(p_payload->'comparison_passed')='boolean' and coalesce(p_payload->>'artifact_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and private.fn_lf_try_timestamptz(p_payload->>'executed_at') is not null;
    when 'validation-exemption-governance/v1' then return p_payload->>'decision'='APPROVED' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'exemption_sha256','') ~ '^[0-9a-f]{64}$' and nullif(p_payload->>'execution_id','') is not null;
    when 'event-contract-baseline/v3' then return jsonb_typeof(p_payload->'contract_count')='number' and coalesce(p_payload->>'registry_sha256','') ~ '^[0-9a-f]{64}$' and jsonb_typeof(p_payload->'contract_versions')='object' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'artifact-repository-sync/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and nullif(p_payload->>'relative_path','') is not null and coalesce(p_payload->>'previous_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'repository_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and coalesce(p_payload->>'merge_commit_sha','') ~ '^[0-9a-f]{40}$' and jsonb_typeof(p_payload->'workflow_run_id')='number' and jsonb_typeof(p_payload->'repository_sync_run_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'synced_at') is not null and nullif(p_payload->>'execution_id','') is not null;

    when 'semantic-resolution/v1' then
      return p_payload->>'evidence_schema_version'='semantic-resolution/v1'
        and (p_payload - array['evidence_schema_version','final_normalized','trace']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'final_normalized')='object'
        and ((p_payload->'final_normalized') - array['subject_ref','property_path','operation','final_value_or_ref','resolution_type','authority_refs','evidence_refs','verification_status','human_required','canonical_effect']) = '{}'::jsonb
        and ((p_payload->'trace') - array['research','alternatives','contradictions']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'trace')='object'
        and not (p_payload ? 'readiness')
        and not ((p_payload->'final_normalized') ? 'readiness')
        and not ((p_payload->'trace') ? 'readiness')
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,subject_ref}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,property_path}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,operation}','')),'') is not null
        and ((p_payload->'final_normalized') ? 'final_value_or_ref')
        and p_payload#>'{final_normalized,final_value_or_ref}' is not null
        and p_payload#>'{final_normalized,final_value_or_ref}' <> 'null'::jsonb
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,resolution_type}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,authority_refs}')='array'
        and jsonb_typeof(p_payload#>'{final_normalized,evidence_refs}')='array'
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,verification_status}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,human_required}')='boolean'
        and ((p_payload->'final_normalized') ? 'canonical_effect')
        and jsonb_typeof(p_payload#>'{trace,research}')='array'
        and jsonb_typeof(p_payload#>'{trace,alternatives}')='array'
        and jsonb_typeof(p_payload#>'{trace,contradictions}')='array'
        and lower((p_payload->'final_normalized')::text) !~ '(buscar|revisar|investigar|recomendar|considerar)';


    when 'ig-shadow-receipt/v1' then
      return p_payload->>'evidence_schema_version'='ig-shadow-receipt/v1'
        and (p_payload - array['evidence_schema_version','current_release_ref','candidate_release_ref','current_release_sha256','candidate_release_sha256','source_snapshot_sha256','comparison','duration_ms','recorded_at'])='{}'::jsonb
        and nullif(btrim(coalesce(p_payload->>'current_release_ref','')),'') is not null
        and nullif(btrim(coalesce(p_payload->>'candidate_release_ref','')),'') is not null
        and coalesce(p_payload->>'current_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'candidate_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'source_snapshot_sha256','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload->'comparison')='object'
        and ((p_payload->'comparison') - array['result','method_version','current_output_sha256','candidate_output_sha256','difference_count'])='{}'::jsonb
        and p_payload#>>'{comparison,result}' in ('MATCH','MISMATCH','INCONCLUSIVE')
        and nullif(btrim(coalesce(p_payload#>>'{comparison,method_version}','')),'') is not null
        and coalesce(p_payload#>>'{comparison,current_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload#>>'{comparison,candidate_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload#>'{comparison,difference_count}')='number'
        and (p_payload#>>'{comparison,difference_count}')::numeric >= 0
        and (p_payload#>>'{comparison,difference_count}')::numeric = trunc((p_payload#>>'{comparison,difference_count}')::numeric)
        and (p_payload#>>'{comparison,result}' <> 'MATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')=(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric=0))
        and (p_payload#>>'{comparison,result}' <> 'MISMATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')<>(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric>0))
        and jsonb_typeof(p_payload->'duration_ms')='number'
        and (p_payload->>'duration_ms')::numeric >= 0
        and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null;

    when 'LF_NUCLEO_RULE_REQUEST_V1' then
      return p_payload->>'schema_version'='LF_NUCLEO_RULE_REQUEST_V1'
        and (p_payload - array['schema_version','op','regla','expected_version','expected_hash','payload'])='{}'::jsonb
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
        and jsonb_typeof(p_payload->'regla')='string'
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'expected_version')='number'
        and p_payload->>'expected_version' ~ '^(0|[1-9][0-9]{0,8})$'
        and ((p_payload->>'expected_version'='0' and p_payload->'expected_hash'='null'::jsonb)
             or (p_payload->>'expected_version'<>'0' and p_payload->>'expected_hash' ~ '^[0-9a-f]{64}$'))
        and jsonb_typeof(p_payload->'payload')='object'
        and case p_payload->>'op'
          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'promover' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['decision'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'juzgar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])='{}'::jsonb
            and ((p_payload->'payload') ?& array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])
            and p_payload#>>'{payload,regla}'=p_payload->>'regla'
            and p_payload#>>'{payload,hash_evaluado}' ~ '^[0-9a-f]{64}$'
            and p_payload#>>'{payload,veredicto}' in ('PASS','DEVOLVER')
            and jsonb_typeof(p_payload#>'{payload,puntajes}')='object'
            and jsonb_typeof(p_payload#>'{payload,juez}')='string'
            and p_payload#>>'{payload,juez}' ~ '^[A-Z][A-Z0-9_-]{1,79}$'
            and p_payload#>>'{payload,modo}'='CONTEXTO_ACTUAL'
            and p_payload#>'{payload,revisor_es_productor}'='true'::jsonb
            and jsonb_typeof(p_payload#>'{payload,llamadas_modelo}')='number'
            and p_payload#>>'{payload,llamadas_modelo}'='0'
            and jsonb_typeof(p_payload#>'{payload,evidencia_ref}')='string'
            and length(btrim(p_payload#>>'{payload,evidencia_ref}'))>=5
            and not exists(select 1 from jsonb_each(p_payload#>'{payload,puntajes}') j(k,v)
               where jsonb_typeof(j.v) is distinct from 'object'
               or jsonb_typeof(j.v->'puntaje') is distinct from 'number'
               or (j.v->>'puntaje')::numeric not between 0 and 1
               or ((j.v->>'puntaje')::numeric<1 and length(btrim(coalesce(j.v->>'observacion','')))<10))
          when 'deprecar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          else false end;
    when 'nucleo-rule-governed-receipt/v1' then
      return p_payload->>'evidence_schema_version'='nucleo-rule-governed-receipt/v1'
        and (p_payload - array['evidence_schema_version','identity','op','regla','version','package_sha256','version_sha256','request_sha256','disposition','receipt_sha256'])='{}'::jsonb
        and jsonb_typeof(p_payload->'identity')='object'
        and ((p_payload->'identity') ?& array['repository','workflow_ref','workflow_sha','run_id','run_attempt','actor_id'])
        and p_payload#>>'{identity,repository}'='cristhianlujan/claude-persona-lf-patch'
        and p_payload#>>'{identity,workflow_sha}' ~ '^[0-9a-f]{40}$'
        and p_payload#>>'{identity,run_id}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,run_attempt}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,actor_id}' ~ '^[1-9][0-9]*$'
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'version')='number'
        and p_payload->>'version' ~ '^(0|[1-9][0-9]*)$'
        and ((p_payload->>'version'='0' and p_payload->'package_sha256'='null'::jsonb and p_payload->'version_sha256'='null'::jsonb)
          or (p_payload->>'version'<>'0' and p_payload->>'package_sha256' ~ '^[0-9a-f]{64}$' and p_payload->>'version_sha256' ~ '^[0-9a-f]{64}$'))
        and p_payload->>'request_sha256' ~ '^[0-9a-f]{64}$'
        and length(btrim(p_payload->>'disposition'))>0
        and p_payload->>'receipt_sha256'=encode(sha256(convert_to((p_payload-'receipt_sha256')::text,'UTF8')),'hex');
    when 'ci-run-observation/v1' then
      return coalesce(
        p_payload->>'evidence_schema_version'='ci-run-observation/v1'
        and (p_payload - ARRAY['evidence_schema_version','repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name','status','conclusion','created_at','observed_at','validation_report'])='{}'::jsonb
        and jsonb_typeof(p_payload->'repository')='string'
        and p_payload->>'repository' ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
        and jsonb_typeof(p_payload->'pr')='number' and p_payload->>'pr' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'head_sha')='string' and p_payload->>'head_sha' ~ '^[0-9a-f]{40}$'
        and jsonb_typeof(p_payload->'run_id')='string' and p_payload->>'run_id' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'run_attempt')='number' and p_payload->>'run_attempt' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'workflow_ref')='string' and length(btrim(p_payload->>'workflow_ref'))>0
        and jsonb_typeof(p_payload->'check_name')='string' and length(btrim(p_payload->>'check_name'))>0
        and jsonb_typeof(p_payload->'status')='string'
        and p_payload->>'status' in ('queued','in_progress','waiting','pending','requested','completed')
        and jsonb_typeof(p_payload->'created_at')='string' and jsonb_typeof(p_payload->'observed_at')='string'
        and private.fn_lf_try_timestamptz(p_payload->>'created_at') is not null
        and private.fn_lf_try_timestamptz(p_payload->>'observed_at') >= private.fn_lf_try_timestamptz(p_payload->>'created_at')
        and ((p_payload->>'status'<>'completed' and p_payload->'conclusion'='null'::jsonb)
          or (p_payload->>'status'='completed' and jsonb_typeof(p_payload->'conclusion')='string'
            and p_payload->>'conclusion' in ('success','failure','cancelled','timed_out','action_required','neutral','skipped','stale','startup_failure')))
        and (p_payload->'validation_report'='null'::jsonb
          or (p_payload->>'status'='completed' and p_payload->>'conclusion'='failure'
            and jsonb_typeof(p_payload->'validation_report')='object'
            and p_payload#>>'{validation_report,verdict}'='FAIL'
            and jsonb_typeof(p_payload#>'{validation_report,failures}')='array'
            and jsonb_typeof(p_payload#>'{validation_report,failure_count}')='number'
            and p_payload#>>'{validation_report,failure_count}'=jsonb_array_length(p_payload#>'{validation_report,failures}')::text
            and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,failures}') f(v)
              where jsonb_typeof(f.v) is distinct from 'object'
                or jsonb_typeof(f.v->'domain') is distinct from 'string' or nullif(btrim(f.v->>'domain'),'') is null
                or jsonb_typeof(f.v->'code') is distinct from 'string' or nullif(btrim(f.v->>'code'),'') is null
                or (f.v ? 'action' and (jsonb_typeof(f.v->'action') is distinct from 'string' or nullif(btrim(f.v->>'action'),'') is null)))
            and (not ((p_payload->'validation_report') ? 'domains_not_run')
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,domains_not_run}') f(v)
                  where jsonb_typeof(f.v) is distinct from 'string' or nullif(btrim(f.v#>>'{}'),'') is null)))
            and (jsonb_array_length(p_payload#>'{validation_report,failures}')>0
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                  and jsonb_array_length(p_payload#>'{validation_report,domains_not_run}')>0)))),false);
    else return false;
  end case;
exception when others then return false;
end
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;
CREATE OR REPLACE FUNCTION public.lf_nucleo_rule_governed_v1(p_request jsonb, p_request_preimage text, p_request_sha256 text, p_oidc_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 f jsonb:='[]'; report jsonb; claims jsonb; caller0 jsonb; receipt jsonb; prior jsonb;
 op0 text:=p_request->>'op'; code0 text:=p_request->>'regla'; data0 jsonb:=p_request->'payload';
 v integer; expected0 integer; package0 text; hash0 text; result0 jsonb;
 execution0 text; now0 bigint:=extract(epoch FROM clock_timestamp())::bigint;
 disposition0 text; message0 text; error0 text; action0 text; signature0 text; proposer0 text;
BEGIN
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',p_request) IS NOT TRUE THEN
  f:=f||jsonb_build_object('domain','G05','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Corregir los campos y tipos del esquema LF_NUCLEO_RULE_REQUEST_V1.');
 END IF;
 IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar') THEN
  f:=f||jsonb_build_object('domain','operation','code','NUCLEO_REQUEST_OP_INVALID','action','Usar proponer, juzgar, promover o deprecar.');
 END IF;
 IF code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
  f:=f||jsonb_build_object('domain','rule','code','NUCLEO_REQUEST_RULE_INVALID','action','Indicar el código exacto de la regla.');
 END IF;
 IF coalesce(p_request->>'expected_version','') !~ '^(0|[1-9][0-9]{0,8})$' THEN
  f:=f||jsonb_build_object('domain','version','code','NUCLEO_REQUEST_VERSION_INVALID','action','Indicar versión actual o 0 para NUEVA.');
 ELSE expected0:=(p_request->>'expected_version')::integer; END IF;
 IF jsonb_typeof(data0) IS DISTINCT FROM 'object' THEN
  f:=f||jsonb_build_object('domain','payload','code','NUCLEO_REQUEST_PAYLOAD_INVALID','action','Enviar el payload de la puerta como objeto.');
 END IF;
 BEGIN
  IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^[0-9a-f]{64}$'
    OR octet_length(p_request_preimage)>65536 OR p_request_preimage::jsonb IS DISTINCT FROM p_request
    OR encode(sha256(convert_to(p_request_preimage,'UTF8')),'hex') IS DISTINCT FROM p_request_sha256 THEN
   RAISE EXCEPTION 'request hash invalid';
  END IF;
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','request_hash','code','NUCLEO_REQUEST_HASH_INVALID','action','Reenviar el Issue exacto por el Edge gobernado para recalcular la huella.');
 END;
 BEGIN
  signature0:=private.fn_lf_pg01_rs256_verify_v1(p_oidc_token);
  claims:=private.fn_lf_pg01_jwt_part_v1(p_oidc_token,2);
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','oidc_signature','code','NUCLEO_OIDC_SIGNATURE_INVALID','action','Obtener un token OIDC vigente del workflow autorizado y reconciliar su clave pública.');
 END;
 IF claims IS NOT NULL THEN
  IF claims->>'iss' IS DISTINCT FROM 'https://token.actions.githubusercontent.com'
   OR claims->>'aud' IS DISTINCT FROM 'lf-profiles-governance-caller-v1'
   OR claims->>'repository' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
   OR claims->>'repository_id' IS DISTINCT FROM '1244397752'
   OR claims->>'ref' IS DISTINCT FROM 'refs/heads/main'
   OR claims->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
   OR claims->>'event_name' IS DISTINCT FROM 'issues'
   OR claims->>'environment' IS DISTINCT FROM 'lf-edge-deploy'
   OR (claims ? 'job_workflow_ref' AND claims->>'job_workflow_ref' IS DISTINCT FROM claims->>'workflow_ref') THEN
   f:=f||jsonb_build_object('domain','oidc_scope','code','NUCLEO_OIDC_SCOPE_INVALID','action','Usar el workflow main, evento Issue y entorno autorizados.');
  END IF;
  IF coalesce(claims->>'run_id','') !~ '^[1-9][0-9]{0,29}$'
   OR coalesce(claims->>'run_attempt','') !~ '^[1-9][0-9]{0,9}$'
   OR coalesce(claims->>'workflow_sha','') !~ '^[0-9a-f]{40}$' THEN
   f:=f||jsonb_build_object('domain','oidc_identity','code','NUCLEO_OIDC_IDENTITY_INVALID','action','Recuperar identidad firmada del run y revisión del workflow.');
  END IF;
  -- The technical lane alone is not human approval; only the repository owner
  -- may authorize a mutation by labeling the exact Issue event.
  IF claims->>'repository_owner_id' IS DISTINCT FROM '259964988'
    OR claims->>'actor_id' IS DISTINCT FROM claims->>'repository_owner_id' THEN
   f:=f||jsonb_build_object('domain','owner_authority','code','NUCLEO_OIDC_OWNER_REQUIRED','action','El dueño debe autorizar el Issue exacto mediante el workflow gobernado.');
  END IF;
  IF coalesce(claims->>'exp','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'iat','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'nbf','') !~ '^[0-9]{1,12}$' THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  ELSIF (claims->>'exp')::bigint<=now0 OR (claims->>'iat')::bigint>now0+60
    OR (claims->>'nbf')::bigint>now0+60 THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  END IF;
 END IF;
 IF jsonb_array_length(f)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_GOVERNED_ADMISSION_FAILED','action','Corregir todos los fallos y reemitir por el Issue gobernado.',
    'validation_report',jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
 END IF;
 caller0:=jsonb_build_object('repository',claims->>'repository','workflow_ref',claims->>'workflow_ref','workflow_sha',claims->>'workflow_sha',
   'run_id',claims->>'run_id','run_attempt',claims->>'run_attempt','actor_id',claims->>'actor_id');
 execution0:='GITHUB-OIDC-NUCLEO-'||(claims->>'run_id')||'-R'||(claims->>'run_attempt');
 PERFORM pg_advisory_xact_lock(hashtextextended(execution0,0));
 SELECT e.payload->'nucleo_receipt' INTO prior FROM public.lf_eventos e WHERE e.evento_tipo='GOVERNANCE_AUDIT'
   AND e.created_by_execution_id=execution0 AND e.payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1' ORDER BY e.id DESC LIMIT 1;
 IF prior IS NOT NULL THEN
  IF prior->>'request_sha256' IS DISTINCT FROM p_request_sha256 OR prior->'identity' IS DISTINCT FROM caller0
    OR private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',prior) IS NOT TRUE THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_OIDC_RUN_REPLAY_MISMATCH','action','Usar un Issue y run nuevos para otra solicitud.');
  END IF;
  RETURN jsonb_build_object('outcome','OK','receipt',prior,'replayed',true);
 END IF;
 -- Serialize the rule with the existing promotion lock before checking the pin.
 PERFORM pg_advisory_xact_lock(hashtextextended('nucleo_promover:'||code0,0));
 SELECT x.version,x.hash INTO v,hash0 FROM plataforma.nucleo_regla_versiones x
  WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
  AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
  ORDER BY x.version DESC LIMIT 1;
 v:=coalesce(v,0);
 IF v>0 THEN package0:=plataforma.nucleo_hash_paquete_v1(code0,v); END IF;
 IF v IS DISTINCT FROM expected0 OR package0 IS DISTINCT FROM p_request->>'expected_hash' THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_REQUEST_PIN_STALE','action','Recuperar versión y hash de paquete actuales antes de reemitir.');
 END IF;
 BEGIN
  IF op0='proponer' THEN
   result0:=plataforma.nucleo_regla_proponer_v1(data0,true);
  ELSIF op0='juzgar' THEN
   SELECT x.origen->>'proponente' INTO proposer0 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v AND x.estado='CANDIDATA';
   IF proposer0 IS NULL OR proposer0 !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN
    RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO';
   END IF;
   -- G05 binds CONTEXTO_ACTUAL. Keep proposer, hash, rubric and OIDC checks.
   IF data0->>'hash_evaluado' IS DISTINCT FROM package0 THEN RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO'; END IF;
   result0:=plataforma.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO');
  ELSIF op0='promover' THEN
   result0:=plataforma.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb));
  ELSE
   result0:=plataforma.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo');
  END IF;
  disposition0:=coalesce(result0->>'resultado',result0->>'estado','INDETERMINADA');
 EXCEPTION WHEN others THEN
  GET STACKED DIAGNOSTICS message0=MESSAGE_TEXT;
  error0:=split_part(message0,':',1);
  SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=error0;
  IF action0 IS NULL THEN error0:='NUCLEO_DOOR_REJECTED'; action0:='Revisar la puerta, su contrato y la versión actual antes de reintentar.'; END IF;
  result0:=jsonb_build_object('code',error0,'action',action0); disposition0:='RECHAZADA';
 END;
 IF result0->>'version' ~ '^[1-9][0-9]*$' THEN v:=(result0->>'version')::integer; END IF;
 IF v>0 THEN
  SELECT x.hash INTO hash0 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
  package0:=plataforma.nucleo_hash_paquete_v1(code0,v);
 END IF;
 receipt:=jsonb_build_object('evidence_schema_version','nucleo-rule-governed-receipt/v1','identity',caller0,'op',op0,'regla',code0,
  'version',v,'package_sha256',package0,'version_sha256',hash0,'request_sha256',p_request_sha256,'disposition',disposition0);
 receipt:=receipt||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(receipt::text,'UTF8')),'hex'));
 IF private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',receipt) IS NOT TRUE THEN
  RAISE EXCEPTION 'NUCLEO_RECEIPT_INVALID' USING HINT='Revisar el registro G05 y la identidad de la versión; toda la operación se revierte.';
 END IF;
 -- Existing immutable operational audit; no acceptance declared. The nested
 -- receipt has independently passed G05. Audit and door are atomic.
 INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id)
 VALUES('GOVERNANCE_AUDIT','NUCLEO_RULE',code0,'Operación de regla mediante autoridad OIDC','INFO',
  jsonb_build_object('evidence_schema_version','operational-event/v2','execution_id',execution0,
   'producer','NUCLEO_RULE_GOVERNED_OIDC_V1','purpose','Auditar operación normativa con identidad y huella',
   'acceptance_declared',false,'occurred_at',clock_timestamp(),'nucleo_receipt',receipt),
  'GITHUB_OIDC',execution0);
 RETURN jsonb_build_object('outcome','OK','receipt',receipt,'result',result0,'replayed',false);
END $function$;
COMMIT;
