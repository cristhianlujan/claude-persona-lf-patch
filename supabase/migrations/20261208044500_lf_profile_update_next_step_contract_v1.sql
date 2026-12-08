-- Profile Updater: reconcile declared continuation with the existing frozen route.
-- Only Train can apply. No change to policy, judges, bindings, steps or execution history.
DO $repair$
DECLARE
  tr public.lf_operation_execution%ROWTYPE;
  d text := pg_get_functiondef('public.lf_record_profile_operation_step_v1(text,text,text,jsonb,text)'::regprocedure);
  before_other jsonb;
  after_other jsonb;
  n integer;
  needle constant text := '  return jsonb_build_object(''outcome'',''STEP_RECORDED'',''replay'',false,''execution_id'',p_execution_id,''operation_code'',v_execution.operation_code,''step_id'',p_step_id,';
  prefix constant text := $continuation$
  -- Use the already validated frozen route for the successful step receipt.
  -- The decision is persisted above, so resolve its conditional route only now.
  IF v_execution.operation_code='ACTUALIZACION_PERFIL_LF' AND v_snapshot_applies THEN
    IF v_has_evolved_route AND p_step_id='evolution_decision' THEN
      v_route_resolution := public.lf_profile_update_effective_route_v1(p_execution_id);
      IF v_route_resolution->>'outcome' NOT IN ('UPDATE','NO_CHANGE')
         OR coalesce(jsonb_typeof(v_route_resolution->'effective_steps'),'')<>'array' THEN
        RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_ROUTE_UNRESOLVED';
      END IF;
      v_snapshot_steps := v_route_resolution->'effective_steps';
    END IF;
    -- This also preserves frozen legacy sequences and the NO_CHANGE close path.
    SELECT following.value INTO v_contract.next_if_pass
      FROM jsonb_array_elements_text(v_snapshot_steps) WITH ORDINALITY AS current_step(value,ord)
      LEFT JOIN jsonb_array_elements_text(v_snapshot_steps) WITH ORDINALITY AS following(value,ord)
        ON following.ord=current_step.ord+1
      WHERE current_step.value=p_step_id;
  END IF;
$continuation$;
BEGIN
  SELECT * INTO STRICT tr FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
     AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
     AND e.target_code ~ '^[0-9]{14}_lf_profile_update_next_step_contract_v1$'
     AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
     AND e.manifest->>'producer'='lf-migration-merge-train'
     AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
     FOR UPDATE;
  IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code'
     IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_STEP_TRAIN_REQUIRED'; END IF;
  IF md5(d) IS DISTINCT FROM '8b5e6b1adac0a625cf1bcb616cff2665'
     OR (length(d)-length(replace(d,needle,'')))/length(needle)<>1
     OR public.lf_operation_revision_sha256_v1('ACTUALIZACION_PERFIL_LF')
       IS DISTINCT FROM 'be2694d832dc5ec279efa3a653594fe93a5f91fa5544ed0efd186cf36969bfd9'
  THEN RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_STEP_PREIMAGE_DRIFT'; END IF;

  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_step_contracts c
    WHERE c.operation_code='ACTUALIZACION_PERFIL_LF' AND c.step_id='baseline_read'
      AND c.status='ACTIVE_ENFORCEMENT' AND c.next_if_pass='change_scope'
      AND md5(to_jsonb(c)::text)='70468ef89ae1613234b6f099e044d180')
  OR NOT EXISTS (SELECT 1 FROM public.lf_operation_step_contracts c
    WHERE c.operation_code='ACTUALIZACION_PERFIL_LF' AND c.step_id='evolution_decision'
      AND c.status='ACTIVE_ENFORCEMENT' AND c.next_if_pass IS NULL
      AND md5(to_jsonb(c)::text)='aaaf2d5c0884e29432d44cc737512e7d')
  THEN RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_STEP_CONTRACT_DRIFT'; END IF;
  SELECT jsonb_agg(to_jsonb(c) ORDER BY c.step_id) INTO before_other
    FROM public.lf_operation_step_contracts c WHERE c.operation_code='ACTUALIZACION_PERFIL_LF'
      AND c.step_id NOT IN ('baseline_read','evolution_decision');

  -- Keep original operation-level provenance links; the actual DB mutation is
  -- attributed to the exact Train execution in the notes and migration ledger.
  UPDATE public.lf_operation_step_contracts
    SET next_if_pass='method_selection',
        notes=concat_ws(' | ',nullif(notes,''),'Current route: 30 -> 35. Historical frozen routes retain their actual successor. Train: '||tr.execution_id)
    WHERE operation_code='ACTUALIZACION_PERFIL_LF' AND step_id='baseline_read';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_STEP_30_NOT_EXACT'; END IF;
  -- The conditional step has no single static successor. Keep NULL by design.
  -- Its exact successor is emitted by the recorder from the existing frozen route.
  UPDATE public.lf_operation_step_contracts
    SET notes=concat_ws(' | ',nullif(notes,''),'After recorded judge PASS resolve public.lf_profile_update_effective_route_v1: UPDATE -> change_scope (40); NO_CHANGE -> deterministic_validation (90). Blocked decision -> method_selection (35). Recorder returns exact next_gate; next_if_pass intentionally NULL for conditional route. Train: '||tr.execution_id)
    WHERE operation_code='ACTUALIZACION_PERFIL_LF' AND step_id='evolution_decision';
  GET DIAGNOSTICS n=ROW_COUNT;
  IF n<>1 THEN RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_STEP_37_NOT_EXACT'; END IF;

  EXECUTE replace(d,needle,prefix||needle);
  SELECT jsonb_agg(to_jsonb(c) ORDER BY c.step_id) INTO after_other
    FROM public.lf_operation_step_contracts c WHERE c.operation_code='ACTUALIZACION_PERFIL_LF'
      AND c.step_id NOT IN ('baseline_read','evolution_decision');
  IF before_other IS DISTINCT FROM after_other
    OR (SELECT count(*) FROM public.lf_operation_steps s JOIN public.lf_operation_step_contracts c USING(operation_code,step_id)
        WHERE s.operation_code='ACTUALIZACION_PERFIL_LF' AND s.active AND c.status='ACTIVE_ENFORCEMENT')<>17
    OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts WHERE operation_code='ACTUALIZACION_PERFIL_LF' AND step_id='baseline_read' AND next_if_pass='method_selection')
    OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts WHERE operation_code='ACTUALIZACION_PERFIL_LF' AND step_id='evolution_decision' AND next_if_pass IS NULL AND notes LIKE '%NO_CHANGE -> deterministic_validation (90)%')
  THEN RAISE EXCEPTION 'PROFILE_UPDATE_NEXT_STEP_READBACK_MISMATCH'; END IF;
END
$repair$;
