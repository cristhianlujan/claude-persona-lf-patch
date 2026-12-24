-- Un perfil no se cierra con una operación hija abierta: hecho calculado por el servidor y salida
-- en la misma ejecución. Registra; no califica, activa, publica reglas ni concede efectos.
-- Antes nada lo impedía: 2 de 38 ejecuciones cerraron con 3 hijas abiertas, que se retiran aquí.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d06_child_operations_closed_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D06_CHILD_OPERATION_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;

INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES
 ('child_operations_closed','boolean','ninguna','Al cerrar una ejecución, ninguna operación hija que ella abrió sigue IN_PROGRESS, salvo la reemplazada por otra posterior del mismo objetivo que terminó bien.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen) VALUES
 ('DEPENDENCIES','child_operations_closed','CURADO');
INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('DEPENDENCIES_CHILD_OPERATION_OPEN','MODULO.D06','Operación hija abierta al cerrar',
  'Terminar cada operación de open_child_operations, o reemplazarla con otra del mismo objetivo que termine bien, y continuar la misma ejecución para repetir report_output. Si la hija lleva 24 horas sin avance, ese reintento la retira como ABANDONED.');

-- '[]' closes; a list names what is still open. NULL when the execution does not
-- exist, so the runner reports it unavailable. Before a clean semantic_judge there
-- is no close to decide: rule children legitimately need that step to finish.
CREATE FUNCTION private.lf_profile_open_child_operations_v1(p_execution_id text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s
     WHERE s.execution_id=p.execution_id AND s.step_id='semantic_judge' AND s.status='STEP_PASS_WITH_EVIDENCE')
   THEN coalesce((SELECT jsonb_agg(jsonb_build_object('execution_id',c.execution_id,'operation_code',c.operation_code,
       'target_code',c.target_code) ORDER BY c.execution_id)
     FROM public.lf_operation_execution c
     WHERE c.status='IN_PROGRESS' AND EXISTS(SELECT 1 FROM public.lf_skill_invocation_v1 i
         WHERE i.parent_execution_id=p.execution_id AND i.child_execution_id=c.execution_id)
       AND NOT EXISTS(SELECT 1 FROM public.lf_operation_execution r
         WHERE r.operation_code=c.operation_code AND r.target_type=c.target_type AND r.target_code=c.target_code
           AND r.created_at>c.created_at AND r.status IN ('COMPLETED','CONTROLLED_READ_ONLY_PASS'))),'[]'::jsonb)
   ELSE '[]'::jsonb END
 FROM public.lf_operation_execution p WHERE p.execution_id=p_execution_id
$$;
REVOKE ALL ON FUNCTION private.lf_profile_open_child_operations_v1(text) FROM PUBLIC,anon,authenticated,service_role;

DO $patch$
DECLARE def text; acl aclitem[]; c record; r text[];
BEGIN
 FOR c IN SELECT * FROM (VALUES
  ('private.lf_validator_descriptor_v1(text)','01a3b65364543898f26e37d381a1bf4f',ARRAY[
   [$o$'private.lf_profile_required_skills_completed_v1(text)','boolean'::regtype)
$o$,
    $n$'private.lf_profile_required_skills_completed_v1(text)','boolean'::regtype),
   ('child_operations_closed','private.lf_profile_open_child_operations_v1(text)','jsonb'::regtype)
$n$]]),
  ('private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)','cab47fb70ef67e458528e435cad7e008',ARRAY[
   [$o$               ok:=private.lf_profile_required_skills_completed_v1(p_execution_id);
$o$,
    $n$               ok:=private.lf_profile_required_skills_completed_v1(p_execution_id);
             WHEN 'child_operations_closed' THEN
               ok:=private.lf_profile_open_child_operations_v1(p_execution_id)='[]'::jsonb;
$n$]]),
  -- El paso 80 rechazado se repara en la misma ejecución, igual que el 50 (#7132).
  ('public.lf_profile_native_bridge_record_report_v1(text,text,text)','70fabfaa076c9e63c63bab94058c481c',ARRAY[
   [$o$  IF v_existing IS NULL THEN
    IF e.status<>'IN_PROGRESS' THEN$o$,
    $n$  IF v_existing IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN
    IF e.status<>'IN_PROGRESS' THEN$n$],
   -- Salida: el aviso ya se dio en el intento anterior; la función exige 24 h sin avance.
   [$o$    v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
$o$,
    $n$    PERFORM public.lf_execution_mark_abandoned_v1(c.value->>'execution_id','PARENT_CLOSE_RETRIED_WITHOUT_CHILD_PROGRESS:'||p_execution_id)
     FROM public.lf_operation_execution_steps s
     CROSS JOIN LATERAL jsonb_array_elements(private.lf_profile_open_child_operations_v1(p_execution_id)) c
     WHERE s.execution_id=p_execution_id AND s.step_id='report_output'
       AND s.evidence_payload->'blocking_codes' ? 'DEPENDENCIES_CHILD_OPERATION_OPEN';
    v_actor:=coalesce(nullif(btrim(p_actor_execution_id),''),p_execution_id);
$n$],
   [$o$      RETURN jsonb_build_object(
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
  END IF;$o$,
    $n$      RETURN v_step||jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(v_step->>'code','BLOCK_PROFILE_NATIVE_REPORT_RECORD_REJECTED'),
        'step_status',v_step->>'status',
        'open_child_operations',private.lf_profile_open_child_operations_v1(p_execution_id),
        'next_action','REPAIR_AND_RESUME_SAME_STEP'
      );
    END IF;
  END IF;$n$]])
 ) x(sig,preimage,edits) LOOP
  SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid=c.sig::regprocedure;
  IF md5(def) IS DISTINCT FROM c.preimage THEN RAISE EXCEPTION 'CHILD_OPERATION_PREIMAGE_DRIFT:%',c.sig
    USING HINT='Rebase the edit on the current body and rerun the PG17 regression.'; END IF;
  FOREACH r SLICE 1 IN ARRAY c.edits LOOP
   IF (length(def)-length(replace(def,r[1],'')))/length(r[1])<>1 THEN RAISE EXCEPTION 'CHILD_OPERATION_ANCHOR_DRIFT:%',c.sig; END IF;
   def:=replace(def,r[1],r[2]);
  END LOOP;
  EXECUTE def;
  IF (SELECT proacl FROM pg_proc WHERE oid=c.sig::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'CHILD_OPERATION_ACL_DRIFT:%',c.sig; END IF;
 END LOOP;
END $patch$;

INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'VALIDATOR',fact,private.lf_validator_contract_v1(fact),private.lf_validator_descriptor_v1(fact)
 FROM (VALUES ('child_operations_closed')) v(fact);

-- Las 3 hijas que quedaron abiertas tras el cierre de su perfil. Autorizado por el dueño el 24/12/2026.
DO $close$
DECLARE left_open text;
BEGIN
 PERFORM public.lf_execution_mark_abandoned_v1(e.execution_id,x.reason)
 FROM (VALUES
  ('EXEC-SKILL-8168FF733293B0AF','REPLACED_BY:EXEC-SKILL-4D46260ECB4BF2FB'),
  ('EXEC-SKILL-378E78E56AD2238C','PARENT_ALREADY_CLOSED:EXEC-PROFILE-GATE2-E9B1C886FBDA9FD94E02A188'),
  ('EXEC-SKILL-6A282DDB5D153BE6','PARENT_ALREADY_CLOSED:EXEC-PROFILE-GATE2-E9B1C886FBDA9FD94E02A188')
 ) x(id,reason) JOIN public.lf_operation_execution e ON e.execution_id=x.id AND e.status='IN_PROGRESS';
 SELECT string_agg(e.execution_id,', ') INTO left_open FROM public.lf_operation_execution e
  WHERE e.status='IN_PROGRESS' AND e.execution_id IN ('EXEC-SKILL-8168FF733293B0AF','EXEC-SKILL-378E78E56AD2238C','EXEC-SKILL-6A282DDB5D153BE6');
 IF left_open IS NOT NULL THEN RAISE EXCEPTION 'CHILD_OPERATION_RETIRE_REJECTED %',left_open
  USING HINT='The child had progress in the last 24 hours: let its owner finish it and drop it from this list.'; END IF;
END $close$;
COMMIT;
