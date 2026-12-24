-- Al abrir una creación o actualización, retira las anteriores del mismo objetivo que llevan 24 horas
-- sin avance y devuelve qué les faltaba. No agrega validaciones: nada nuevo puede frenar una apertura.
-- Antes, 14 operaciones hijas quedaron abiertas y 3 de ellas ya se habían rehecho en otra.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_open_retires_idle_same_target_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'OPEN_RETIRES_IDLE_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;

-- Dato, no código: qué operaciones reemplazan a la anterior del mismo objetivo. EJECUCION_PERFIL_LF
-- no va aquí: un perfil atiende muchos pedidos distintos a la vez.
DO $config$
BEGIN
 IF EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='OPERATION_REPLACES_IDLE_ON_OPEN') THEN
  RAISE EXCEPTION 'Reconciliar la versión existente de OPERATION_REPLACES_IDLE_ON_OPEN antes de aplicar';
 END IF;
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
 VALUES('NUCLEO','OPERATION_REPLACES_IDLE_ON_OPEN',
  '["ACTUALIZACION_PERFIL_LF","ACTUALIZACION_SKILL_LF","CREACION_PERFIL_LF","CREACION_SKILL_LF"]','JSON','REAL',
  'Al abrir una de estas operaciones se retiran las anteriores del mismo objetivo sin avance en 24 horas. #6045');
END $config$;

-- What the opening retired and what each one still lacked. '[]' when nothing was retired.
CREATE FUNCTION private.lf_operation_retired_on_open_v1(p_execution_id text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'execution_id',o.execution_id,'operation_code',o.operation_code,'target_code',o.target_code,'target_path',o.target_path,
   'opened_at',o.created_at,
   'purpose',(SELECT left(s.evidence_payload->>'defect',300) FROM public.lf_operation_execution_steps s
     WHERE s.execution_id=o.execution_id AND s.step_id='change_scope'),
   'pr_number',(SELECT max(s.evidence_payload->>'pr_number') FROM public.lf_operation_execution_steps s WHERE s.execution_id=o.execution_id),
   'missing_steps',(SELECT coalesce(jsonb_agg(t.step_id ORDER BY t.execution_order,t.step_order),'[]'::jsonb) FROM public.lf_operation_steps t
     WHERE t.operation_code=o.operation_code AND t.required AND t.active AND NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s
       WHERE s.execution_id=o.execution_id AND s.step_id=t.step_id AND s.status IN ('STEP_PASS_WITH_EVIDENCE','STEP_CLEAN_PASS')))
  ) ORDER BY o.created_at,o.execution_id),'[]'::jsonb)
 FROM public.lf_operation_execution n JOIN public.lf_operation_execution o
  ON o.operation_code=n.operation_code AND o.target_type=n.target_type AND o.target_code=n.target_code
 WHERE n.execution_id=p_execution_id AND o.status='ABANDONED' AND o.manifest->>'abandoned_reason'='REPLACED_ON_OPEN:'||n.execution_id
$$;

