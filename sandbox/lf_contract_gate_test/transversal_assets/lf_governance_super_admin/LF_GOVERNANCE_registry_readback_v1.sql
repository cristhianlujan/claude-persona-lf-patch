-- Observación puntual. Ningún dato de esta consulta decide aplicabilidad.
WITH raiz AS (
    SELECT count(*) AS activas,
           count(*) FILTER (WHERE
               tipo_activo = 'REGLA'
               AND subtipo_activo = 'SUPER_ADMIN_GOVERNANCE_ROOT'
               AND owner_name = 'LF_GOVERNANCE'
               AND estado_documental = 'CANDIDATO'
               AND estado_operativo = 'READ_ONLY'
               AND impacto_automatico = 'BLOQUEADO'
               AND version = '1.0.0-candidate'
               AND raw_payload @> '{
                 "role":"SUPER_ADMIN_GOVERNANCE",
                 "source_state":"CANDIDATE_READ_ONLY",
                 "contract_ref":"sandbox/lf_contract_gate_test/transversal_assets/lf_governance_super_admin/lf_governance_super_admin_contract_v1.json",
                 "binding_materialized":false,
                 "cutover_authorized":false,
                 "runtime_authorized":false,
                 "production_authorized":false
               }'::jsonb
           ) AS compatibles
    FROM public.lf_activos
    WHERE codigo_activo = 'LF_GOVERNANCE' AND archived_at IS NULL
), relaciones AS (
    SELECT count(*) AS total,
           count(*) FILTER (WHERE relacionado_codigo = 'LF_GOVERNANCE'
                            AND codigo_activo <> 'LF_GOVERNANCE') AS entrantes,
           count(*) FILTER (WHERE codigo_activo = 'LF_GOVERNANCE'
                            AND relacionado_codigo <> 'LF_GOVERNANCE') AS salientes,
           count(*) FILTER (WHERE relacion_tipo = 'RELACIONADO_CAPACIDADES') AS asociadas,
           count(*) FILTER (WHERE relacion_tipo = 'DEPENDE_DE') AS dependencias,
           encode(sha256(convert_to(coalesce(jsonb_agg(
               jsonb_build_array(codigo_activo, relacionado_codigo, relacion_tipo)
               ORDER BY codigo_activo COLLATE "C", relacionado_codigo COLLATE "C",
                        relacion_tipo COLLATE "C"
           ), '[]'::jsonb)::text, 'UTF8')), 'hex') AS relaciones_sha256
    FROM public.lf_activo_relaciones
    WHERE codigo_activo = 'LF_GOVERNANCE' OR relacionado_codigo = 'LF_GOVERNANCE'
)
SELECT statement_timestamp() AS observado_en, raiz.activas, raiz.compatibles,
       (SELECT count(*) FROM public.lf_capability_registry
        WHERE capability_code = 'LF_GOVERNANCE') AS capacidades,
       (SELECT count(*) FROM public.lf_operation_registry
        WHERE operation_code = 'LF_GOVERNANCE') AS operaciones,
       relaciones.total, relaciones.entrantes, relaciones.salientes,
       relaciones.asociadas, relaciones.dependencias, relaciones.relaciones_sha256
FROM raiz CROSS JOIN relaciones;
