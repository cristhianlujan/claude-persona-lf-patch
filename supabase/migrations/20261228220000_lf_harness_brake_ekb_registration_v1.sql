-- Harness · cada freno registrado suma su ficha EKB o crea una candidata, sin paso manual.
-- Reutiliza lf_write_pipeline_ekb_v1. No frena, no decide reparaciones y no cambia permisos de efecto.
BEGIN;
SET LOCAL search_path TO public,pg_catalog;
DO $guard$
DECLARE failures text[]:='{}';
BEGIN
 IF encode(sha256(convert_to(pg_get_functiondef('public.lf_write_pipeline_ekb_v1(text,jsonb,text)'::regprocedure),'UTF8')),'hex')
  IS DISTINCT FROM 'ab007064d530ff88479add10411e8404c0de7107423bcc07f7db9251fef97b2a' THEN failures:=array_append(failures,'EKB_WRITER_DRIFT'); END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('private.lf_d07_recorded_step_append_v1(private.lf_execution_transition_receipts_v1,jsonb)'::regprocedure),'UTF8')),'hex')
  IS DISTINCT FROM '8a66a0183a3931f0545b75196154c7cf0fcf32a50234bd8cd92e7eff69f6e419' THEN failures:=array_append(failures,'D07_APPEND_DRIFT'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'BRAKE_EKB_SOURCE_DRIFT:%',array_to_string(failures,',')
  USING HINT='Recuperar las funciones vigentes y recalificar antes de aplicar.'; END IF;
END $guard$;

CREATE FUNCTION private.lf_ekb_register_brake_v1(p_execution_id text,p_step_id text,p_code text)
 RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog'
AS $function$
DECLARE hits text[]; code0 text; state0 text; mark text; out0 jsonb; item jsonb; retired0 boolean;
BEGIN
 -- Solo códigos estables: un mensaje libre no identifica un error repetible.
 IF coalesce(p_code,'') !~ '^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$' OR length(p_code)>160 THEN
  RETURN jsonb_build_object('status','SKIPPED','reason','CODE_NOT_STABLE'); END IF;
 mark:=format('[freno %s/%s/%s]',p_execution_id,p_step_id,p_code);
 PERFORM pg_advisory_xact_lock(hashtextextended('lf-ekb-brake:'||p_code,0));
 SELECT coalesce(array_agg(k.codigo ORDER BY k.codigo),'{}') INTO hits FROM public.lf_error_knowledge k
  WHERE upper(k.estado) IN ('ACTIVE','ACTIVO','OPEN','ABIERTO','CANDIDATO')
   AND (k.patron=p_code OR replace(k.codigo,'-','_')=p_code);
 IF cardinality(hits)>1 THEN
  RETURN jsonb_build_object('status','AMBIGUOUS','codes',to_jsonb(hits),'next_action','Dejar una sola ficha vigente para este código.'); END IF;
 IF cardinality(hits)=1 THEN
  code0:=hits[1];
  -- Una ejecución suma una vez por paso y código, aunque reintente.
  IF EXISTS(SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND strpos(k.evidencia,mark)>0) THEN
   RETURN jsonb_build_object('status','ALREADY_COUNTED','code',code0); END IF;
  item:=jsonb_build_object('codigo',code0,'evidencia',mark);
 ELSE
  code0:='AUTO-'||replace(p_code,'_','-');
  item:=jsonb_build_object('codigo',code0,'patron',p_code,'categoria','HARNESS_BRAKE',
   'titulo','Freno sin ficha: '||p_code,
   'descripcion',format('El paso %s se frenó con %s y la EKB no tenía ficha vigente para ese código.',p_step_id,p_code),
   'causa_raiz','Sin analizar: registro automático del primer freno observado.',
   'prevencion','Sin receta: completar causa, prevención y validación al reparar el primer caso.',
   'validacion','Pendiente de la primera reparación comprobada.',
   'severidad','Medium','lifecycle_phase','VALIDATION','consumer_role',jsonb_build_array('GPT_NATIVE','CLAUDE_NATIVE'),
   'root_cause_family','UNCLASSIFIED_WITH_REASON','detectability','LOUD_EARLY',
   'source_context','Harness · registro automático de frenos','lote_origen','HARNESS-BRAKE-AUTO',
   'source_ref','supabase://public/lf_operation_execution_steps/'||p_execution_id||'/'||p_step_id,'evidencia',mark);
 END IF;
 out0:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,p_execution_id);
 -- Una candidata no entrega receta: lf_d07_ekb_recipe_v1 solo usa fichas activas.
 IF out0->>'classification'='NEW_ERROR' THEN
  UPDATE public.lf_error_knowledge SET estado='CANDIDATO' WHERE codigo=code0; END IF;
 SELECT upper(k.estado),upper(k.estado) NOT IN ('ACTIVE','ACTIVO','OPEN','ABIERTO','CANDIDATO') INTO state0,retired0
  FROM public.lf_error_knowledge k WHERE k.codigo=code0;
 RETURN jsonb_build_object('status',CASE WHEN out0->>'classification'='NEW_ERROR' THEN 'CANDIDATE_CREATED'
   WHEN retired0 THEN 'CLOSED_ERROR_RECURRED' ELSE 'RECURRENCE_COUNTED' END,
  'code',code0,'frequency',out0->'frequency_after','event_id',out0->'event_id')||
  CASE WHEN state0='CANDIDATO' OR retired0 THEN jsonb_build_object('next_action',
   'Al reparar, completar causa, prevención y validación de la ficha '||code0||' y activarla.') ELSE '{}'::jsonb END;
EXCEPTION WHEN OTHERS THEN
 -- El registro nunca impide guardar el freno: el fallo queda visible en la orden.
 RETURN jsonb_build_object('status','FAILED','sqlstate',SQLSTATE,'message',left(SQLERRM,300));
END $function$;
REVOKE ALL ON FUNCTION private.lf_ekb_register_brake_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

DO $wire$
DECLARE fn text; old0 text:=E'BEGIN\n -- Bind the actual recorded payload before sealing.';
 new0 text:=E'BEGIN\n -- Cada freno nuevo cuenta en la EKB antes de sellar la orden.\n'
  ||E' IF p_order->>\'state\' IN (\'OFFERED\',\'BLOCKED\') AND NOT p_order ? \'ekb_registration\' THEN\n'
  ||E'   p_order:=p_order||jsonb_build_object(\'ekb_registration\',private.lf_ekb_register_brake_v1(\n'
  ||E'     p_source.execution_id,p_source.step_id,p_order->>\'recorded_error\'));\n END IF;\n'
  ||E' -- Bind the actual recorded payload before sealing.';
BEGIN
 fn:=pg_get_functiondef('private.lf_d07_recorded_step_append_v1(private.lf_execution_transition_receipts_v1,jsonb)'::regprocedure);
 IF length(fn)-length(replace(fn,old0,''))<>length(old0) THEN RAISE EXCEPTION 'BRAKE_EKB_WIRE_POINT_DRIFT'; END IF;
 EXECUTE replace(fn,old0,new0);
END $wire$;
COMMIT;
