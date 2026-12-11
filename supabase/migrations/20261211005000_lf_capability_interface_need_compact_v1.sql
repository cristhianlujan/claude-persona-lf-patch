-- Carry one copy of material in need discovery. Keep the exact readback envelope.
BEGIN;
DO $compact$
DECLARE
  train text; n integer; definition text;
  old_fragment constant text := $old$    || CASE WHEN o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'$old$;
  new_fragment constant text := $new$    || CASE WHEN q.need IS NULL AND o.raw_material->>'schema_version'='LF_EVALUATION_CRITERIA_MATERIAL_V1'$new$;
  target_oid constant oid := 'private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_capability_interface_need_compact_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_COMPACT_TRAIN_REQUIRED'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target_oid) IS DISTINCT FROM '5f6ed803ffc11a5a715e60084da1752f'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_COMPACT_SOURCE_DRIFT'; END IF;

  definition:=pg_get_functiondef(target_oid);
  IF length(definition)-length(replace(definition,old_fragment,''))<>length(old_fragment)
  THEN RAISE EXCEPTION 'INTERFACE_NEED_COMPACT_EXPECTED_CLAUSE_MISSING'; END IF;
  EXECUTE replace(definition,old_fragment,new_fragment);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target_oid) IS DISTINCT FROM 'ff79c67d1c992d8ac4cd3eb66c2693a9'
  THEN RAISE EXCEPTION 'INTERFACE_NEED_COMPACT_INVALID_READBACK'; END IF;
END $compact$;
COMMIT;
