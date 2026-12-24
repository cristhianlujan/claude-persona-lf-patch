-- La renovación exige un canario de la revisión ya publicada, pero nadie podía registrarlo:
-- la actualización está cerrada y el libro de evidencias no admite que ella sea la productora.
-- Se registra por el transporte existente y el emisor lo lee si su productor nombra esta actualización.
BEGIN;
CREATE FUNCTION private.lf_profile_renewal_canary_v1(p_code text,p_update text,p_tree text,p_train text,p_canary jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog','public','private' AS $function$
DECLARE plan jsonb; s jsonb; rev text; head text; digest text; orch text; prod text; led text; child text;
 payload jsonb; ref text; scope jsonb; cap text; res jsonb; creation text;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
 THEN RAISE EXCEPTION 'RENEWAL_PHASE_REQUIRED' USING HINT='Use a matching active Train reservation.'; END IF;
 plan:=private.lf_profile_renewal_scope_v1(p_code,p_update,p_tree);
 s:=plan->'source_binding'; rev:=plan->>'revision_sha256'; head:=s->>'merge_sha'; creation:=s->>'creation_execution_id';
 IF (p_canary->>'schema'='S26_ADVERSARIAL_RESULT_V1' AND p_canary->>'status'='PASS' AND p_canary->>'tree_sha'=p_tree
   AND p_canary->>'merge_sha'=head AND (p_canary->>'invalid_cases')::int>0 AND (p_canary->>'caught')::int>0
   AND (p_canary->>'controls')::int>0 AND p_canary->'controls_rejected_wrongly'='[]'::jsonb AND p_canary->'blocking_codes'='[]'::jsonb) IS NOT TRUE
 THEN RAISE EXCEPTION 'RENEWAL_CANARY_NOT_PASSED' USING HINT='Run the declared adversarial suite on the merged tree and send its result.'; END IF;
 digest:=encode(extensions.digest(convert_to(jsonb_build_array(s,p_canary)::text,'UTF8'),'sha256'),'hex');
 orch:='EXEC-PROFILE-RENEWAL-ORCH-'||left(digest,24); prod:='EXEC-PROFILE-RENEWAL-CANARY-'||left(digest,24); led:='EXEC-PROFILE-RENEWAL-LEDGER-'||left(digest,24);
 -- profile_case_binding es la fuente exacta: su huella es la revisión que lee el emisor.
 payload:=jsonb_build_object('creation_execution_id',creation,'profile_case_binding',s,'verdict','PASS','canary',p_canary,'effect_authority',false,
  'evidence_refs',jsonb_build_array('github://cristhianlujan/claude-persona-lf-patch@'||head,
   'supabase://public/lf_operation_execution_steps/'||p_update||'/regression_after',
   'lf://renewal/'||rev||'/reuse/'||(plan->>'base_id'),'lf://renewal/'||rev||'/affected/pass/'||(s->>'proof_sha256'),'lf://renewal/'||rev||'/canary/pass'));
 ref:='supabase://public/lf_operation_execution/'||prod||'/manifest/native_material';
 FOREACH child IN ARRAY ARRAY[orch,prod,led] LOOP
  res:=public.fn_lf_operation_reserve_execution_v1(child,'ORQUESTACION_PIPELINE_LF','PERFIL',p_code,'profile-renewal:'||child,digest,orch,NULL,NULL,
   jsonb_build_object('plan_digest',digest,'creation_execution_id',creation,'update_execution_id',p_update,'effect_authority',false)
   ||CASE WHEN child=orch THEN '{}'::jsonb ELSE jsonb_build_object('orchestrator_execution_id',orch,'capability_code','EVIDENCE_LEDGER') END
   ||CASE WHEN child=prod THEN jsonb_build_object('native_material',payload,'profile_evidence',jsonb_build_object(
     'schema_version','LF_PROFILE_NATIVE_PRODUCER_ENVELOPE_V1','receipt_kind','PROFILE_CASE_EXECUTION','creation_execution_id',creation,
     'subject_ref',p_code,'source_head_sha',head,'subject_sha256',rev,
     'authority_ref','supabase://public/lf_operation_execution_steps/'||p_update||'/semantic_judge',
     'resolver_id','LF_SUPABASE_READBACK_V1','provider','SUPABASE','provider_ref',ref,'verification_method','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST',
     'verification_payload',jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,'provider_result_ref',ref,
      'provider_result_sha256',encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex')),
     'receipt_payload',payload)) ELSE '{}'::jsonb END);
  IF res->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'RENEWAL_CANARY_RESERVE:%',res; END IF;
 END LOOP;
 IF (SELECT e.manifest->'native_material' FROM public.lf_operation_execution e WHERE e.execution_id=prod) IS DISTINCT FROM payload
 THEN RAISE EXCEPTION 'RENEWAL_CANARY_READBACK'; END IF;
 scope:=private.lf_profile_evidence_scope_v1(creation,prod,'EVIDENCE_LEDGER','PROFILE_CASE_EXECUTION',p_code,rev,head);
 SELECT c.manifest_sha256 INTO STRICT cap FROM public.lf_capability_current c WHERE c.capability_code='EVIDENCE_LEDGER';
 FOREACH child IN ARRAY ARRAY[prod,led] LOOP
  res:=public.fn_lf_orchestrator_dispatch_receipt_v1(orch,child,'EVIDENCE_LEDGER',digest,scope,orch);
  IF res->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'RENEWAL_CANARY_DISPATCH:%',res; END IF;
  res:=public.fn_lf_capability_bind_from_orchestrator_v1(child,'EVIDENCE_LEDGER',cap,digest,(res->>'receipt_id')::uuid,child);
  IF res->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'RENEWAL_CANARY_BIND:%',res; END IF;
 END LOOP;
 res:=private.lf_profile_evidence_anchor_native_v1(prod,led,p_train);
 IF res->>'verification_state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'RENEWAL_CANARY_ANCHOR:%',res; END IF;
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),updated_by_execution_id=execution_id,
  checkpoint_payload=jsonb_build_object('receipt_id',res->>'receipt_id','effect_authority',false)
 WHERE execution_id IN (orch,prod,led) AND status='IN_PROGRESS';
 RETURN res;
END $function$;
REVOKE ALL ON FUNCTION private.lf_profile_renewal_canary_v1(text,text,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

DO $emit$
DECLARE f constant regprocedure:='private.lf_profile_renewal_emit_v1(text,text,text,text,text)'::regprocedure;
 old constant text:='WHERE v.execution_id=p_update AND v.subject_type=''PERFIL''';
 new constant text:='WHERE (v.execution_id=p_update OR EXISTS (SELECT 1 FROM public.lf_operation_execution producer
          WHERE producer.execution_id=v.execution_id AND producer.operation_code=''ORQUESTACION_PIPELINE_LF''
          AND producer.target_code=v_code AND producer.manifest->>''update_execution_id''=p_update))
          AND v.subject_type=''PERFIL''';
 body text:=pg_get_functiondef(f);
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'b0d3fed651476c621011308b7d91a325b5e5faf1f3712a7a2661a99d5a6c99ea'
 OR length(body)-length(replace(body,old,''))<>length(old)
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_EMIT_DRIFT' USING HINT='Read the current emitter before changing it.'; END IF;
 EXECUTE replace(body,old,new);
 IF position(new IN (SELECT prosrc FROM pg_proc WHERE oid=f))=0 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_EMIT_READBACK'; END IF;
END $emit$;
COMMIT;
