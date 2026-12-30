-- Retiro exclusivo de una ejecución, autorizado por el dueño con tarjeta el 29/12/2026 22:15 Lima.
-- Mismo modelo que 20261229230928.
BEGIN;
DO $cleanup$
DECLARE
  v_old constant text := 'EXEC-PROFILE-GATE2-22397277696EB1F950CAAEC8';
  v_new constant text := 'EXEC-PROFILE-GATE2-7397A41631AF386F0A170EA7';
  v_reason constant text := 'SUPERSEDED_BY:' || v_new;
  old_status text;
  new_status text;
  receipt jsonb;
BEGIN
  SELECT e.status INTO old_status FROM public.lf_operation_execution e WHERE e.execution_id=v_old FOR UPDATE;
  SELECT e.status INTO new_status FROM public.lf_operation_execution e WHERE e.execution_id=v_new;
  IF old_status IS DISTINCT FROM 'IN_PROGRESS' OR new_status IS DISTINCT FROM 'COMPLETED' THEN
    RAISE EXCEPTION 'APPROVED_RETIRE_PRECONDITION_FAILED: % status=%; evidence % status=%',
      v_old,coalesce(old_status,'MISSING'),v_new,coalesce(new_status,'MISSING')
      USING HINT='Releer los IDs y estados; revisar con el dueño cualquier cambio de alcance antes de reintentar.';
  END IF;
  receipt := public.lf_execution_mark_abandoned_v1(v_old,v_reason);
  IF receipt->>'abandoned' IS DISTINCT FROM 'true' OR NOT EXISTS (
     SELECT 1 FROM public.lf_operation_execution e
     WHERE e.execution_id=v_old AND e.status='ABANDONED' AND e.manifest->>'abandoned_reason'=v_reason
  ) THEN
    RAISE EXCEPTION 'APPROVED_RETIRE_READBACK_FAILED: % receipt=%',v_old,receipt
      USING HINT='Leer el estado, motivo y avance; la función exige 24 horas sin avance.';
  END IF;
END $cleanup$;
COMMIT;
