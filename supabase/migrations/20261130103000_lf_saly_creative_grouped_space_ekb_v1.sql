-- Learning-only registration for candidate PR #4909. No creative order/renderer activation.
BEGIN;
INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,detectability,pr,source_context,source_ref,evidencia)
VALUES
('SALY-CREATIVE-GROUPED-COMPONENT-SPACE-QA-20261130-001','SALY_CREATIVE',
 'Agrupar etiqueta y valor en un bloque puede dejar un hueco de pantalla que invalida QA',
 'En PR #4909, el tratamiento candidato label_inside conservó literales y contraste, pero COMPACT y AIRY obtuvieron 4/6; la matriz falló en LF.',
 'Agrupar elementos reduce el número de bloques que absorben espacio; el máximo de separación anterior de AIRY no cubría esa composición.',
 'Un componente visual válido individualmente puede fallar balanced_space al integrarse a una pantalla.',
 'Probar cada tratamiento en una pantalla completa con el evaluador real y múltiples identidades. Registrar las claves QA fallidas. Ajustar distribución optativa según composición sin bajar el umbral de QA, sin alterar defaults ni añadir copy artificial.',
 'CI inicial 46397970351/job/141776754125: AssertionError candidate_field_label_inside COMPACT=4 AIRY=4. CI corregido 46398345910/job/141778021505, HEAD 98fef983080b15fd2d7e8e8646fb395f94b5bd63: 30 unitarios, 180 Chromium, COMPONENT_CANDIDATE_QA_MATRIX_PASS 27, ACCESS_QA_MATRIX_PASS 54.',
 'LOUD_EARLY','4909','creative-component-variants-v1','https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/46398345910/job/141778021505',
 'AIRY optativo usa máximo 96px para composiciones con tratamientos candidatos agrupados; balanced_space conserva el límite de 12% y QA mínimo 5/6. Los diagnósticos finales confirman que AIRY pasa balanced_space para los campos de LF, SALY-001 y CUSTOM. Candidatos no equivalen a aprobación estética ni entrega oficial.')
ON CONFLICT (codigo) DO NOTHING;

DO $verify$
BEGIN
 IF (SELECT count(*) FROM transversal.error_knowledge WHERE codigo='SALY-CREATIVE-GROUPED-COMPONENT-SPACE-QA-20261130-001'
 AND pr='4909' AND source_context='creative-component-variants-v1' AND detectability='LOUD_EARLY') <> 1
 THEN RAISE EXCEPTION 'CREATIVE_GROUPED_SPACE_EKB_READBACK_MISSING'; END IF;
 RAISE NOTICE 'CREATIVE_GROUPED_SPACE_EKB_READBACK|PASS|count=1';
END $verify$;
COMMIT;
