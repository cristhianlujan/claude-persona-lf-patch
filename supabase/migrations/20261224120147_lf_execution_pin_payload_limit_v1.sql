-- El paquete normativo que fija la admisión crece con cada etapa que tiene una regla exigible:
-- una etapa (E4) ocupa 14,6 KB y el total ya era 21 062 de 24 000 bytes. Al publicar una regla en una
-- segunda etapa (E6), toda admisión nueva de EJECUCION_PERFIL_LF falla con 23514. Se amplía el tope a
-- 256 KB, que admite las etapas de la operación con sus reglas heredadas. No cambia filas ni permisos.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_execution_pin_payload_limit_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'EXECUTION_PIN_LIMIT_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;

SET LOCAL lock_timeout='5s';
ALTER TABLE private.lf_execution_pins_v1
 DROP CONSTRAINT lf_execution_pins_v1_pin_payload_check,
 ADD CONSTRAINT lf_execution_pins_v1_pin_payload_check
  CHECK (jsonb_typeof(pin_payload)='object' AND octet_length(pin_payload::text)<=262144);
COMMIT;
