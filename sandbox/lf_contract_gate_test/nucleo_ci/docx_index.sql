-- DOCX: a single read-only snapshot. psql -XAtq -v ON_ERROR_STOP=1 -f ...
WITH piezas AS (
  SELECT r.component_code AS pieza, r.component_type AS tipo,
         coalesce(nullif(r.implementation->>'version',''),'rev') || ' · ' ||
           left(r.revision_sha256,12) AS version,
         CASE WHEN EXISTS (
           SELECT 1 FROM private.lf_component_activations_v1 a
           WHERE (a.component_type,a.component_code,a.revision_sha256) =
                 (r.component_type,r.component_code,r.revision_sha256)
         ) THEN 'Con activación registrada' ELSE 'Registrada' END AS estado,
         coalesce(r.implementation->'guia',r.contract->'guia') AS guia,
         r.revision_sha256 AS orden, 0 AS numero, 1 AS grupo
  FROM private.lf_component_revisions_v1 r
  UNION ALL
  SELECT regla, 'REGLA', version::text,
         CASE WHEN vigente_hasta IS NOT NULL THEN estado || ' · con fecha de fin'
              ELSE estado::text END, ficha->'guia', regla, version,
         CASE WHEN estado = 'PUBLICADA' AND vigente_hasta IS NULL THEN 2 ELSE 3 END
  FROM plataforma.nucleo_regla_versiones
), filas AS (
  SELECT grupo, pieza, tipo, orden, numero,
         '| ' || replace(replace(replace(pieza,'|','&#124;'),chr(10),' '),chr(13),' ') ||
         ' | ' || tipo || ' | ' || version || ' | ' || estado || ' | ' ||
         coalesce(nullif(guia->>'ruta',''),'Sin vínculo') || ' | ' ||
         coalesce(nullif(guia->>'version',''),'—') || ' |' AS linea
  FROM piezas
), secciones AS (
  SELECT grupo, (CASE grupo WHEN 1 THEN 'Revisiones de componentes'
                           WHEN 2 THEN 'Reglas publicadas sin fecha de fin'
                           ELSE 'Otras versiones de reglas' END) ||
         ' (' || count(*) || ')' || E'\n\n' ||
         E'| Pieza | Tipo | Versión | Estado | Guía | Versión de guía |\n|---|---|---|---|---|---|\n' ||
         string_agg(linea,E'\n' ORDER BY tipo COLLATE "C",pieza COLLATE "C",numero DESC,orden COLLATE "C") AS bloque
  FROM filas GROUP BY grupo
)
SELECT $md$# Índice del Harness

[Plan maestro](PLAN_MAESTRO.md) · [Reglas consolidadas](REGLAS_CONSOLIDADAS.md) · [Guías de consumo](consumo/) · [Arquitectura](arquitectura/)

[Consulta de versiones y guías por consumidor](consumo/indice_docx.md#consumidores)

Generado desde L09 y el Núcleo. [Consulta y regeneración](consumo/indice_docx.md). Una activación registrada no acredita vigencia. «Sin vínculo» indica que los datos no declaran una guía.

$md$ || coalesce(string_agg('## ' || bloque,E'\n\n' ORDER BY grupo),'Sin registros.') AS indice
FROM secciones;
