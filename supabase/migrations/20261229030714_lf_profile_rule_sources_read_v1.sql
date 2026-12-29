-- Una sola forma de citar una regla del núcleo para todos los perfiles.
-- Reutiliza private.lf_rule_source_read_v1, el lector que ya usan las skills de Datos y Seguridad.
-- Solo lee. No decide vigencia, no acepta otro negocio y no concede permisos.
BEGIN;
CREATE FUNCTION public.lf_profile_rule_sources_read_v1(p_execution_id text,p_refs jsonb)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $read$
 WITH run AS (
  SELECT e.execution_id,e.manifest#>>'{router_profile_handoff,business}' AS business
  FROM public.lf_operation_execution e
  WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF' AND e.status='IN_PROGRESS'
   AND e.manifest @> '{"read_only":true,"no_write":true}'::jsonb
 ), asked AS (
  SELECT DISTINCT r.ref FROM jsonb_array_elements_text(
   CASE WHEN jsonb_typeof(p_refs)='array' AND jsonb_array_length(p_refs)<=200 THEN p_refs ELSE '[]'::jsonb END) r(ref)
  WHERE r.ref LIKE 'supabase://%'
 ), found AS (
  SELECT a.ref,run.execution_id,run.business,
   private.lf_rule_source_read_v1(run.business,substr(a.ref,length('supabase://')+1)) AS row
  FROM asked a CROSS JOIN run
 )
 SELECT coalesce(jsonb_object_agg(ref,jsonb_build_object('schema','LF_RULE_SOURCE_V1','ref',ref,
  'consumer_execution_id',execution_id,'business',business,'state',row->'state','text',row->'text')),'{}'::jsonb)
 FROM found WHERE row->>'state' IS NOT NULL
$read$;
REVOKE ALL ON FUNCTION public.lf_profile_rule_sources_read_v1(text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_rule_sources_read_v1(text,jsonb) TO service_role;
DO $check$
BEGIN
 IF public.lf_profile_rule_sources_read_v1('NO-EXISTE','["supabase://saly.nucleo_regla_versiones/X@1"]'::jsonb)<>'{}'::jsonb
  OR public.lf_profile_rule_sources_read_v1('NO-EXISTE','"x"'::jsonb)<>'{}'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_RULE_SOURCES_READ_SELFCHECK_FAILED'; END IF;
END $check$;
COMMIT;
