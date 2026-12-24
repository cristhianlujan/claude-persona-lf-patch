-- Decisión del dueño del 23/12/2026: retirar dos perfiles registrados sin definición ni desarrollo previsto.
-- Archiva su fila; no borra historial, descriptor, política ni archivos. Vuelta atrás: archived_at = NULL.
DO $$
DECLARE
  v_archived integer;
BEGIN
  UPDATE public.lf_activos
     SET archived_at = now(),
         archived_reason = 'Perfil retirado por decisión del dueño del 23/12/2026: sin definición y sin desarrollo previsto.',
         updated_at = now(),
         updated_by_execution_id = 'MIG-LF-DEPRECATE-UNUSED-PROFILES-V1'
   WHERE tipo_activo = 'PERFIL'
     AND codigo_activo IN ('ACT-0051', 'PERFIL-GAMIFICATION-SYSTEM-ARCHITECT')
     AND archived_at IS NULL;

  GET DIAGNOSTICS v_archived = ROW_COUNT;
  IF v_archived <> 2 THEN
    RAISE EXCEPTION 'Se esperaba archivar 2 perfiles y fueron %', v_archived;
  END IF;
END
$$;
