-- Lote 1A: compute source eligibility once per active profile in each catalog call.
-- Preserve exact catalog/selector JSON, currentness checks, cognitive coverage and ACL.
-- No cache across transactions; no change to admission or authorization.
BEGIN;
DO $catalog_materialization$
DECLARE
 n integer; actor text; original text; patched text;
 before_catalog jsonb; after_catalog jsonb; before_requests jsonb:='{}'::jsonb;
 after_request jsonb; scenario record; stage jsonb;
 old1 constant text:=$old1$WITH p AS (
$old1$;
 new1 constant text:=$new1$WITH source_rows AS MATERIALIZED (
  SELECT a.codigo_activo, public.lf_profile_execution_source_eligibility_v1(a.codigo_activo) AS info
  FROM public.lf_activos a WHERE a.tipo_activo='PERFIL' AND a.archived_at IS NULL
), p AS (
$new1$;
 old2 constant text:=$old2$  CROSS JOIN LATERAL (
    SELECT public.lf_profile_execution_source_eligibility_v1(a.codigo_activo) AS info
  ) src$old2$;
 new2 constant text:=$new2$  JOIN source_rows src ON src.codigo_activo=a.codigo_activo$new2$;
 literal constant text:='Ingresa por el router Actualiza el juez 18 del Profile Creator de LF';
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_router_profile_catalog_materialization_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_TRAIN_REQUIRED'; END IF;
 original:=pg_get_functiondef('public.lf_profile_selector_catalog_v1()'::regprocedure);
 IF md5(original)<>'4745b6b2ceacb82f41c33bf8f6188978' THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_PREIMAGE_DRIFT'; END IF;
 IF (length(original)-length(replace(original,old1,'')))/length(old1)<>1
 OR (length(original)-length(replace(original,old2,'')))/length(old2)<>1
 THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_ANCHOR_DRIFT'; END IF;
 IF EXISTS(SELECT codigo_activo FROM public.lf_activos WHERE tipo_activo='PERFIL' AND archived_at IS NULL GROUP BY codigo_activo HAVING count(*)<>1)
 THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_DUPLICATE_SOURCE_ID'; END IF;
 before_catalog:=public.lf_profile_selector_catalog_v1();
 FOR scenario IN SELECT * FROM (VALUES ('LF_PROGRAMACION','LF','PROGRAMACION'),('LF_PRODUCTO','LF','PRODUCTO'),('LF_OPERACIONES','LF','OPERACIONES'),('SALY_PRODUCTO','SALY','PRODUCTO'),('LEGACY_PROGRAMACION',NULL::text,'PROGRAMACION')) v(id,business,channel)
 LOOP
   stage:=CASE WHEN scenario.business IS NULL THEN NULL::jsonb ELSE jsonb_build_object('negocio_codigo',scenario.business,'alcance',jsonb_build_object('target_type','JUDGE')) END;
   before_requests:=before_requests||jsonb_build_object(scenario.id,public.lf_profile_selector_semantic_prepare_v2(literal,scenario.channel,NULL::jsonb,stage));
 END LOOP;
 patched:=replace(replace(original,old1,new1),old2,new2);
 EXECUTE patched;
 after_catalog:=public.lf_profile_selector_catalog_v1();
 IF after_catalog IS DISTINCT FROM before_catalog THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_JSON_PARITY_FAILED'; END IF;
 FOR scenario IN SELECT * FROM (VALUES ('LF_PROGRAMACION','LF','PROGRAMACION'),('LF_PRODUCTO','LF','PRODUCTO'),('LF_OPERACIONES','LF','OPERACIONES'),('SALY_PRODUCTO','SALY','PRODUCTO'),('LEGACY_PROGRAMACION',NULL::text,'PROGRAMACION')) v(id,business,channel)
 LOOP
   stage:=CASE WHEN scenario.business IS NULL THEN NULL::jsonb ELSE jsonb_build_object('negocio_codigo',scenario.business,'alcance',jsonb_build_object('target_type','JUDGE')) END;
   after_request:=public.lf_profile_selector_semantic_prepare_v2(literal,scenario.channel,NULL::jsonb,stage);
   IF after_request IS DISTINCT FROM (before_requests->scenario.id) THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_SELECTOR_PARITY_FAILED:%',scenario.id; END IF;
 END LOOP;
 IF after_catalog->>'selection_mode' IS DISTINCT FROM 'DETERMINISTIC_DISCOVERY_ONLY'
 OR after_catalog->>'semantic_selection_performed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'PROFILE_CATALOG_MATERIALIZATION_MODE_CHANGED'; END IF;
 RAISE NOTICE 'PASS_PROFILE_CATALOG_MATERIALIZATION_JSON_AND_FIVE_SELECTOR_REQUESTS';
END $catalog_materialization$;
COMMIT;
