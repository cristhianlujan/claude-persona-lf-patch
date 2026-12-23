-- Un perfil que declara que no puede entregar termina su ejecución con ese resultado.
-- El paso 70 exigía la entrega completa sin mirar lo que el perfil declaraba. Producto quedó en 9 de 11
-- por responder "faltan decisiones" (EXEC-PROFILE-GATE2-510B47AF426245E32CBB6B2D). UI Architect, Procesos y
-- cualquier perfil nuevo con colecciones obligatorias tenían el mismo defecto.
-- La regla es una sola y es dato: DELIVERABLE_NOT_DUE. Vale para todos los perfiles, sin nombrarlos.
BEGIN;
DO $patch$
DECLARE def text; acl aclitem[]; c record; r text[];
BEGIN
 FOR c IN SELECT * FROM (VALUES
  ('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)','32907d05a77839c80af9d5067a5e8e10',ARRAY[
   -- 1. Los requisitos son de la entrega completa. El esquema de cada perfil ya validó en el paso 60
   -- la salida que declara que falta información, está bloqueada o no aplica.
   [$o$    -- F10: scope only the reference data, preserving common collections.
$o$,
    $n$    if (select jsonb_path_exists(execute_step.evidence_payload->'profile_output',
                                 (c.config_value::jsonb->>'when')::jsonpath,'{}',true)
          from plataforma.config_global c
         where c.scope='NUCLEO' and c.config_key='DELIVERABLE_NOT_DUE'
           and c.value_type='JSON' and c.value_status='REAL' and c.valid_from<=now()
         order by c.valid_from desc limit 1) then
      requirements:=null;
    end if;
    -- F10: scope only the reference data, preserving common collections.
$n$]]),
  -- 2. El rechazo conserva el motivo que ya calcula la validación.
  ('public.lf_profile_step70_clean_eval_context_verify_v1(text,jsonb)','a03a6b93a5c23d0572eddfd05bd31d9c',ARRAY[
   [$o$ receipt_ref text;
BEGIN$o$,
    $n$ receipt_ref text; v70 jsonb;
BEGIN$n$],
   [$o$ IF public.lf_profile_execution_trust_validation_v2(p_execution_id,$o$,
    $n$ v70:=public.lf_profile_execution_trust_validation_v2(p_execution_id,$n$],
   [$o$v50.evidence_ref))->>'valid' IS DISTINCT FROM 'true'
$o$,
    $n$v50.evidence_ref));
 IF v70->>'valid' IS DISTINCT FROM 'true'
$n$],
   [$o$'BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS')$o$,
    $n$'BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS',
   'details',coalesce(v70->'details','{}'::jsonb))$n$]]),
  -- 3. La devolución lleva lo que falta aunque el perfil lo publique en deliverable_created o con el
  -- nombre de su esquema. Antes salía vacía. Las condiciones de bloqueo no cambian.
  ('public.lf_profile_result_router_return_classify_v1(jsonb,text,text,text)','3ffc3e4c1d2dc1103db8a60460835936',ARRAY[
   [$o$  v_untyped_unresolved boolean:=false;
BEGIN$o$,
    $n$  v_untyped_unresolved boolean:=false;
  v_gap jsonb:=case when jsonb_typeof(p_profile_output->'deliverable_created')='object'
    then p_profile_output->'deliverable_created'||p_profile_output else p_profile_output end;
  v_missing jsonb:=coalesce(v_gap->'missing_fields',v_gap->'material_missing_inputs',v_gap->'missing_inputs');
  v_why jsonb:=coalesce(v_gap->'why_required',v_gap->'why_blocking',v_gap->'blocking_reason');
BEGIN$n$],
   [$o$      'missing_fields',p_profile_output->'missing_fields',
      'why_required',p_profile_output->'why_required',
      'risk_if_assumed',p_profile_output->'risk_if_assumed',
      'safe_next_gate',p_profile_output->'safe_next_gate'
$o$,
    $n$      'missing_fields',v_missing,
      'why_required',v_why,
      'risk_if_assumed',coalesce(v_gap->'risk_if_assumed','[]'::jsonb),
      'next_input_needed',v_gap->'next_input_needed',
      'safe_next_gate',v_gap->'safe_next_gate'
$n$],
   [$o$      'missing_fields',p_profile_output->'missing_fields',
      'resolved_from_context'$o$,
    $n$      'missing_fields',v_missing,
      'resolved_from_context'$n$],
   -- 4. Decir qué falta ya es una devolución, también en perfiles sin tipo de salida propio.
   -- Antes daba PROFILE_RESULT_UNTYPED_ROUTING_SIGNAL.
   [$o$  IF v_redirect_kind IS NOT NULL THEN
$o$,
    $n$  IF v_redirect_kind IS NULL
     AND ('NEEDS_INPUT' IN (v_status,v_self_verdict) OR 'BLOCKED' IN (v_status,v_self_verdict))
     AND jsonb_typeof(v_missing)='array' AND v_missing<>'[]'::jsonb
  THEN
    v_redirect_kind:='PROFILE_MISSING_INPUT';
    v_payload:=jsonb_build_object('missing_fields',v_missing,'why_required',v_why);
  END IF;

  IF v_redirect_kind IS NOT NULL THEN
$n$]])
 ) x(sig,md5,edits) LOOP
  SELECT pg_get_functiondef(oid),proacl INTO def,acl FROM pg_proc WHERE oid=to_regprocedure(c.sig);
  IF md5(def) IS DISTINCT FROM c.md5 THEN
   RAISE EXCEPTION 'Reconciliar la definición vigente de % antes de aplicar (%)',c.sig,md5(def);
  END IF;
  FOREACH r SLICE 1 IN ARRAY c.edits LOOP
   IF array_length(string_to_array(def,r[1]),1)<>2 THEN
    RAISE EXCEPTION 'Texto no único en %: %',c.sig,left(r[1],80);
   END IF;
   def:=replace(def,r[1],r[2]);
  END LOOP;
  EXECUTE def;
  IF (SELECT proacl FROM pg_proc WHERE oid=to_regprocedure(c.sig)) IS DISTINCT FROM acl THEN
   RAISE EXCEPTION 'Los permisos de % cambiaron',c.sig;
  END IF;
 END LOOP;
END $patch$;

-- status, self_verdict y pipeline_action son lo que el perfil dice de su propia entrega. verdict queda
-- fuera: en Quality Pack es el dictamen sobre la entrega de otro y su revisión sí debe estar completa.
DO $config$
DECLARE
 k constant text:='DELIVERABLE_NOT_DUE';
 st constant text:='like_regex "^(RETURN_TO_ORCHESTRATOR|BLOCK_PIPELINE|BLOCKED|NEEDS_INPUT|NEEDS_MORE_EVIDENCE|NOT_APPLICABLE)"';
 cond text:=format('$ ? (@.status %1$s || @.self_verdict %1$s || @.pipeline_action %1$s || @.pipeline_action == "CONTINUE_WITH_ASSUMPTIONS")',st);
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||k,0));
 IF EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=k) THEN
  RAISE EXCEPTION 'Reconciliar la versión existente de % antes de aplicar',k;
 END IF;
 PERFORM cond::jsonpath;
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
 VALUES('NUCLEO',k,jsonb_build_object('version',1,'when',cond)::text,'JSON','REAL',
  'Paso 70 · salidas de cualquier perfil que declaran que no hay entrega completa. #6045');
END $config$;
COMMIT;
