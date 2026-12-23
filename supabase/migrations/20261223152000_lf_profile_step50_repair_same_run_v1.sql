-- Un paso 50 rechazado se repara en la misma ejecución.
-- Antes el puente ignoraba el rechazo, intentaba el paso 60 y D07 deshacía todo (Issue #7131), o la
-- ejecución quedaba sin salida (EXEC-PROFILE-GATE2-E034F337A0B7F533D8993026). Ahora devuelve el
-- rechazo del registrador con su orden D07 y acepta el reintento. Un paso limpio se comporta igual.
BEGIN;
DO $patch$
DECLARE def text; acl aclitem[]; c record; r text[];
BEGIN
 FOR c IN SELECT * FROM (VALUES
  ('public.lf_profile_native_bridge_record_output_v1(text,jsonb,jsonb,text,text,text)','a05190b6cc5c90213976334367a69b07',ARRAY[
   -- 1. El registrador decide si un intento rechazado se puede reemplazar.
   [$o$WHERE execution_id=p_execution_id AND step_id='execute_profile';

  IF v_existing IS NULL THEN$o$,
    $n$WHERE execution_id=p_execution_id AND step_id='execute_profile';

  IF v_existing IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN$n$],
   [$o$  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_EXECUTE_PROFILE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;$o$,
    $n$    -- 2. Sin paso 50 limpio no se intenta el 60: se devuelve el rechazo con su orden.
    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(v_step->>'code','BLOCK_PROFILE_NATIVE_BRIDGE_EXECUTE_PROFILE_NOT_CLEAN'),
        'step_status',v_step->>'status',
        'next_action','REPAIR_AND_RESUME_SAME_STEP'
      );
    END IF;
  END IF;$n$],
   -- 3. Lo mismo para el paso 60.
   [$o$WHERE execution_id=p_execution_id AND step_id='output_validate';

  IF v_existing IS NULL THEN$o$,
    $n$WHERE execution_id=p_execution_id AND step_id='output_validate';

  IF v_existing IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE' THEN$n$],
   [$o$  ELSIF v_existing<>'STEP_PASS_WITH_EVIDENCE' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_NATIVE_BRIDGE_OUTPUT_VALIDATE_NOT_CLEAN',
      'step_status',v_existing
    );
  END IF;$o$,
    $n$    IF v_step->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN
      RETURN v_step||jsonb_build_object(
        'status','BLOCKED',
        'blocking_code',coalesce(v_step->>'code','BLOCK_PROFILE_NATIVE_BRIDGE_OUTPUT_VALIDATE_NOT_CLEAN'),
        'step_status',v_step->>'status',
        'next_action','REPAIR_AND_RESUME_SAME_STEP'
      );
    END IF;
  END IF;$n$]]),
  -- 4. El recibo de la skill corrida tras el rechazo llega al reintento: solo un paso 50 limpio cierra la selección.
  ('public.lf_profile_skill_reconcile_late_v1(text)','02276ffd775534cf50eb1adddf8bf0f7',ARRAY[
   [$o$WHERE execution_id=p_execution_id AND step_id='execute_profile') THEN$o$,
    $n$WHERE execution_id=p_execution_id AND step_id='execute_profile'
             AND status='STEP_PASS_WITH_EVIDENCE') THEN$n$]])
 ) x(sig,preimage,edits) LOOP
  SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid=c.sig::regprocedure;
  IF md5(def) IS DISTINCT FROM c.preimage THEN RAISE EXCEPTION 'STEP50_REPAIR_PREIMAGE_DRIFT:%',c.sig; END IF;
  FOREACH r SLICE 1 IN ARRAY c.edits LOOP
   IF (length(def)-length(replace(def,r[1],'')))/length(r[1])<>1 THEN RAISE EXCEPTION 'STEP50_REPAIR_ANCHOR_DRIFT:%',c.sig; END IF;
   def:=replace(def,r[1],r[2]);
  END LOOP;
  EXECUTE def;
  IF (SELECT proacl FROM pg_proc WHERE oid=c.sig::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'STEP50_REPAIR_ACL_DRIFT:%',c.sig; END IF;
 END LOOP;
END $patch$;
COMMIT;
