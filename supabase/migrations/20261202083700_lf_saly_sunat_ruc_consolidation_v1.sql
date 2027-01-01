-- Derived register concordance, not a legal identity promotion or CRM write.
-- Preserve source observations, HOLD history and conflicting geography. No new grants.
BEGIN;
DO $pre$
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF'
 AND target_type='MIGRATION' AND target_code LIKE '%lf_saly_sunat_ruc_consolidation_v1'
 AND status='IN_PROGRESS')<>1 THEN RAISE EXCEPTION 'SALY_RUC_TRAIN_REQUIRED'; END IF;
 IF to_regclass('saly.ventas_sunat_identidad_ruc_v1') IS NOT NULL THEN
 RAISE EXCEPTION 'SALY_RUC_ALREADY_EXISTS'; END IF;
END $pre$;
CREATE VIEW saly.ventas_sunat_identidad_ruc_v1
WITH (security_invoker=true,security_barrier=true) AS
WITH source_rows AS (
 SELECT v.ruc,v.razon_social,v.nrotrab,v.hallazgo_id,v.run_ref,i.source_version,
        i.actualizada_en AS observado_en,h.evidencia_ref,h.captura_empresarial->>'capture_sha256' AS capture_sha256,
        h.captura_empresarial->'capture' AS capture,
        h.ruc_literal,h.ruc_candidato,h.derechos_verificados,i.derechos_verificados AS ingesta_derechos,
        i.estado AS ingesta_estado
 FROM saly.ventas_sunat_comercial_v1 v
 JOIN saly.ventas_hallazgos h ON h.id=v.hallazgo_id AND h.ingesta_id=v.ingesta_id
 JOIN saly.ventas_discovery_ingestas i ON i.id=v.ingesta_id AND i.run_ref=v.run_ref
 JOIN saly.ventas_discovery_runs r ON r.run_ref=v.run_ref
 JOIN public.lf_operation_execution e ON e.execution_id=r.run_ref
 WHERE i.source_id='PE-SUNAT-RUC' AND r.estado='CERRADO' AND r.finished_at IS NOT NULL
   AND e.status='COMPLETED' AND e.completed_at=r.finished_at
), checked AS (
 SELECT s.*,
   coalesce(s.ruc ~ '^20[0-9]{9}$' AND s.ruc=s.ruc_candidato AND s.ruc=btrim(s.ruc_literal)
    AND s.ruc=s.capture#>>'{normalized,ruc}'
    AND s.ruc=btrim(s.capture#>>'{observations,monthly,raw,RUC}')
    AND s.ruc=btrim(s.capture#>>'{observations,reduced,raw,RUC}')
    AND nullif(btrim(s.razon_social),'') IS NOT NULL
    AND s.razon_social=s.capture#>>'{normalized,razon_social}'
    AND s.razon_social=btrim(s.capture#>>'{observations,reduced,raw,nombre}')
    AND s.capture->>'version'='sunat.company.v1' AND s.capture->>'source'='SUNAT'
    AND s.derechos_verificados AND s.ingesta_derechos AND s.ingesta_estado='VALIDADA'
    AND nullif(btrim(s.evidencia_ref),'') IS NOT NULL AND s.observado_en IS NOT NULL
    AND s.capture_sha256=encode(sha256(convert_to(saly.ventas_capture_canonical_v1(s.capture),'UTF8')),'hex')
    AND s.capture#>>'{observations,monthly,evidence,zip_sha256}' ~ '^[a-f0-9]{64}$'
    AND s.capture#>>'{observations,reduced,evidence,zip_sha256}' ~ '^[a-f0-9]{64}$'
    AND s.source_version=concat(s.capture#>>'{observations,monthly,evidence,zip_sha256}','.',s.capture#>>'{observations,reduced,evidence,zip_sha256}'),false) AS ruc_concordante,
   s.capture#>>'{observations,monthly,raw,UBIGEO}' AS ubigeo_mensual,
   s.capture#>>'{observations,reduced,raw,ubigeo}' AS ubigeo_reducido
 FROM source_rows s
), grouped AS (
 SELECT ruc,count(*) AS observaciones,
   bool_and(ruc_concordante) AS evidencia_concordante,
   min(razon_social) AS nombre_unico,min(nrotrab) AS trabajadores_unicos,
   min(ubigeo_mensual) AS geo_mensual,min(ubigeo_reducido) AS geo_reducido,
   jsonb_agg(jsonb_build_object('hallazgo_id',hallazgo_id,'run_ref',run_ref,'source_version',source_version,
   'observado_en',observado_en,'evidencia_ref',evidencia_ref,'capture_sha256',capture_sha256,
   'ubigeo_mensual',ubigeo_mensual,'ubigeo_reducido',ubigeo_reducido,'ruc_concordante',ruc_concordante)
   ORDER BY hallazgo_id) AS evidencias
 FROM checked GROUP BY ruc
)
SELECT ruc,observaciones,
 CASE WHEN observaciones<>1 THEN 'REVISAR_MULTIPLES_OBSERVACIONES'
      WHEN NOT evidencia_concordante THEN 'REVISAR_EVIDENCIA'
      ELSE 'RUC_CONCORDANTE' END AS estado_registral,
 CASE WHEN observaciones=1 AND evidencia_concordante THEN nombre_unico END AS razon_social,
 CASE WHEN observaciones=1 AND evidencia_concordante THEN trabajadores_unicos END AS nrotrab,
 CASE WHEN observaciones<>1 OR NOT evidencia_concordante THEN 'PENDIENTE'
      WHEN coalesce(geo_mensual,'') !~ '^[0-9]{6}$' OR coalesce(geo_reducido,'') !~ '^[0-9]{6}$' THEN 'SIN_DATO_VALIDO'
      WHEN geo_mensual IS DISTINCT FROM geo_reducido THEN 'DISCREPANCIA'
      ELSE 'CONCORDANTE' END AS estado_ubicacion,
 CASE WHEN observaciones=1 AND evidencia_concordante AND geo_mensual ~ '^[0-9]{6}$'
       AND geo_mensual=geo_reducido THEN geo_mensual END AS ubigeo_concordante,
 evidencias
FROM grouped;
REVOKE ALL ON saly.ventas_sunat_identidad_ruc_v1 FROM PUBLIC,anon,authenticated,service_role,supabase_read_only_user;
COMMENT ON VIEW saly.ventas_sunat_identidad_ruc_v1 IS
'Concordancia registral derivada SUNAT; solo RUN cerrado y operación completada. No valida identidad legal, no resuelve domicilio discrepante, no promueve staging ni permite contacto. Múltiples observaciones se conservan para adjudicación.';
DO $post$
DECLARE n bigint; grouped_n bigint;
BEGIN
 SELECT count(*) INTO n FROM saly.ventas_sunat_comercial_v1 v
 JOIN saly.ventas_discovery_runs r ON r.run_ref=v.run_ref
 JOIN public.lf_operation_execution e ON e.execution_id=r.run_ref
 WHERE r.estado='CERRADO' AND r.finished_at IS NOT NULL AND e.status='COMPLETED' AND e.completed_at=r.finished_at;
 SELECT coalesce(sum(observaciones),0) INTO grouped_n FROM saly.ventas_sunat_identidad_ruc_v1;
 IF n<>grouped_n THEN RAISE EXCEPTION 'SALY_RUC_COVERAGE_DRIFT'; END IF;
 IF EXISTS(SELECT FROM saly.ventas_sunat_identidad_ruc_v1 WHERE
   (estado_registral<>'RUC_CONCORDANTE' AND (razon_social IS NOT NULL OR nrotrab IS NOT NULL))
   OR (estado_ubicacion<>'CONCORDANTE' AND ubigeo_concordante IS NOT NULL)
   OR jsonb_array_length(evidencias)<>observaciones)
 THEN RAISE EXCEPTION 'SALY_RUC_PROJECTION_DRIFT'; END IF;
 IF has_table_privilege('anon','saly.ventas_sunat_identidad_ruc_v1','SELECT')
 OR has_table_privilege('authenticated','saly.ventas_sunat_identidad_ruc_v1','SELECT')
 OR has_table_privilege('service_role','saly.ventas_sunat_identidad_ruc_v1','SELECT')
 THEN RAISE EXCEPTION 'SALY_RUC_ACL_DRIFT'; END IF;
 RAISE NOTICE 'SALY_RUC_PROJECTION rows=% groups=%',n,(SELECT count(*) FROM saly.ventas_sunat_identidad_ruc_v1);
END $post$;
COMMIT;
