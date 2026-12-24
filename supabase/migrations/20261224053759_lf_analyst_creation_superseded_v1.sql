-- Decision del dueno, 2026-12-24 (tarjeta): cerrar el intento detenido de crear al Analista y conservar su historial.
-- Sus 17 pasos citan la definicion anterior y un paso limpio no admite otra evidencia. Mientras siga abierto reserva el codigo del perfil.
BEGIN;
SET LOCAL lock_timeout = '3s';
DO $dispose$
DECLARE
 old_id constant text := 'EXEC-SKILL-826EF5909EC193EA';
 activity timestamptz;
BEGIN
 SELECT e.updated_at INTO activity FROM public.lf_operation_execution e
 WHERE e.execution_id=old_id AND e.operation_code='CREACION_PERFIL_LF'
   AND e.target_code='PERFIL-PROGRAMMING-ANALYSIS-LF' AND e.target_path='profiles/programming_analyst_lf'
   AND e.status='IN_PROGRESS' AND e.completed_at IS NULL AND e.lease_owner IS NULL
   AND e.updated_at='2026-12-23 19:54:11.648472+00'
 FOR UPDATE NOWAIT;
 IF NOT FOUND
 OR (SELECT encode(sha256(convert_to(string_agg(step_order::text||':'||step_id||':'||status,',' ORDER BY step_order),'UTF8')),'hex')
     FROM public.lf_operation_execution_steps WHERE execution_id=old_id)
    IS DISTINCT FROM '11cfefd70c354512adbdc83e443c3dcc4e9a69a67d2ad92779d9b34b4aaf75ac'
 OR EXISTS (SELECT FROM private.lf_harness_dispatch_v1 WHERE execution_id=old_id AND status IN ('QUEUED','CLAIMED'))
 OR EXISTS (SELECT FROM public.lf_activos WHERE codigo_activo='PERFIL-PROGRAMMING-ANALYSIS-LF') THEN
   RAISE EXCEPTION 'ANALYST_CREATION_STATE_DRIFT' USING HINT='Recheck status, steps, lease, dispatches and catalog before retrying.';
 END IF;
 INSERT INTO private.lf_harness_execution_deprecation_v1
 (execution_id,cohort,reason_code,reason_text,operation_code,status_at_deprecation,last_activity_at)
 VALUES(old_id,'ANALYST_CREATION_20261224','SUPERSEDED_BEFORE_WRITE',
  'Reemplazada antes de escribir en GitHub: la definicion del Analista paso a cinco pasos (#7337). No reanudar; sigue una creacion nueva.',
  'CREACION_PERFIL_LF','IN_PROGRESS',activity);
 UPDATE public.lf_operation_execution SET status='SUPERSEDED',completed_at=now() WHERE execution_id=old_id;
 IF (SELECT status FROM public.lf_operation_execution WHERE execution_id=old_id) IS DISTINCT FROM 'SUPERSEDED'
 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=old_id)<>17
 OR EXISTS (SELECT FROM private.lf_operation_execution_open_v1 WHERE execution_id=old_id) THEN
   RAISE EXCEPTION 'ANALYST_CREATION_READBACK' USING HINT='Verify status, step history and open view before retrying.';
 END IF;
EXCEPTION WHEN lock_not_available THEN
 RAISE EXCEPTION 'ANALYST_CREATION_BUSY' USING HINT='Retry through Train after concurrent work ends.';
END $dispose$;
COMMIT;
