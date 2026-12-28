-- Retiro exclusivo de cuatro ejecuciones sustituidas, autorizado por el dueño el 28/12/2026 14:48 Lima.
BEGIN;
DO $cleanup$
DECLARE
  pairs constant text[][] := ARRAY[
    ARRAY['EXEC-PROFILE-GATE2-AC9EB3158BC6CAAB22047116','EXEC-PROFILE-GATE2-96031A09A2A201B439423C84'],
    ARRAY['EXEC-PROFILE-GATE2-0602FF666D45976BA09B5395','EXEC-PROFILE-GATE2-35F130AC8D70FE28F60F0ABC'],
    ARRAY['EXEC-PROFILE-GATE2-AC705004BC9FF48AD5163CE7','EXEC-PROFILE-GATE2-B7D51DD83650FE91C207D7A4'],
    ARRAY['EXEC-PROFILE-GATE2-74AAD7549D32FC454C1C0962','EXEC-PROFILE-GATE2-9E42049EFAC46799F9166050']
  ];
  pair text[];
  original_status text;
  replacement_status text;
  reason text;
  receipt jsonb;
  failures text[] := ARRAY[]::text[];
BEGIN
  -- Lock and verify the complete authorized list before any retirement.
  PERFORM 1 FROM public.lf_operation_execution e
    WHERE e.execution_id IN (SELECT unnest(pairs))
    ORDER BY e.execution_id FOR UPDATE;
  FOREACH pair SLICE 1 IN ARRAY pairs LOOP
    SELECT e.status INTO original_status FROM public.lf_operation_execution e WHERE e.execution_id=pair[1];
    SELECT e.status INTO replacement_status FROM public.lf_operation_execution e WHERE e.execution_id=pair[2];
    IF original_status IS DISTINCT FROM 'IN_PROGRESS' OR replacement_status IS DISTINCT FROM 'COMPLETED' THEN
      failures := array_append(failures, format('%s status=%s; replacement %s status=%s',pair[1],coalesce(original_status,'MISSING'),pair[2],coalesce(replacement_status,'MISSING')));
    END IF;
  END LOOP;
  IF cardinality(failures)>0 THEN
    RAISE EXCEPTION 'SUPERSEDED_RETIRE_PRECONDITION_FAILED: %',array_to_string(failures,' | ')
      USING HINT='Releer los IDs y estados; revisar con el dueño cualquier cambio de alcance antes de reintentar.';
  END IF;
  FOREACH pair SLICE 1 IN ARRAY pairs LOOP
    reason := 'SUPERSEDED_BY:'||pair[2];
    receipt := public.lf_execution_mark_abandoned_v1(pair[1],reason);
    IF receipt->>'abandoned' IS DISTINCT FROM 'true' OR NOT EXISTS (
       SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=pair[1] AND e.status='ABANDONED' AND e.manifest->>'abandoned_reason'=reason
    ) THEN
      failures := array_append(failures, format('%s receipt=%s',pair[1],receipt));
    END IF;
  END LOOP;
  IF cardinality(failures)>0 THEN
    RAISE EXCEPTION 'SUPERSEDED_RETIRE_READBACK_FAILED: %',array_to_string(failures,' | ')
      USING HINT='Leer el estado, motivo y avance de cada ID; la función exige 24 horas sin avance. No retirar si cambió el encargo.';
  END IF;
END $cleanup$;
COMMIT;
