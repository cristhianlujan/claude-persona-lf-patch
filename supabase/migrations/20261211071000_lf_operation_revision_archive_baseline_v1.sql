-- Freeze exact existing operation material before successor work. No policy, pin or activation change.
BEGIN;
DO $archive$
DECLARE
  train text;
BEGIN
  SELECT e.execution_id INTO STRICT train
  FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_operation_revision_archive_baseline_v1$'
    AND e.manifest->>'producer'='lf-migration-merge-train';
  PERFORM private.lf_operation_revision_archive_v1('CREACION_PERFIL_LF',
    '0f0261180b84a1e3fcafcdcac7e3f6ed6219cc9480c88a8394299571f4a773f3',train);
  PERFORM private.lf_operation_revision_archive_v1('EJECUCION_PERFIL_LF',
    'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',train);
END $archive$;
COMMIT;
