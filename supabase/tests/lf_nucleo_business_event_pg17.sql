-- Solo dentro del rollback del ciclo R2. Contrato existente copiado de pg_get_functiondef
-- el 22/12/2026 porque la base reducida de CI omite el trigger de lf_eventos.
CREATE OR REPLACE FUNCTION private.fn_lf_normalize_validation_token(p_value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select upper(
    translate(
      regexp_replace(btrim(coalesce(p_value, '')), '[[:space:]]+', ' ', 'g'),
      'ÁÉÍÓÚÜÑÀÈÌÒÙÂÊÎÔÛÄËÏÖÜ',
      'AEIOUUNAEIOUAEIOUAEIOU'
    )
  )
$function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_is_acceptance_value(p_value text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
declare
  v_value text;
  v_fraction text;
begin
  v_value := private.fn_lf_normalize_validation_token(p_value);

  if v_value = '' then
    return false;
  end if;

  if v_value = any (array[
    'PASS','PASSED','PASSING','CLOSED_PASS',
    'APPROVED','APPROVE','APROBADO','APROBADA','APROBACION',
    'ACCEPTED','ACCEPT','ACEPTADO','ACEPTADA','ACEPTACION',
    'OK','CONFORME','CUMPLE','CUMPLIDO','CUMPLIDA',
    'VALID','VALIDATED','VALIDO','VALIDA',
    'SUCCESS','SUCCEEDED','SUCCESSFUL','EXITOSO','EXITOSA',
    'MEETS_THRESHOLD','TRUE','YES','SI','100%'
  ]) then
    return true;
  end if;

  if v_value ~ '^PASS([_ -].+)$' then
    return true;
  end if;

  if v_value ~ '^[0-9]+[[:space:]]*/[[:space:]]*[0-9]+$' then
    v_fraction := regexp_replace(v_value, '[[:space:]]', '', 'g');
    return split_part(v_fraction, '/', 1)::numeric = split_part(v_fraction, '/', 2)::numeric;
  end if;

  return false;
end;
$function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_is_validation_signal_key(p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(lower(p_key), '') ~ '(^|_)(validation(_status|_result)?|status|state|result|outcome|verdict|veredicto|judge_verdict|closure(_result)?|cierre|final_result|decision|conclusion|acceptance|approval|approved|aprobado|aprobada|accepted|passed|valid|conforme|cumple|cumplimiento|calificacion|evaluacion|estado|resultado|dictamen|aprobacion)(_|$)'
$function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_payload_acceptance_signal_v2(p_payload jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
  with recursive walk(path, context_key, node) as (
    select '$'::text, null::text, p_payload
    union all
    select
      case
        when child.key_name is not null then walk.path || '.' || child.key_name
        else walk.path || '[' || (child.item_index - 1)::text || ']'
      end,
      case
        when child.key_name is not null then
          case
            when private.fn_lf_is_validation_signal_key(walk.context_key) then walk.context_key
            else child.key_name
          end
        else walk.context_key
      end,
      child.child_node
    from walk
    cross join lateral (
      select e.key as key_name, null::bigint as item_index, e.value as child_node
      from jsonb_each(case when jsonb_typeof(walk.node) = 'object' then walk.node else '{}'::jsonb end) e
      union all
      select null::text, a.ordinality, a.value
      from jsonb_array_elements(case when jsonb_typeof(walk.node) = 'array' then walk.node else '[]'::jsonb end)
           with ordinality a(value, ordinality)
    ) child
  )
  select path || ':' || coalesce(context_key, '$root') || '=' || coalesce(node #>> '{}', '<null>')
  from walk
  where jsonb_typeof(node) in ('string', 'number', 'boolean')
    and (
      (path = '$' and jsonb_typeof(p_payload) <> 'object')
      or private.fn_lf_is_validation_signal_key(context_key)
    )
    and private.fn_lf_is_acceptance_value(node #>> '{}')
  order by length(path), path
  limit 1
$function$
;
CREATE OR REPLACE FUNCTION private.fn_lf_event_acceptance_signal_v2(p_evento_tipo text, p_entidad_codigo text, p_descripcion text, p_payload jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
declare
  v_signal text;
  v_code_text text;
  v_description text;
begin
  if p_payload is not null then
    v_signal := private.fn_lf_payload_acceptance_signal_v2(p_payload);
    if v_signal is not null then
      return 'payload:' || v_signal;
    end if;
  end if;

  v_code_text := upper(coalesce(p_evento_tipo, '') || ' ' || coalesce(p_entidad_codigo, ''));
  if v_code_text ~ '(^|[^A-Z0-9])(PASS(_WITH_EVIDENCE)?|CLOSED_PASS|APPROVED|ACCEPTED|CONFORME|SUCCESS|SUCCEEDED)([^A-Z0-9]|$)' then
    return 'event_metadata:' || v_code_text;
  end if;

  if private.fn_lf_is_acceptance_value(p_descripcion) then
    return 'description_exact:' || upper(btrim(p_descripcion));
  end if;

  v_description := upper(coalesce(p_descripcion, ''));
  if v_description ~ '(VALIDATION(_STATUS|_RESULT)?|STATUS|STATE|RESULT|OUTCOME|VERDICT|DECISION|CONCLUSION|CLOSURE|ESTADO|RESULTADO|DICTAMEN|APROBACION)[[:space:]]*[:=\-][[:space:]]*(PASS($|[_ -])|CLOSED_PASS|APPROVED|ACCEPTED|OK|CONFORME|VALIDATED|SUCCESS|SUCCEEDED|[0-9]+[[:space:]]*/[[:space:]]*[0-9]+)' then
    return 'description_labeled:' || v_description;
  end if;

  return null;
end;
$function$
;
DO $audit$
DECLARE failures text; total int;
BEGIN
 IF private.fn_lf_payload_acceptance_signal_v2('{"result":{"validation_report":{"verdict":"PASS"}}}') IS NULL
 THEN RAISE EXCEPTION 'R2 restaurar el testigo de #6614'; END IF;
 SELECT count(*),string_agg(signal,', ') INTO total,failures FROM (
  SELECT private.fn_lf_event_acceptance_signal_v2(evento_tipo,entidad_codigo,descripcion,payload) signal
  FROM public.lf_eventos WHERE evento_tipo='GOVERNANCE_AUDIT' AND payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1'
  AND payload ? 'negocio'
 ) e;
 IF total<224 OR failures IS NOT NULL THEN
  RAISE EXCEPTION 'R2 revisar señales de aceptación en % eventos: %',total,left(failures,300);
 END IF;
 RAISE NOTICE 'R2 eventos limpios %',total;
END $audit$;
