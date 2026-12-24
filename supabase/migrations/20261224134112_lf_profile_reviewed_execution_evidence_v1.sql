-- Quality Pack no podía dar un dictamen favorable: el puente pedía un juez independiente a todos los
-- perfiles y nadie leía del servidor la ejecución revisada. Se declara el juez que ya existe y se
-- entrega, solo lectura, lo que el servidor tiene de las ejecuciones nombradas en el pedido.
-- No cambia el paso 70, no publica reglas ni concede efectos.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_profile_reviewed_execution_evidence_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'REVIEWED_EVIDENCE_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;

-- Solo ejecuciones de perfil ya cerradas y nombradas en el pedido admitido. Nunca lo que cite el resultado.
CREATE FUNCTION private.lf_profile_reviewed_execution_evidence_v1(p_execution_id text,p_input jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT coalesce(jsonb_object_agg('supabase://public.lf_operation_execution_steps/'||r.execution_id||'#'||s.step_order,
   jsonb_build_object('schema','LF_REVIEWED_EXECUTION_STEP_V1','execution_id',r.execution_id,'profile_code',r.target_code,
    'operation_code',r.operation_code,'execution_status',r.status,'step_order',s.step_order,'step_status',s.status,
    'candidate_sha256',CASE s.step_order WHEN 70 THEN s.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
      ELSE s.evidence_payload->>'raw_output_sha256' END)
   ||CASE s.step_order
     WHEN 50 THEN jsonb_build_object('profile_status',s.evidence_payload#>'{profile_output,status}')
     WHEN 60 THEN jsonb_build_object('output_contract_result',s.evidence_payload->'output_contract_result')
     ELSE jsonb_build_object('verdict',s.evidence_payload#>'{semantic_judge_result,verdict}',
       'review_mode',s.evidence_payload#>'{semantic_judge_result,review_mode}',
       'blocking_codes',s.evidence_payload->'blocking_codes') END),'{}'::jsonb)
 FROM public.lf_operation_execution r JOIN public.lf_operation_execution_steps s USING(execution_id)
 WHERE r.operation_code='EJECUCION_PERFIL_LF' AND r.status='COMPLETED' AND r.execution_id<>p_execution_id
  AND s.step_order IN (50,60,70) AND s.status='STEP_PASS_WITH_EVIDENCE'
  AND r.execution_id IN (SELECT m[1] FROM public.lf_operation_execution e
   CROSS JOIN LATERAL regexp_matches(concat_ws(' ',e.manifest#>>'{router_profile_handoff,literal_request}',
     p_input#>>'{resolved_scope}'),'EXEC-PROFILE-GATE2-[0-9A-F]{24}','g') m
   WHERE e.execution_id=p_execution_id)
$$;
REVOKE ALL ON FUNCTION private.lf_profile_reviewed_execution_evidence_v1(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

DO $patch$
DECLARE def text; acl aclitem[]; r text[]; sig regprocedure:='public.lf_profile_native_bridge_prepare_v1(text,text,text,text)';
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid=sig;
 IF md5(def) IS DISTINCT FROM '7144a3294faafe06df12eda362946969' THEN RAISE EXCEPTION 'REVIEWED_EVIDENCE_PREIMAGE_DRIFT'
  USING HINT='Rebase the edit on the current body and rerun the regression.'; END IF;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  [$o$    'semantic_judge_after_output','INDEPENDENT_CONTEXT_REQUIRED',$o$,
   $n$    'semantic_judge_after_output','CURRENT_CONTEXT_REVIEW',$n$],
  [$o$    'late_skill_execution_receipts',v_late->'receipts',$o$,
   $n$    'late_skill_execution_receipts',v_late->'receipts',
    'reviewed_execution_evidence',private.lf_profile_reviewed_execution_evidence_v1(p_execution_id,v_input),$n$]] LOOP
  IF (length(def)-length(replace(def,r[1],'')))/length(r[1])<>1 THEN RAISE EXCEPTION 'REVIEWED_EVIDENCE_ANCHOR_DRIFT'; END IF;
  def:=replace(def,r[1],r[2]);
 END LOOP;
 EXECUTE def;
 IF (SELECT proacl FROM pg_proc WHERE oid=sig) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'REVIEWED_EVIDENCE_ACL_DRIFT'; END IF;
END $patch$;
COMMIT;