-- Cleaning never decides the opening: one that cannot be retired stays open with a warning.
CREATE FUNCTION private.lf_operation_retire_idle_on_open_v1(p_execution_id text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE prior text;
BEGIN
 FOR prior IN
  SELECT o.execution_id FROM public.lf_operation_execution n JOIN public.lf_operation_execution o
   ON o.operation_code=n.operation_code AND o.target_type=n.target_type AND o.target_code=n.target_code
  WHERE n.execution_id=p_execution_id AND o.execution_id<>n.execution_id AND o.status='IN_PROGRESS' AND o.created_at<=n.created_at
   AND n.operation_code IN (SELECT jsonb_array_elements_text((SELECT c.config_value::jsonb FROM plataforma.config_global c
     WHERE c.scope='NUCLEO' AND c.config_key='OPERATION_REPLACES_IDLE_ON_OPEN' AND c.value_type='JSON' AND c.value_status='REAL'
      AND c.valid_from<=now() ORDER BY c.valid_from DESC LIMIT 1)))
   -- The successor route closes its own predecessor as SUPERSEDED.
   AND NOT EXISTS(SELECT 1 FROM public.lf_skill_invocation_v1 i
     WHERE i.child_execution_id=n.execution_id AND i.skill_code='LF_SKILL_OPEN_SUCCESSOR_EXECUTION')
  ORDER BY o.execution_id
 LOOP
  BEGIN
   PERFORM public.lf_execution_mark_abandoned_v1(prior,'REPLACED_ON_OPEN:'||p_execution_id);
  EXCEPTION WHEN OTHERS THEN
   RAISE WARNING 'OPEN_RETIRE_SKIPPED % %',prior,SQLERRM;
  END;
 END LOOP;
END $$;
REVOKE ALL ON FUNCTION private.lf_operation_retired_on_open_v1(text),private.lf_operation_retire_idle_on_open_v1(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.lf_operation_retired_on_open_v1(text),private.lf_operation_retire_idle_on_open_v1(text) TO service_role;

DO $patch$
DECLARE c record; def text; acl aclitem[]; r text[];
BEGIN
 FOR c IN SELECT * FROM (VALUES
  ('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)','311a0377c43c0698ec12826c1a7f6a78',
   ARRAY[ARRAY[$o$  return jsonb_build_object(
    'result',$o$,$n$  if v_inserted then
    perform private.lf_operation_retire_idle_on_open_v1(v_row.execution_id);
  end if;

  return jsonb_build_object(
    'result',$n$],
    ARRAY[$o$    'dispatch_permitted',v_inserted
$o$,$n$    'dispatch_permitted',v_inserted,
    'retired_on_open',private.lf_operation_retired_on_open_v1(v_row.execution_id)
$n$]]),
  ('public.lf_skill_invoke_v1(text,text,jsonb)','14a487741c79c7e3f2ac9e7d03142421',
   ARRAY[ARRAY[$o$            'child_execution_id',v_prior.child_execution_id,
$o$,$n$            'child_execution_id',v_prior.child_execution_id,
            'retired_on_open',private.lf_operation_retired_on_open_v1(v_prior.child_execution_id),
$n$],
    ARRAY[$o$'evidence_ref',v_ev,'child_execution_id',v_child,
$o$,$n$'evidence_ref',v_ev,'child_execution_id',v_child,
      'retired_on_open',private.lf_operation_retired_on_open_v1(v_child),
$n$]])
 ) x(sig,preimage,edits) LOOP
  SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid=c.sig::regprocedure;
  IF md5(def) IS DISTINCT FROM c.preimage THEN RAISE EXCEPTION 'OPEN_RETIRES_IDLE_PREIMAGE_DRIFT:%',c.sig
    USING HINT='Rebase the edit on the current body and rerun the PG17 regression.'; END IF;
  FOREACH r SLICE 1 IN ARRAY c.edits LOOP
   IF (length(def)-length(replace(def,r[1],'')))/length(r[1])<>1 THEN RAISE EXCEPTION 'OPEN_RETIRES_IDLE_ANCHOR_DRIFT:%',c.sig; END IF;
   def:=replace(def,r[1],r[2]);
  END LOOP;
  EXECUTE def;
  IF (SELECT proacl FROM pg_proc WHERE oid=c.sig::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'OPEN_RETIRES_IDLE_ACL_DRIFT:%',c.sig; END IF;
 END LOOP;
END $patch$;

-- Limpieza única autorizada por el dueño el 24/12/2026: 3 rehechas y 2 sin forma de saber qué les faltaba.
DO $close$
DECLARE left_open text;
BEGIN
 PERFORM public.lf_execution_mark_abandoned_v1(e.execution_id,x.reason)
 FROM (VALUES
  ('EXEC-SKILL-4D861E720AD0A83B','REDONE:CONTENT_ALREADY_ON_MAIN'),
  ('EXEC-SKILL-7F62FA42181E095C','REDONE:PR_5251'),
  ('EXEC-SKILL-A7716CEB92F8C5C5','REDONE:EXEC-SKILL-4F7370443A29DBD6'),
  ('EXEC-SKILL-0AACC36C54225944','OWNER_DECISION:STOPPED_WITHOUT_RECORDED_PLAN'),
  ('EXEC-SKILL-3844F298308D80CF','OWNER_DECISION:STOPPED_WITHOUT_RECORDED_CHANGE')
 ) x(id,reason) JOIN public.lf_operation_execution e ON e.execution_id=x.id AND e.status='IN_PROGRESS';
 SELECT string_agg(e.execution_id,', ') INTO left_open FROM public.lf_operation_execution e
  WHERE e.status='IN_PROGRESS' AND e.execution_id IN ('EXEC-SKILL-4D861E720AD0A83B','EXEC-SKILL-7F62FA42181E095C',
   'EXEC-SKILL-A7716CEB92F8C5C5','EXEC-SKILL-0AACC36C54225944','EXEC-SKILL-3844F298308D80CF');
 IF left_open IS NOT NULL THEN RAISE EXCEPTION 'IDLE_OPERATION_RETIRE_REJECTED %',left_open
  USING HINT='It had progress in the last 24 hours: let its owner finish it and drop it from this list.'; END IF;
END $close$;
COMMIT;
