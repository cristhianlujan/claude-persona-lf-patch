-- lf_execution_mark_abandoned_v1 es SECURITY DEFINER (postgres) y hoy la ejecutan PUBLIC, anon y authenticated.
-- Quien la llame con un execution_id puede retirar un trabajo detenido 24 horas, aunque no pueda escribir en la tabla.
-- Sus dos llamadores (lf_profile_native_bridge_record_report_v1 y private.lf_operation_retire_idle_on_open_v1)
-- son SECURITY DEFINER de postgres: no dependen de estos permisos. service_role conserva el suyo.
BEGIN;
REVOKE EXECUTE ON FUNCTION public.lf_execution_mark_abandoned_v1(text,text) FROM PUBLIC, anon, authenticated;
DO $readback$
BEGIN
  IF has_function_privilege('anon','public.lf_execution_mark_abandoned_v1(text,text)','EXECUTE')
     OR has_function_privilege('authenticated','public.lf_execution_mark_abandoned_v1(text,text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.lf_execution_mark_abandoned_v1(text,text)','EXECUTE')
  THEN RAISE EXCEPTION 'EXECUTION_ABANDON_ACL_READBACK_FAILED'
    USING HINT='Leer proacl de la función y repetir el REVOKE.'; END IF;
END $readback$;
COMMIT;
-- Vuelta atrás: GRANT EXECUTE ON FUNCTION public.lf_execution_mark_abandoned_v1(text,text) TO PUBLIC, anon, authenticated;
