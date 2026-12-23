-- Un perfil que responde "faltan decisiones" puede cerrar su ejecución.
-- El paso 70 exigía siempre la colección de la entrega completa (en Producto, los criterios de
-- aceptación), aunque el esquema del modo "falta información" no la tenga: EXEC-PROFILE-GATE2-510B47AF426245E32CBB6B2D.
-- Ahora el contrato del perfil puede declarar variantes por tipo de salida, el rechazo dice su motivo
-- y la devolución al orquestador lleva las decisiones que faltan.
BEGIN;
DO $patch$
DECLARE def text; acl aclitem[]; c record; r text[];
BEGIN
 FOR c IN SELECT * FROM (VALUES
  ('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)','32907d05a77839c80af9d5067a5e8e10',ARRAY[
   -- 1. Una variante sustituye los requisitos solo si su condición coincide con la salida entregada.
   [$o$    for required_path in
$o$,
    $n$    requirements:=coalesce((
      select requirements||(v.item-'when')
        from jsonb_array_elements(requirements->'variants') with ordinality v(item,ord)
       where jsonb_path_exists(execute_step.evidence_payload->'profile_output',
                               (v.item->>'when')::jsonpath,'{}',true)
       order by v.ord limit 1),requirements);
    for required_path in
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
  v_why jsonb:=coalesce(v_gap->'why_required',v_gap->'why_blocking');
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
      'resolved_from_context'$n$]])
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

-- Versión nueva del contrato. La colección de la entrega completa sigue igual; las salidas sin entrega
-- completa ya las valida su esquema en el paso 60.
DO $config$
DECLARE c record; prior jsonb; wanted jsonb;
BEGIN
 FOR c IN SELECT * FROM (VALUES
  ('DELIVERABLE_REQUIRED:PERFIL-PRODUCT-DIRECTOR-LF','d9869bf46025488b9b7b3f1971cd67ed',
   '$ ? (@.output_type == "PRODUCT_MISSING_INPUT_STATE" || @.output_type == "BLOCKED_PRODUCT_RISK")'),
  ('DELIVERABLE_REQUIRED:PERFIL-UI-ARCHITECT','d203724bcbf7444c9b819ff365449d62',
   '$ ? (exists(@.pipeline_action) && !exists(@.output_type) && !exists(@.decision_subject))')
 ) x(k,md5,cond) LOOP
  PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||c.k,0));
  SELECT config_value::jsonb INTO prior FROM plataforma.config_global
   WHERE scope='NUCLEO' AND config_key=c.k AND value_type='JSON' AND value_status='REAL'
   ORDER BY valid_from DESC LIMIT 1;
  IF md5(prior::text) IS DISTINCT FROM c.md5 THEN
   RAISE EXCEPTION 'Reconciliar la versión vigente de % antes de aplicar',c.k;
  END IF;
  PERFORM c.cond::jsonpath;
  wanted:=prior||jsonb_build_object('version',(prior->>'version')::int+1,
    'variants',jsonb_build_array(jsonb_build_object('when',c.cond,'collections','[]'::jsonb)));
  INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
  VALUES('NUCLEO',c.k,wanted::text,'JSON','REAL','Paso 70 · requisitos por tipo de salida del perfil. #6045');
 END LOOP;
END $config$;
COMMIT;
