-- lf_execution_mark_abandoned_v1 es SECURITY DEFINER (postgres) y hoy la ejecutan PUBLIC, anon y authenticated.
-- Quien la llame con un execution_id puede retirar un trabajo detenido 24 horas, aunque no pueda escribir en la tabla.
-- Sus dos llamadores (lf_profile_native_bridge_record_report_v1 y private.lf_operation_retire_idle_on_open_v1)
-- son SECURITY DEFINER de postgres: no dependen de estos permisos. service_role conserva el suyo.
BEGIN;
-- Limpieza única aprobada por el dueño el 24/12/2026: cambios publicados cuyo cierre exige evidencia que no existe.
DO $cleanup$
DECLARE r record; receipt jsonb;
BEGIN
  FOR r IN SELECT * FROM (VALUES
    ('EXEC-SKILL-075101D8D8BA2BA5','PUBLISHED_PR_6227_REMEASURED_BY_PR_6234'),
    ('EXEC-SKILL-4A1E268040871360','PUBLISHED_PR_6547_MEASUREMENT_INCOMPLETE'),
    ('EXEC-SKILL-6A2E32AE7AB4DCED','PUBLISHED_UI_VISIBLE_TEXT_CHECK_WITHOUT_LF_INVOCATION')
  ) AS t(execution_id,reason) LOOP
    receipt:=public.lf_execution_mark_abandoned_v1(r.execution_id,r.reason);
    IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=r.execution_id
        AND e.status='ABANDONED' AND e.manifest->>'abandoned_reason'=r.reason)
    THEN RAISE EXCEPTION 'PUBLISHED_OPERATION_RETIRE_REJECTED:% %',r.execution_id,receipt
      USING HINT='Tuvo avance en 24 horas o cambió de estado: releerla y quitarla de la lista.'; END IF;
  END LOOP;
END $cleanup$;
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
